-- Soul Chat : قاعدة البيانات لمشروع Supabase جديد وفارغ
-- الصق الملف كاملاً في SQL Editor واضغط Run
begin;

-- ========== الجداول ==========
create table public.profiles(
  id uuid primary key references auth.users on delete cascade,
  num bigint generated always as identity (start with 10000001) unique,
  name text not null check (char_length(name) between 1 and 30),
  avatar_url text check (char_length(avatar_url) <= 500),
  bio text check (char_length(bio) <= 200),
  coins bigint not null default 0 check (coins >= 0),
  is_admin boolean not null default false,
  banned boolean not null default false,
  created_at timestamptz not null default now());

create table public.rooms(
  id bigint generated always as identity primary key,
  owner uuid not null default auth.uid() references public.profiles on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 40),
  closed boolean not null default false);

create table public.messages(
  id bigint generated always as identity primary key,
  room_id bigint not null references public.rooms on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  created_at timestamptz not null default now());
create index on public.messages(room_id, id desc);

-- مقاعد الغرفة: 15 مقعداً (5 × 3)
create table public.room_seats(
  room_id bigint references public.rooms on delete cascade,
  seat int check (seat between 1 and 15),
  user_id uuid not null unique references public.profiles on delete cascade,
  primary key (room_id, seat));

-- أسعار الهدايا والباقات يحددها السيرفر فقط
create table public.gifts(price int primary key check (price > 0), emoji text not null, name text not null);
insert into public.gifts values (10,'🌹','وردة'),(100,'👑','تاج'),(500,'🚀','صاروخ'),(5000,'🏰','قلعة');
create table public.packs(coins int primary key check (coins > 0), usd numeric(8,2) not null);
insert into public.packs select k*5000, round(k*0.99,2) from unnest(array[1,5,10,20,50,100]) k;

create table public.agents(
  id bigint generated always as identity primary key,
  name text not null check (char_length(btrim(name)) between 1 and 40),
  contact text);

create table public.orders(
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles on delete cascade,
  agent_id bigint not null references public.agents,
  coins int not null references public.packs,
  status int not null default 0 check (status in (0,1,2)),
  created_at timestamptz not null default now(),
  decided_at timestamptz);

create table public.agencies(
  id bigint generated always as identity primary key,
  name text not null check (char_length(btrim(name)) between 1 and 40),
  owner uuid not null unique references public.profiles on delete cascade);

create table public.members(
  user_id uuid primary key references public.profiles on delete cascade,
  agency_id bigint not null references public.agencies on delete cascade,
  accepted boolean not null default false);

create table public.settings(
  one boolean primary key default true check (one),
  host_pct numeric not null default 40 check (host_pct >= 0),
  agency_pct numeric not null default 10 check (agency_pct >= 0),
  check (host_pct + agency_pct <= 100));
insert into public.settings default values;

create table public.gift_log(
  id bigint generated always as identity primary key,
  from_id uuid references public.profiles on delete set null,
  to_id uuid references public.profiles on delete set null,
  coins int not null,
  agency_id bigint references public.agencies on delete set null,
  host_coins numeric not null default 0,
  agency_coins numeric not null default 0,
  reported boolean not null default false,
  paid boolean not null default false,
  created_at timestamptz not null default now());

create table public.tickets(
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references public.profiles on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  done boolean not null default false);

-- الميزات الاجتماعية
create table public.follows(
  follower uuid default auth.uid() references public.profiles on delete cascade,
  followee uuid references public.profiles on delete cascade,
  primary key (follower, followee), check (follower <> followee));
create table public.visits(
  owner uuid references public.profiles on delete cascade,
  visitor uuid references public.profiles on delete cascade,
  at timestamptz not null default now(),
  primary key (owner, visitor));
create table public.blocks(
  blocker uuid default auth.uid() references public.profiles on delete cascade,
  blocked uuid references public.profiles on delete cascade,
  primary key (blocker, blocked));
create table public.dms(
  id bigint generated always as identity primary key,
  from_id uuid not null default auth.uid() references public.profiles on delete cascade,
  to_id uuid not null references public.profiles on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  created_at timestamptz not null default now());
create table public.posts(
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references public.profiles on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 500),
  created_at timestamptz not null default now());
create table public.reports(
  id bigint generated always as identity primary key,
  from_id uuid not null default auth.uid() references public.profiles on delete cascade,
  target uuid not null references public.profiles on delete cascade,
  reason text not null check (char_length(reason) between 1 and 500),
  done boolean not null default false);

