import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function response(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function base64(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary);
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") return response({ error: "Method not allowed" }, 405);

  const authorization = request.headers.get("Authorization");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const supabaseKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!authorization || !supabaseUrl || !supabaseKey) {
    return response({ error: "Authentication is required" }, 401);
  }

  let roomId: number;
  try {
    const body = await request.json();
    roomId = Number(body?.roomId);
  } catch {
    return response({ error: "Invalid request body" }, 400);
  }
  if (!Number.isSafeInteger(roomId) || roomId < 1) {
    return response({ error: "Invalid room" }, 400);
  }

  const client = createClient(supabaseUrl, supabaseKey, {
    auth: { persistSession: false },
    global: { headers: { Authorization: authorization } },
  });
  const { data: userData, error: userError } = await client.auth.getUser();
  if (userError || !userData.user) return response({ error: "Authentication failed" }, 401);

  const { data: profile, error: profileError } = await client.rpc("my_profile");
  if (profileError || !profile || profile.banned) {
    return response({ error: "Active account required" }, 403);
  }
  const { data: room, error: roomError } = await client
    .from("rooms")
    .select("id")
    .eq("id", roomId)
    .eq("closed", false)
    .maybeSingle();
  if (roomError || !room) return response({ error: "Open room required" }, 403);

  const turnUrls = (Deno.env.get("TURN_URLS") ?? "")
    .split(",")
    .map((url) => url.trim())
    .filter(Boolean);
  const sharedSecret = Deno.env.get("TURN_SHARED_SECRET");
  if (turnUrls.length === 0 || !sharedSecret) {
    return response({ error: "Voice relay is not configured" }, 503);
  }

  const expiresAt = Math.floor(Date.now() / 1000) + 3600;
  const username = `${expiresAt}:${userData.user.id}`;
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(sharedSecret),
    { name: "HMAC", hash: "SHA-1" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(username)),
  );

  return response({
    iceServers: [
      { urls: "stun:stun.l.google.com:19302" },
      { urls: turnUrls, username, credential: base64(signature) },
    ],
  });
});
