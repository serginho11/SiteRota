-- Integração Discord <-> SiteRota
-- Aplicar no Supabase SQL Editor ou via Supabase CLI.
-- A sincronização deve ser feita por Edge Function usando service_role no servidor.
-- Nunca coloque o token do bot ou a service_role key no navegador ou neste repositório.

create table if not exists public.discord_members (
  discord_user_id text primary key,
  guild_id text not null,
  username text,
  global_name text,
  nickname text,
  role_ids text[] not null default '{}',
  is_in_guild boolean not null default true,
  linked_profile_id text,
  last_synced_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists discord_members_guild_id_idx
  on public.discord_members (guild_id);

create index if not exists discord_members_linked_profile_id_idx
  on public.discord_members (linked_profile_id);

comment on table public.discord_members is
  'Espelho dos membros do servidor Discord sincronizados pelo bot; acesso operacional via backend.';

comment on column public.discord_members.linked_profile_id is
  'ID do perfil em public.perfis, armazenado como texto para evitar acoplamento ao tipo da chave existente.';

create table if not exists public.discord_role_mappings (
  role_id text primary key,
  role_name text not null,
  role_kind text not null check (role_kind in ('patente', 'secao', 'permissao')),
  mapped_value text not null,
  enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

comment on table public.discord_role_mappings is
  'Mapeamento configurável de IDs de cargos Discord para patentes, seções (P1-P5) e permissões do SiteRota.';

create index if not exists discord_role_mappings_kind_enabled_idx
  on public.discord_role_mappings (role_kind, enabled);

alter table public.discord_members enable row level security;
alter table public.discord_role_mappings enable row level security;

-- Sem políticas para usuários comuns: RLS bloqueia acesso direto.
-- A Edge Function autorizada usa a service_role somente no ambiente servidor.