-- ========== دوال مساعدة ==========
create function public.active() returns boolean language sql stable security definer set search_path='' as
$$ select exists(select 1 from public.profiles where id = auth.uid() and not banned) $$;
create function public.admin() returns boolean language sql stable security definer set search_path='' as
$$ select exists(select 1 from public.profiles where id = auth.uid() and is_admin and not banned) $$;

create function public.new_user() returns trigger language plpgsql security definer set search_path='' as $$
begin
  insert into public.profiles(id,name) values (new.id,
    left(coalesce(nullif(btrim(new.raw_user_meta_data->>'name'),''),
                  nullif(btrim(new.raw_user_meta_data->>'full_name'),''),'مستخدم'),30));
  return new;
end $$;
create trigger on_new_user after insert on auth.users for each row execute function public.new_user();

-- ========== دوال يستدعيها التطبيق ==========
create function public.my_profile() returns public.profiles language sql stable security definer set search_path='' as
$$ select * from public.profiles where id = auth.uid() $$;

create function public.send_gift(to_num bigint, amount int) returns void language plpgsql security definer set search_path='' as $$
declare target uuid; ag bigint; s public.settings;
begin
  if not public.active() then raise exception 'not allowed'; end if;
  if not exists(select 1 from public.gifts g where g.price = send_gift.amount) then raise exception 'invalid gift'; end if;
  select id into target from public.profiles p where p.num = send_gift.to_num and not p.banned;
  if target is null or target = auth.uid() then raise exception 'invalid recipient'; end if;
  update public.profiles set coins = coins - send_gift.amount where id = auth.uid() and coins >= send_gift.amount;
  if not found then raise exception 'invalid balance'; end if;
  select agency_id into ag from public.members where user_id = target and accepted;
  select * into s from public.settings;
  insert into public.gift_log(from_id,to_id,coins,agency_id,host_coins,agency_coins) values
    (auth.uid(), target, amount, ag,
     case when ag is null then 0 else amount*s.host_pct/100 end,
     case when ag is null then 0 else amount*s.agency_pct/100 end);
end $$;

create function public.request_topup(agent bigint, amount int) returns void language plpgsql security definer set search_path='' as $$
begin
  if not public.active() then raise exception 'not allowed'; end if;
  perform 1 from public.profiles where id = auth.uid() for update;
  if (select count(*) from public.orders where user_id = auth.uid() and status = 0) >= 3 then
    raise exception 'too many pending'; end if;
  insert into public.orders(user_id,agent_id,coins) values (auth.uid(), agent, amount);
end $$;

create function public.decide_order(order_id bigint, ok boolean) returns void language plpgsql security definer set search_path='' as $$
declare o public.orders;
begin
  if not public.admin() then raise exception 'not allowed'; end if;
  update public.orders set status = case when ok then 1 else 2 end, decided_at = now()
    where id = order_id and status = 0 returning * into o;
  if o.id is null then raise exception 'invalid order'; end if;
  if ok then update public.profiles set coins = coins + o.coins where id = o.user_id; end if;
end $$;

create function public.open_agency(agency_name text, owner_num bigint) returns void language plpgsql security definer set search_path='' as $$
declare u uuid;
begin
  if not public.admin() then raise exception 'not allowed'; end if;
  select id into u from public.profiles where num = owner_num;
  if u is null then raise exception 'invalid user'; end if;
  insert into public.agencies(name,owner) values (agency_name,u);
end $$;

create function public.invite_host(host_num bigint) returns void language plpgsql security definer set search_path='' as $$
declare a bigint; u uuid;
begin
  if not public.active() then raise exception 'not allowed'; end if;
  select id into a from public.agencies where owner = auth.uid();
  select id into u from public.profiles p where p.num = invite_host.host_num and not p.banned;
  if a is null or u is null then raise exception 'invalid invite'; end if;
  insert into public.members(user_id,agency_id) values (u,a);
end $$;

create function public.answer_invite(ok boolean) returns void language plpgsql security definer set search_path='' as $$
begin
  if not public.active() then raise exception 'not allowed'; end if;
  if ok then update public.members set accepted = true where user_id = auth.uid();
  else delete from public.members where user_id = auth.uid(); end if;
end $$;

