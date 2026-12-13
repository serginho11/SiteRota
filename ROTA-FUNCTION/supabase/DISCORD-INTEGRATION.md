# Integração Discord ↔ SiteRota

Branch de trabalho: `integracao/discord-supabase`

## O que esta etapa prepara

- Uma tabela `discord_members` para espelhar os membros do servidor e seus cargos.
- Uma tabela `discord_role_mappings` para mapear IDs de cargos para patente e seção.
- O campo `profiles.discord_user_id` para vincular um policial ao ID Discord.
- A Edge Function `discord-sync`, que recebe sincronizações autenticadas do bot.
- RLS: usuários comuns só podem ler o próprio vínculo; o navegador não pode gravar membros nem alterar o mapa de cargos.

Esta etapa não altera o login atual, não promove perfis automaticamente e não concede permissões administrativas com base em cargos. A associação de contas e a sincronização efetiva de patente/permissões serão ativadas após validar os IDs reais dos cargos e a regra de vínculo com as matrículas.

## 1. Aplicar a migração SQL

No painel Supabase do projeto ROTA, abra **SQL Editor**, crie uma consulta e execute o arquivo:

`banco de dados/discord_integration.sql`

A migração é idempotente para tabelas/colunas/índices/policies criados por ela. Antes de executar, confirme que o schema atual contém `public.profiles`, `public.patentes` e a função `public.usuario_admin()`.

## 2. Configurar os secrets da Edge Function

No Supabase, abra **Edge Functions → Secrets** e configure:

- `ROTA_DISCORD_SYNC_SECRET`: gere um segredo aleatório longo (pelo menos 32 bytes). Não use o token do bot.
- `ROTA_DISCORD_GUILD_ID`: ID do servidor Discord oficial.

A plataforma já fornece `SUPABASE_URL` e `SUPABASE_SERVICE_ROLE_KEY` às Edge Functions. Nunca copie a service role para o site, bot ou GitHub.

## 3. Publicar a função

A partir da pasta `ROTA-FUNCTION`, usando Supabase CLI:

```bash
supabase functions deploy discord-sync --project-ref vyngwssfxywzazfnadip
```

A função usa autenticação própria por `x-rota-bot-secret`; por isso `verify_jwt = false` está definido em `supabase/config.toml`. Não remova a validação do segredo no código.

## 4. Contrato HTTP esperado pelo bot

Endpoint:

`https://vyngwssfxywzazfnadip.supabase.co/functions/v1/discord-sync`

Headers:

- `Content-Type: application/json`
- `x-rota-bot-secret: <segredo configurado no Supabase>`
- `apikey: <publishable key do projeto>`

Exemplo de corpo:

```json
{
  "guild_id": "ID_DO_SERVIDOR",
  "members": [
    {
      "user_id": "ID_DO_USUARIO",
      "username": "usuario",
      "global_name": "Nome exibido",
      "nickname": "Nome no servidor",
      "avatar_hash": null,
      "role_ids": ["ID_DO_CARGO"],
      "joined_at": "2026-01-01T12:00:00.000Z"
    }
  ],
  "removed_ids": []
}
```

Envie até 500 membros por chamada. Para remoções, informe os IDs em `removed_ids`; o registro será mantido para histórico, mas marcado como fora do servidor. Uma sincronização inicial deve buscar todos os membros do servidor e enviar lotes, sem assumir que uma lista parcial representa todos os membros.

## 5. Próxima etapa

1. Confirmar que a migração foi aplicada e a função publicada.
2. Conectar o bot já instalado no computador ao endpoint.
3. Fazer uma sincronização inicial e conferir os registros.
4. Levantar os IDs dos cargos de patente e das seções P1–P5.
5. Definir como vincular com segurança cada Discord ID à matrícula já cadastrada.
6. Só então ativar a sincronização de patente e permissões do portal.

## Segurança

- Não colocar token do bot, segredo de sincronização, OAuth client secret ou service role no HTML, GitHub ou mensagens.
- O bot deve usar o segredo de sincronização apenas no arquivo `.env` local.
- A chave publishable é pública, mas não substitui o segredo privado do bot.
- Não habilitar promoção automática para administrador sem aprovação explícita e mapeamento controlado.
