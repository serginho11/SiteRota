import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

function normalizar(valor: string) {
  return valor.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9]/g, "");
}

function gerarMatricula() {
  return String(100000 + Math.floor(Math.random() * 900000));
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const authHeader = req.headers.get("Authorization") || "";
    const jwt = authHeader.replace(/^Bearer\s+/i, "");
    if (!jwt) return json({ error: "Sessão Supabase ausente." }, 401);

    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const botToken = Deno.env.get("DISCORD_BOT_TOKEN");
    const guildId = Deno.env.get("DISCORD_GUILD_ID");

    if (!supabaseUrl || !anonKey || !serviceKey || !botToken || !guildId) {
      console.error("Missing server environment configuration.");
      return json({ error: "Configuração do servidor incompleta. Verifique os secrets da Edge Function." }, 500);
    }

    const authClient = createClient(supabaseUrl, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await authClient.auth.getUser(jwt);
    if (authError || !authData.user) return json({ error: "Sessão inválida. Entre novamente pelo Discord." }, 401);

    const user = authData.user;
    const discordIdentity = (user.identities || []).find((identity: any) => identity.provider === "discord");
    const discordId = String(
      discordIdentity?.identity_data?.sub ||
      discordIdentity?.identity_data?.provider_id ||
      user.user_metadata?.sub ||
      user.user_metadata?.provider_id ||
      ""
    );
    if (!/^\d{17,20}$/.test(discordId)) {
      return json({ error: "Não foi possível identificar seu ID do Discord. Saia e entre novamente." }, 403);
    }

    const memberResponse = await fetch(
      `https://discord.com/api/v10/guilds/${guildId}/members/${discordId}`,
      { headers: { Authorization: `Bot ${botToken}` } },
    );
    if (memberResponse.status === 404) return json({ error: "Acesso negado: você não pertence ao servidor Discord da ROTA." }, 403);
    if (!memberResponse.ok) {
      console.error("Discord member lookup failed:", memberResponse.status, await memberResponse.text());
      return json({ error: "Não foi possível validar sua participação no servidor ROTA." }, 502);
    }

    const member = await memberResponse.json();
    const roleIds: string[] = Array.isArray(member.roles) ? member.roles.map(String) : [];
    const admin = createClient(supabaseUrl, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: mappings, error: mappingError } = await admin
      .from("discord_role_mappings")
      .select("role_id, role_kind, mapped_value, enabled")
      .eq("enabled", true);
    if (mappingError) throw new Error("Falha ao consultar o mapeamento de cargos.");

    const assigned = (mappings || []).filter((mapping: any) => roleIds.includes(String(mapping.role_id)));
    const rankMappings = assigned.filter((mapping: any) => mapping.role_kind === "patente");
    const sectionMappings = assigned.filter((mapping: any) => mapping.role_kind === "secao");
    const section = sectionMappings.length ? String(sectionMappings[0].mapped_value) : null;

    const { data: ranks, error: ranksError } = await admin.from("patentes").select("id, nome, ordem, ativo");
    if (ranksError) throw new Error("Falha ao consultar as patentes cadastradas.");
    const rank = rankMappings
      .map((mapping: any) => (ranks || []).find((item: any) => normalizar(item.nome) === normalizar(String(mapping.mapped_value))))
      .find(Boolean);
    const patenteId = rank?.id ?? null;

    const discordName = member.nick || member.user?.global_name || member.user?.username ||
      user.user_metadata?.full_name || user.user_metadata?.name || "Policial ROTA";
    const existingById = await admin.from("profiles").select("id, matricula, ativo, is_admin, discord_user_id")
      .eq("id", user.id).maybeSingle();
    if (existingById.error) throw new Error("Falha ao consultar o perfil atual.");

    const existingByDiscord = await admin.from("profiles").select("id, matricula, ativo, is_admin")
      .eq("discord_user_id", discordId).maybeSingle();
    if (existingByDiscord.error) throw new Error("Falha ao consultar a identidade Discord.");
    if (existingByDiscord.data && existingByDiscord.data.id !== user.id) {
      return json({ error: "Esta conta Discord já está associada a outro cadastro. Procure um administrador." }, 409);
    }

    const existing = existingById.data;
    if (existing && existing.ativo === false) {
      return json({ error: "Seu cadastro está desativado. Procure um administrador." }, 403);
    }

    let matricula = existing?.matricula || existingByDiscord.data?.matricula || "";
    if (!matricula) {
      let found = false;
      for (let attempt = 0; attempt < 30; attempt++) {
        const candidate = gerarMatricula();
        const { data: collision, error: collisionError } = await admin.from("profiles").select("id").eq("matricula", candidate).maybeSingle();
        if (collisionError) throw new Error("Não foi possível verificar a disponibilidade da matrícula.");
        if (!collision) { matricula = candidate; found = true; break; }
      }
      if (!found) throw new Error("Não foi possível gerar uma matrícula exclusiva. Tente novamente.");
    }

    const profilePayload: Record<string, unknown> = {
      id: user.id,
      matricula,
      nome_completo: String(discordName).slice(0, 150),
      patente_id: patenteId,
      secao: section,
      discord_user_id: discordId,
      ativo: true,
      is_admin: existing?.is_admin === true,
      updated_at: new Date().toISOString(),
    };

    const { data: profile, error: profileError } = await admin
      .from("profiles")
      .upsert(profilePayload, { onConflict: "id" })
      .select("id, matricula, nome_completo, patente_id, funcao, secao, ativo, is_admin")
      .single();
    if (profileError) {
      console.error("Profile upsert failed:", profileError.message);
      return json({ error: "Não foi possível criar seu cadastro. Confira se a migração SQL foi executada." }, 500);
    }

    await admin.from("discord_members").update({
      linked_profile_id: profile.id,
      username: member.user?.username || null,
      global_name: member.user?.global_name || null,
      nickname: member.nick || null,
      role_ids: roleIds,
      is_in_guild: true,
      last_synced_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    }).eq("discord_user_id", discordId);

    return json({
      success: true,
      profile: {
        ...profile,
        patente: rank?.nome || null,
      },
      created: !existing,
    });
  } catch (error) {
    console.error("discord-provision error:", error);
    return json({ error: error instanceof Error ? error.message : "Erro interno ao preparar cadastro." }, 500);
  }
});
