create table public.voice_signals (
    id bigint generated always as identity primary key,
    room_id bigint not null references public.rooms(id) on delete cascade,
    sender uuid not null default auth.uid() references public.profiles(id) on delete cascade,
    recipient uuid references public.profiles(id) on delete cascade,
    kind text not null check (kind in ('join', 'offer', 'answer', 'ice', 'leave')),
    payload jsonb,
    created_at timestamptz not null default now(),
    check (recipient is null or recipient <> sender),
    check (
        (kind = 'join' and payload is not null and jsonb_typeof(payload) = 'object'
            and octet_length(payload::text) <= 1024)
        or (kind in ('offer', 'answer') and payload is not null
            and jsonb_typeof(payload) = 'object'
            and octet_length(payload::text) <= 32768)
        or (kind = 'ice' and payload is not null and jsonb_typeof(payload) = 'object'
            and octet_length(payload::text) <= 8192)
        or (kind = 'leave' and payload is null)
    )
);

create index voice_signals_room_created_idx
    on public.voice_signals(room_id, created_at);

create function public.prune_voice_signals()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
    delete from public.voice_signals
    where created_at < now() - interval '24 hours';
    return null;
end
$$;

revoke all on function public.prune_voice_signals() from public, anon, authenticated;

create trigger prune_old_voice_signals
    after insert on public.voice_signals
    for each statement execute function public.prune_voice_signals();

alter table public.voice_signals enable row level security;
revoke all on public.voice_signals from anon, authenticated;
grant select, insert on public.voice_signals to authenticated;

create policy voice_signals_read_room on public.voice_signals
    for select to authenticated
    using (
        public.active()
        and exists (
            select 1 from public.rooms
            where rooms.id = voice_signals.room_id
              and not rooms.closed
        )
        and (recipient is null or recipient = auth.uid() or sender = auth.uid())
    );

create policy voice_signals_insert_room on public.voice_signals
    for insert to authenticated
    with check (
        public.active()
        and sender = auth.uid()
        and exists (
            select 1 from public.rooms
            where rooms.id = voice_signals.room_id
              and not rooms.closed
        )
    );

do $$
begin
    if not exists (
        select 1 from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public'
          and tablename = 'voice_signals'
    ) then
        alter publication supabase_realtime add table public.voice_signals;
    end if;
end
$$;
