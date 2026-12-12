import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...corsHeaders, "Content-Type": "application/json" },
});

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Método não permitido." }, 405);

  try {
    const expectedToken = Deno.env.get("ROTA_BOOTSTRAP_TOKEN");
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!expectedToken || !supabaseUrl || !serviceRoleKey) {
      return json({ error: "Configuração do servidor incompleta." }, 500);
    }

    const body = await req.json();
    const suppliedToken = String(body?.setup_token ?? "");
    const password = String(body?.password ?? "");
    if (suppliedToken.length < 20 || suppliedToken !== expectedToken) {
      return json({ error: "Código de ativação inválido." }, 401);
    }
    if (password.length < 10) return json({ error: "A senha precisa ter pelo menos 10 caracteres." }, 400);

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    // O bootstrap só funciona enquanto não houver nenhum perfil cadastrado.
    const { count, error: countError } = await admin
      .from("profiles").select("id", { count: "exact", head: true });
    if (countError) throw countError;
    if ((count ?? 0) > 0) return json({ error: "O cadastro inicial já foi utilizado. Entre pelo login normal." }, 409);

    const { data: patente, error: patenteError } = await admin
      .from("patentes").select("id").eq("nome", "1º Tenente").eq("ativo", true).single();
    if (patenteError || !patente) {
      return json({ error: "A patente 1º Tenente não foi encontrada. Execute o SQL de preparação e tente novamente." }, 400);
    }

    let matricula = "";
    for (let tentativa = 0; tentativa < 30; tentativa++) {
      const bytes = new Uint32Array(1);
      crypto.getRandomValues(bytes);
      matricula = String(bytes[0] % 1000000).padStart(6, "0");
      const { data: existente, error } = await admin.from("profiles").select("id").eq("matricula", matricula).maybeSingle();
      if (error) throw error;
      if (!existente) break;
      matricula = "";
    }
    if (!matricula) throw new Error("Não foi possível gerar uma matrícula única. Tente novamente.");

    const email = `${matricula}@login.rota.local`;
    const { data: created, error: createError } = await admin.auth.admin.createUser({
      email, password, email_confirm: true,
      user_metadata: { nome_completo: "Sergio Vitor", primeiro_acesso: true },
    });
    if (createError || !created.user) throw createError ?? new Error("Falha ao criar usuário.");

    const { error: profileError } = await admin.from("profiles").insert({
      id: created.user.id,
      matricula,
      nome_completo: "Sergio Vitor",
      patente_id: patente.id,
      ativo: true,
      is_admin: true,
    });
    if (profileError) {
      await admin.auth.admin.deleteUser(created.user.id);
      throw profileError;
    }

    return json({ success: true, matricula, nome: "Sergio Vitor", patente: "1º Tenente", is_admin: true });
  } catch (error) {
    console.error("bootstrap-admin error:", error);
    return json({ error: error instanceof Error ? error.message : "Erro interno ao ativar administrador." }, 500);
  }
});
