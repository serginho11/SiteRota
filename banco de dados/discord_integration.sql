-- Integração Discord do Portal ROTA
-- Aplicar no Supabase SQL Editor depois de revisar o schema existente.
-- Não altera autenticação, patentes ou permissões atuais dos perfis.

create extension if not exists pgcrypto;

alter table public.profiles
  add column if not exists discord_user_id text;

create unique index if not exists profiles_discord_user_id_uidx
  on public.profiles (discord_user_id)
  where discord_user_id is not null;

create table if not exists public.discord_members (
  discord_user_id text primary key
    check (discord_user_id ~ '^[0-9]{17,20}$'),
  guild_id text not null
    check (guild_id ~ '^[0-9]{17,20}$'),
  username text not null,
  global_name text,
  nickname text,
  avatar_hash text,
  role_ids text[] not null default '{}',
  is_member boolean not null default true,
  discord_joined_at timestamptz,
  last_synced_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint discord_members_role_ids_valid
    check (cardinality(role_ids) <= 250)
);

create index if not exists discord_members_guild_member_idx
  on public.discord_members (guild_id, is_member);

create index if not exists discord_members_role_ids_gin_idx
  on public.discord_members using gin (role_ids);

-- Mapeamento configurável: um cargo do Discord pode corresponder a patente
-- e/ou seção. Nenhum cargo concede administrador automaticamente por padrão.
create table if not exists public.discord_role_mappings (
  discord_role_id text primary key
    check (discord_role_id ~ '^[0-9]{17,20}$'),
  discord_role_name text not null,
  patente_id bigint references public.patentes(id) on delete set null,
  secao text check (secao is null or secao in ('P1','P2','P3','P4','P5')),
  grants_admin boolean not null default false,
  active boolean not null default true,
  updated_at timestamptz not null default now()
);

alter table public.discord_members enable row level security;
alter table public.discord_role_mappings enable row level security;

-- O bot acessa estas tabelas exclusivamente com a service role na Edge Function.
-- Policial autenticado só pode consultar o próprio vínculo; administrador pode
-- consultar todos. Não há políticas de escrita para usuários do navegador.
revoke all on public.discord_members from anon, authenticated;
grant select on public.discord_members to authenticated;

drop policy if exists discord_members_self_or_admin_read on public.discord_members;
create policy discord_members_self_or_admin_read
  on public.discord_members
  for select
  to authenticated
  using (
    public.usuario_admin()
    or exists (
      select 1
      from public.profiles p
      where p.id = auth.uid()
        and p.discord_user_id = discord_members.discord_user_id
        and p.ativo = true
    )
  );

-- O mapeamento de cargos fica fechado ao navegador. Configure via SQL Editor
-- ou por uma futura tela administrativa com validação no servidor.
revoke all on public.discord_role_mappings from anon, authenticated;

comment on table public.discord_members is
  'Espelho de membros do servidor Discord oficial; escrita exclusiva pela Edge Function.';
comment on table public.discord_role_mappings is
  'Mapa de cargos Discord para patente/seção; não concede permissões sem regra explícita.';
