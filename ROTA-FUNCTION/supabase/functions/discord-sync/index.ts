import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-rota-bot-secret",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { ...corsHeaders, "Content-Type": "application/json" },
});

function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let mismatch = 0;
  for (let i = 0; i < a.length; i++) mismatch |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return mismatch === 0;
}

const isSnowflake = (value: unknown): value is string =>
  typeof value === "string" && /^[0-9]{17,20}$/.test(value);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Método não permitido." }, 405);

  try {
    const expectedSecret = Deno.env.get("ROTA_DISCORD_SYNC_SECRET") ?? "";
    const expectedGuildId = Deno.env.get("ROTA_DISCORD_GUILD_ID") ?? "";
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const suppliedSecret = req.headers.get("x-rota-bot-secret") ?? "";

    if (!expectedSecret || !expectedGuildId || !supabaseUrl || !serviceRoleKey) {
      return json({ error: "Configuração do servidor incompleta." }, 500);
    }
    if (!safeEqual(suppliedSecret, expectedSecret)) {
      return json({ error: "Não autorizado." }, 401);
    }

    const raw = await req.json();
    if (!raw || raw.guild_id !== expectedGuildId) {
      return json({ error: "Servidor Discord não autorizado." }, 403);
    }

    const membersInput = Array.isArray(raw.members) ? raw.members : [];
    const removedInput = Array.isArray(raw.removed_ids) ? raw.removed_ids : [];
    if (membersInput.length > 500 || removedInput.length > 500) {
      return json({ error: "Envie no máximo 500 membros ou remoções por requisição." }, 413);
    }
    if (membersInput.length === 0 && removedInput.length === 0) {
      return json({ error: "Nenhum membro ou remoção foi informado." }, 400);
    }

    const now = new Date().toISOString();
    const rows = [];
    for (const item of membersInput) {
      if (!item || !isSnowflake(item.user_id)) {
        return json({ error: "Foi encontrado um ID de usuário Discord inválido." }, 400);
      }
      const roleIds = Array.isArray(item.role_ids) ? item.role_ids : [];
      if (roleIds.length > 250 || !roleIds.every(isSnowflake)) {
        return json({ error: "Lista de cargos inválida." }, 400);
      }
      const username = String(item.username ?? "").trim();
      if (!username || username.length > 64) {
        return json({ error: "Nome de usuário inválido." }, 400);
      }

      rows.push({
        discord_user_id: item.user_id,
        guild_id: expectedGuildId,
        username,
        global_name: item.global_name ? String(item.global_name).slice(0, 100) : null,
        nickname: item.nickname ? String(item.nickname).slice(0, 100) : null,
        avatar_hash: item.avatar_hash ? String(item.avatar_hash).slice(0, 128) : null,
        role_ids: [...new Set(roleIds)],
        is_member: true,
        discord_joined_at: item.joined_at ?? null,
        last_synced_at: now,
        updated_at: now,
      });
    }

    const removedIds = [...new Set(removedInput)];
    if (!removedIds.every(isSnowflake)) {
      return json({ error: "Foi encontrado um ID de remoção inválido." }, 400);
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    if (rows.length) {
      const { error } = await admin.from("discord_members")
        .upsert(rows, { onConflict: "discord_user_id" });
      if (error) throw error;
    }

    if (removedIds.length) {
      const { error } = await admin.from("discord_members")
        .update({
          is_member: false,
          role_ids: [],
          last_synced_at: now,
          updated_at: now,
        })
        .eq("guild_id", expectedGuildId)
        .in("discord_user_id", removedIds);
      if (error) throw error;
    }

    return json({
      success: true,
      received: rows.length,
      marked_as_left: removedIds.length,
      synced_at: now,
    });
  } catch (error) {
    console.error("discord-sync error:", error);
    return json({ error: "Falha ao sincronizar membros Discord." }, 500);
  }
});
