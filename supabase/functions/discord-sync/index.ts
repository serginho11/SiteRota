import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return Response.json({ error: "Method not allowed" }, { status: 405, headers: corsHeaders });
  }

  const expectedSecret = Deno.env.get("DISCORD_SYNC_SECRET");
  const suppliedSecret = req.headers.get("x-sync-secret");

  if (!expectedSecret || !suppliedSecret || suppliedSecret !== expectedSecret) {
    return Response.json({ error: "Unauthorized" }, { status: 401, headers: corsHeaders });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    return Response.json({ error: "Server configuration missing" }, { status: 500, headers: corsHeaders });
  }

  try {
    const body = await req.json();
    const guildId = String(body.guild_id ?? "");
    const action = String(body.action ?? "upsert");
    const members = Array.isArray(body.members) ? body.members : [body.member];

    if (!guildId || members.length === 0 || members.some((m: any) => !m || !/^\d{17,20}$/.test(String(m.discord_user_id ?? "")))) {
      return Response.json({ error: "Invalid guild_id or member payload" }, { status: 400, headers: corsHeaders });
    }

    if (action !== "upsert" && action !== "remove") {
      return Response.json({ error: "Invalid action" }, { status: 400, headers: corsHeaders });
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const rows = members.map((m: any) => ({
      discord_user_id: String(m.discord_user_id),
      guild_id: guildId,
      username: m.username ? String(m.username).slice(0, 100) : null,
      global_name: m.global_name ? String(m.global_name).slice(0, 100) : null,
      nickname: m.nickname ? String(m.nickname).slice(0, 100) : null,
      role_ids: Array.isArray(m.role_ids) ? m.role_ids.map((id: unknown) => String(id)).filter((id: string) => /^\d{17,20}$/.test(id)) : [],
      is_in_guild: action !== "remove",
      last_synced_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    }));

    const { error } = await supabase
      .from("discord_members")
      .upsert(rows, { onConflict: "discord_user_id" });

    if (error) {
      console.error("Discord sync database error:", error.message);
      return Response.json({ error: "Database write failed" }, { status: 500, headers: corsHeaders });
    }

    return Response.json({ ok: true, processed: rows.length }, { headers: corsHeaders });
  } catch {
    return Response.json({ error: "Invalid request body" }, { status: 400, headers: corsHeaders });
  }
});