-- يعلّم الهدايا التي ظهرت في التقرير، ولا يُدفع غيرها
create function public.salary_report() returns table(host text, host_num bigint, host_coins numeric, agency text, agency_coins numeric)
language plpgsql security definer set search_path='' as $$
begin
  if not public.admin() then raise exception 'not allowed'; end if;
  update public.gift_log g set reported = true where not g.paid and not g.reported and g.agency_id is not null;
  return query
    select p.name, p.num, sum(g.host_coins), string_agg(distinct a.name, '، '), sum(g.agency_coins)
    from public.gift_log g
    join public.profiles p on p.id = g.to_id
    left join public.agencies a on a.id = g.agency_id
    where g.reported and not g.paid
    group by p.id;
end $$;

create function public.mark_paid(host_num bigint) returns void language plpgsql security definer set search_path='' as $$
begin
  if not public.admin() then raise exception 'not allowed'; end if;
  update public.gift_log set paid = true where reported and not paid
    and to_id = (select id from public.profiles p where p.num = mark_paid.host_num);
end $$;

create function public.set_ban(user_num bigint, ban boolean) returns void language plpgsql security definer set search_path='' as $$
begin
  if not public.admin() then raise exception 'not allowed'; end if;
  update public.profiles set banned = ban where num = user_num and not is_admin;
  if not found then raise exception 'invalid user'; end if;
  if ban then delete from public.room_seats where user_id = (select id from public.profiles where num = user_num); end if;
end $$;

-- ========== المقاعد والملف الشخصي ==========
create function public.take_seat(room bigint, seat_no int) returns void language plpgsql security definer set search_path='' as $$
begin
  if not public.active() or not exists(select 1 from public.rooms where id = room and not closed) then
    raise exception 'not allowed'; end if;
  delete from public.room_seats where user_id = auth.uid();
  insert into public.room_seats values (room, seat_no, auth.uid());
end $$;

-- صاحب المقعد يغادر، أو صاحب الغرفة أو المدير يُنزله
create function public.leave_seat(room bigint, seat_no int) returns void language sql security definer set search_path='' as $$
  delete from public.room_seats s where s.room_id = room and s.seat = seat_no and public.active()
    and (s.user_id = auth.uid() or public.admin()
         or exists(select 1 from public.rooms r where r.id = room and r.owner = auth.uid()))
$$;

create function public.update_profile(new_name text, new_bio text, new_avatar text) returns void
language plpgsql security definer set search_path='' as $$
begin
  if not public.active() then raise exception 'not allowed'; end if;
  if new_avatar is not null and new_avatar not like 'https://%' then raise exception 'invalid avatar'; end if;
  update public.profiles set name = btrim(new_name), bio = new_bio, avatar_url = new_avatar where id = auth.uid();
end $$;

-- أصدقاء، متابَعون، متابِعون، مستوى الثروة والجاذبية، VIP
create function public.profile_card(user_num bigint) returns json language plpgsql security definer set search_path='' as $$
declare u public.profiles;
begin
  if not public.active() then raise exception 'not allowed'; end if;
  select * into u from public.profiles where num = user_num;
  if u.id is null then raise exception 'invalid user'; end if;
  if u.id <> auth.uid() then
    insert into public.visits(owner,visitor) values (u.id, auth.uid())
    on conflict (owner,visitor) do update set at = now();
  end if;
  return json_build_object(
    'num', u.num, 'name', u.name, 'bio', u.bio, 'avatar', u.avatar_url,
    'friends', (select count(*) from public.follows a join public.follows b
                on b.follower = a.followee and b.followee = a.follower where a.follower = u.id),
    'following', (select count(*) from public.follows where follower = u.id),
    'followers', (select count(*) from public.follows where followee = u.id),
    'visitors', (select count(*) from public.visits where owner = u.id),
    'wealth_level', floor(sqrt((select coalesce(sum(coins),0) from public.gift_log where from_id = u.id)/1000.0)),
    'charm_level', floor(sqrt((select coalesce(sum(coins),0) from public.gift_log where to_id = u.id)/1000.0)),
    'vip', (select coalesce(sum(coins),0) >= 80000 from public.orders
            where user_id = u.id and status = 1 and decided_at > now() - interval '30 days'));
end $$;

