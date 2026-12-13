-- Estrutura para vincular uma conta autenticada do SiteRota a uma conta Discord.
-- A associação só deve ser criada após confirmação de código de uso único no Discord.
-- Não associar automaticamente por username, apelido ou nome civil.

create table if not exists public.discord_account_links (
  discord_user_id text primary key,
  profile_id text not null unique,
  linked_at timestamptz not null default now(),
  verified_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists discord_account_links_profile_id_idx
  on public.discord_account_links (profile_id);

create table if not exists public.discord_link_codes (
  id uuid primary key default gen_random_uuid(),
  profile_id text not null,
  code_hash text not null unique,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists discord_link_codes_profile_id_idx
  on public.discord_link_codes (profile_id);

create index if not exists discord_link_codes_expires_at_idx
  on public.discord_link_codes (expires_at);

alter table public.discord_account_links enable row level security;
alter table public.discord_link_codes enable row level security;

-- Sem políticas para acesso direto pelo navegador.
-- As operações serão feitas por Edge Functions com validação de identidade
-- e privilégios administrativos somente no servidor.
