-- P2 · INTELIGÊNCIA — estrutura inicial
-- Execute no Supabase SQL Editor. Acesso negado por padrão; autorize usuários em p2_usuarios.

create extension if not exists pgcrypto;

create table if not exists public.p2_usuarios (
  user_id uuid primary key references auth.users(id) on delete cascade,
  ativo boolean not null default true,
  autorizado_por uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create or replace function public.p2_pode_acessar()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.usuario_admin(), false)
      or exists (
        select 1 from public.p2_usuarios u
        where u.user_id = auth.uid() and u.ativo = true
      );
$$;

create table if not exists public.p2_individuos (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  apelido text,
  identificacao text,
  data_nascimento date,
  situacao text not null default 'Em análise',
  observacoes text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.p2_organizacoes (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  sigla text,
  situacao text not null default 'Em análise',
  integrantes text,
  informacoes text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.p2_investigacoes (
  id uuid primary key default gen_random_uuid(),
  titulo text not null,
  responsavel text,
  situacao text not null default 'Aberta',
  individuos text,
  organizacoes text,
  historico text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.p2_relatorios_inteligencia (
  id uuid primary key default gen_random_uuid(),
  titulo text not null,
  referencia text,
  investigacao_ref text,
  conteudo text not null,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.p2_anexos (
  id uuid primary key default gen_random_uuid(),
  tipo_vinculo text not null check (tipo_vinculo in ('individuo','organizacao','investigacao')),
  registro_id uuid not null,
  descricao text not null,
  storage_path text not null unique,
  file_name text not null,
  mime_type text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists p2_individuos_nome_idx on public.p2_individuos (nome);
create index if not exists p2_organizacoes_nome_idx on public.p2_organizacoes (nome);
create index if not exists p2_investigacoes_situacao_idx on public.p2_investigacoes (situacao);
create index if not exists p2_investigacoes_created_idx on public.p2_investigacoes (created_at desc);
create index if not exists p2_relatorios_created_idx on public.p2_relatorios_inteligencia (created_at desc);
create index if not exists p2_anexos_vinculo_idx on public.p2_anexos (tipo_vinculo, registro_id);

alter table public.p2_usuarios enable row level security;
alter table public.p2_individuos enable row level security;
alter table public.p2_organizacoes enable row level security;
alter table public.p2_investigacoes enable row level security;
alter table public.p2_relatorios_inteligencia enable row level security;
alter table public.p2_anexos enable row level security;

drop policy if exists p2_usuarios_admin_select on public.p2_usuarios;
create policy p2_usuarios_admin_select on public.p2_usuarios
for select to authenticated using (coalesce(public.usuario_admin(),false));
drop policy if exists p2_usuarios_self_select on public.p2_usuarios;
create policy p2_usuarios_self_select on public.p2_usuarios
for select to authenticated using (user_id = auth.uid());
drop policy if exists p2_usuarios_admin_write on public.p2_usuarios;
create policy p2_usuarios_admin_write on public.p2_usuarios
for all to authenticated using (coalesce(public.usuario_admin(),false))
with check (coalesce(public.usuario_admin(),false));

do $$
declare t text;
begin
  foreach t in array array[
    'p2_individuos','p2_organizacoes','p2_investigacoes',
    'p2_relatorios_inteligencia','p2_anexos'
  ] loop
    execute format('drop policy if exists p2_acesso_total on public.%I', t);
    execute format(
      'create policy p2_acesso_total on public.%I for all to authenticated using (public.p2_pode_acessar()) with check (public.p2_pode_acessar())',
      t
    );
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;

grant execute on function public.p2_pode_acessar() to authenticated;

-- Bucket privado para fotos, vídeos e documentos vinculados aos registros P2.
insert into storage.buckets (id, name, public, file_size_limit)
values ('p2-arquivos', 'p2-arquivos', false, 31457280)
on conflict (id) do update set public = false, file_size_limit = 31457280;

drop policy if exists p2_storage_select on storage.objects;
create policy p2_storage_select on storage.objects
for select to authenticated
using (bucket_id = 'p2-arquivos' and public.p2_pode_acessar());

drop policy if exists p2_storage_insert on storage.objects;
create policy p2_storage_insert on storage.objects
for insert to authenticated
with check (bucket_id = 'p2-arquivos' and public.p2_pode_acessar());

drop policy if exists p2_storage_delete on storage.objects;
create policy p2_storage_delete on storage.objects
for delete to authenticated
using (bucket_id = 'p2-arquivos' and public.p2_pode_acessar());

-- Para autorizar um policial, execute como administrador substituindo o UUID:
-- insert into public.p2_usuarios (user_id, ativo, autorizado_por)
-- values ('UUID-DO-USUARIO', true, auth.uid())
-- on conflict (user_id) do update set ativo = true;