-- ========== الصلاحيات ==========
do $$ declare t text; begin
  foreach t in array array['profiles','rooms','messages','room_seats','gifts','packs','agents','orders','agencies',
    'members','settings','gift_log','tickets','follows','visits','blocks','dms','posts','reports'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- أعمدة الرصيد والإدارة والحظر غير مقروءة ولا قابلة للتعديل من التطبيق
grant select (id,num,name,avatar_url,bio) on public.profiles to authenticated;
grant select on public.rooms, public.messages, public.room_seats, public.gifts, public.packs, public.agents,
  public.orders, public.agencies, public.members, public.settings, public.tickets, public.follows,
  public.visits, public.blocks, public.dms, public.posts, public.reports to authenticated;
grant insert (name) on public.rooms to authenticated;
grant update (closed) on public.rooms to authenticated;
grant insert (room_id,body) on public.messages to authenticated;
grant insert (name,contact) on public.agents to authenticated;
grant update (host_pct,agency_pct) on public.settings to authenticated;
grant insert (body) on public.tickets to authenticated;
grant update (done) on public.tickets, public.reports to authenticated;
grant insert (followee), delete on public.follows to authenticated;
grant insert (blocked), delete on public.blocks to authenticated;
grant insert (to_id,body) on public.dms to authenticated;
grant insert (body), delete on public.posts to authenticated;
grant insert (target,reason) on public.reports to authenticated;

create policy r on public.profiles for select to authenticated using (public.active());
create policy r on public.rooms for select to authenticated using (public.active());
create policy i on public.rooms for insert to authenticated with check (public.active() and owner = auth.uid());
create policy u on public.rooms for update to authenticated using (public.admin()) with check (public.admin());
create policy r on public.messages for select to authenticated using (public.active());
create policy i on public.messages for insert to authenticated with check (public.active() and user_id = auth.uid()
  and exists(select 1 from public.rooms r where r.id = room_id and not r.closed));
create policy r on public.room_seats for select to authenticated using (public.active());
create policy r on public.gifts for select to authenticated using (true);
create policy r on public.packs for select to authenticated using (true);
create policy r on public.agents for select to authenticated using (public.active());
create policy i on public.agents for insert to authenticated with check (public.admin());
create policy r on public.orders for select to authenticated using (public.active() and (user_id = auth.uid() or public.admin()));
create policy r on public.agencies for select to authenticated using (public.active());
create policy r on public.members for select to authenticated using (public.active() and (user_id = auth.uid() or public.admin()
  or exists(select 1 from public.agencies a where a.id = agency_id and a.owner = auth.uid())));
create policy r on public.settings for select to authenticated using (public.active());
create policy u on public.settings for update to authenticated using (public.admin()) with check (public.admin());
create policy r on public.tickets for select to authenticated using (public.active() and (user_id = auth.uid() or public.admin()));
create policy i on public.tickets for insert to authenticated with check (public.active() and user_id = auth.uid());
create policy u on public.tickets for update to authenticated using (public.admin()) with check (public.admin());
create policy r on public.follows for select to authenticated using (public.active());
create policy i on public.follows for insert to authenticated with check (public.active() and follower = auth.uid());
create policy d on public.follows for delete to authenticated using (follower = auth.uid());
create policy r on public.visits for select to authenticated using (public.active() and owner = auth.uid());
create policy r on public.blocks for select to authenticated using (blocker = auth.uid());
create policy i on public.blocks for insert to authenticated with check (blocker = auth.uid());
create policy d on public.blocks for delete to authenticated using (blocker = auth.uid());

create function public.blocked_by(other uuid) returns boolean language sql stable security definer set search_path='' as
$$ select exists(select 1 from public.blocks where blocker = other and blocked = auth.uid()) $$;
create policy r on public.dms for select to authenticated using (public.active() and auth.uid() in (from_id,to_id));
create policy i on public.dms for insert to authenticated with check (public.active() and from_id = auth.uid() and not public.blocked_by(to_id));
create policy r on public.posts for select to authenticated using (public.active());
create policy i on public.posts for insert to authenticated with check (public.active() and user_id = auth.uid());
create policy d on public.posts for delete to authenticated using (user_id = auth.uid() or public.admin());
create policy r on public.reports for select to authenticated using (public.admin());
create policy i on public.reports for insert to authenticated with check (public.active() and from_id = auth.uid());
create policy u on public.reports for update to authenticated using (public.admin()) with check (public.admin());

revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;

alter publication supabase_realtime add table public.messages, public.room_seats, public.dms;
commit;
