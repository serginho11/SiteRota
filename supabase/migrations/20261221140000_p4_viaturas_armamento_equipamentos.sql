-- P4 · Controle de Viaturas, Armamento e Equipamentos
-- Execute no Supabase SQL Editor. Todas as movimentações ficam registradas; o catálogo não representa estoque.

create extension if not exists pgcrypto;

create or replace function public.p4_usuario_autorizado()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.usuario_admin(), false) or exists (
    select 1
    from public.registro_efetivo re
    where re.profile_id = auth.uid()
      and lower(coalesce(re.status,'')) in ('ativo','active')
      and (
        lower(coalesce(re.funcao,'')) in (
          'responsável p4','responsavel p4',
          'auxiliar p4','chefe de seção','chefe de secao'
        )
      )
  );
$$;

create table if not exists public.p4_viaturas (
  id uuid primary key default gen_random_uuid(),
  prefixo text not null unique,
  modelo text not null,
  companhia text,
  pelotao text not null,
  equipe text,
  comandante text,
  motorista text,
  integrantes text,
  situacao text not null default 'disponivel'
    check (situacao in ('disponivel','em_uso','indisponivel')),
  observacoes text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.p4_viaturas_limites (
  id uuid primary key default gen_random_uuid(),
  pelotao text not null unique,
  quantidade integer not null default 0 check (quantidade >= 0),
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);

create table if not exists public.p4_viaturas_historico (
  id uuid primary key default gen_random_uuid(),
  viatura_id uuid not null references public.p4_viaturas(id) on delete cascade,
  autor_id uuid references auth.users(id) on delete set null,
  autor_nome text,
  descricao text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.p4_itens_catalogo (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  categoria text not null default 'Equipamento',
  ativo boolean not null default true,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (nome, categoria)
);

create table if not exists public.p4_movimentacoes (
  id uuid primary key default gen_random_uuid(),
  policial_id uuid not null references auth.users(id) on delete restrict,
  policial_nome text not null,
  item_id uuid references public.p4_itens_catalogo(id) on delete set null,
  item_nome text not null,
  quantidade_retirada integer not null check (quantidade_retirada > 0),
  quantidade_devolvida integer not null default 0 check (quantidade_devolvida >= 0),
  quantidade_perdida integer not null default 0 check (quantidade_perdida >= 0),
  viatura_id uuid references public.p4_viaturas(id) on delete set null,
  equipe text,
  status text not null default 'pendente' check (status in ('pendente','devolvido')),
  created_at timestamptz not null default now(),
  devolvido_em timestamptz,
  constraint p4_movimentacao_saldo_valido check (quantidade_devolvida + quantidade_perdida <= quantidade_retirada)
);

create table if not exists public.p4_devolucoes (
  id uuid primary key default gen_random_uuid(),
  movimentacao_id uuid not null references public.p4_movimentacoes(id) on delete restrict,
  policial_id uuid not null references auth.users(id) on delete restrict,
  policial_nome text not null,
  quantidade integer not null check (quantidade > 0),
  created_at timestamptz not null default now()
);

create table if not exists public.p4_ocorrencias_perda (
  id uuid primary key default gen_random_uuid(),
  movimentacao_id uuid not null references public.p4_movimentacoes(id) on delete restrict,
  policial_id uuid not null references auth.users(id) on delete restrict,
  policial_nome text not null,
  item_nome text not null,
  quantidade integer not null check (quantidade > 0),
  motivo text not null,
  descricao text not null,
  viatura_id uuid references public.p4_viaturas(id) on delete set null,
  equipe text,
  status text not null default 'pendente_analise' check (status in ('pendente_analise','resolvido')),
  observacoes_responsavel text,
  providencias text,
  analisado_por uuid references auth.users(id) on delete set null,
  analisado_por_nome text,
  analisado_em timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists p4_viaturas_pelotao_idx on public.p4_viaturas(pelotao);
create index if not exists p4_movimentacoes_policial_idx on public.p4_movimentacoes(policial_id, created_at desc);
create index if not exists p4_movimentacoes_status_idx on public.p4_movimentacoes(status);
create index if not exists p4_perdas_status_idx on public.p4_ocorrencias_perda(status, created_at desc);
create index if not exists p4_historico_viatura_idx on public.p4_viaturas_historico(viatura_id, created_at desc);

create or replace function public.p4_atualizar_timestamp()
returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end; $$;

drop trigger if exists p4_viaturas_updated_at on public.p4_viaturas;
create trigger p4_viaturas_updated_at before update on public.p4_viaturas
for each row execute function public.p4_atualizar_timestamp();

drop trigger if exists p4_limites_updated_at on public.p4_viaturas_limites;
create trigger p4_limites_updated_at before update on public.p4_viaturas_limites
for each row execute function public.p4_atualizar_timestamp();

alter table public.p4_viaturas enable row level security;
alter table public.p4_viaturas_limites enable row level security;
alter table public.p4_viaturas_historico enable row level security;
alter table public.p4_itens_catalogo enable row level security;
alter table public.p4_movimentacoes enable row level security;
alter table public.p4_ocorrencias_perda enable row level security;

drop policy if exists p4_viaturas_select on public.p4_viaturas;
create policy p4_viaturas_select on public.p4_viaturas for select to authenticated using (true);
drop policy if exists p4_viaturas_write on public.p4_viaturas;
create policy p4_viaturas_write on public.p4_viaturas for all to authenticated
using (public.p4_usuario_autorizado()) with check (public.p4_usuario_autorizado());

drop policy if exists p4_limites_select on public.p4_viaturas_limites;
create policy p4_limites_select on public.p4_viaturas_limites for select to authenticated using (true);
drop policy if exists p4_limites_write on public.p4_viaturas_limites;
create policy p4_limites_write on public.p4_viaturas_limites for all to authenticated
using (public.p4_usuario_autorizado()) with check (public.p4_usuario_autorizado());

drop policy if exists p4_historico_select on public.p4_viaturas_historico;
create policy p4_historico_select on public.p4_viaturas_historico for select to authenticated using (true);
drop policy if exists p4_historico_insert on public.p4_viaturas_historico;
create policy p4_historico_insert on public.p4_viaturas_historico for insert to authenticated
with check (public.p4_usuario_autorizado() and autor_id = auth.uid());

drop policy if exists p4_itens_select on public.p4_itens_catalogo;
create policy p4_itens_select on public.p4_itens_catalogo for select to authenticated using (true);
drop policy if exists p4_itens_write on public.p4_itens_catalogo;
create policy p4_itens_write on public.p4_itens_catalogo for all to authenticated
using (public.p4_usuario_autorizado()) with check (public.p4_usuario_autorizado());

drop policy if exists p4_mov_select on public.p4_movimentacoes;
create policy p4_mov_select on public.p4_movimentacoes for select to authenticated
using (policial_id = auth.uid() or public.p4_usuario_autorizado());
drop policy if exists p4_mov_insert on public.p4_movimentacoes;
create policy p4_mov_insert on public.p4_movimentacoes for insert to authenticated
with check (policial_id = auth.uid());
drop policy if exists p4_mov_update on public.p4_movimentacoes;
create policy p4_mov_update on public.p4_movimentacoes for update to authenticated
using (policial_id = auth.uid() or public.p4_usuario_autorizado())
with check (policial_id = auth.uid() or public.p4_usuario_autorizado());

alter table public.p4_devolucoes enable row level security;
drop policy if exists p4_devolucoes_select on public.p4_devolucoes;
create policy p4_devolucoes_select on public.p4_devolucoes for select to authenticated
using (policial_id = auth.uid() or public.p4_usuario_autorizado());
drop policy if exists p4_devolucoes_insert on public.p4_devolucoes;
create policy p4_devolucoes_insert on public.p4_devolucoes for insert to authenticated
with check (policial_id = auth.uid());

drop policy if exists p4_perdas_select on public.p4_ocorrencias_perda;
create policy p4_perdas_select on public.p4_ocorrencias_perda for select to authenticated
using (policial_id = auth.uid() or public.p4_usuario_autorizado());
drop policy if exists p4_perdas_insert on public.p4_ocorrencias_perda;
create policy p4_perdas_insert on public.p4_ocorrencias_perda for insert to authenticated
with check (policial_id = auth.uid());
drop policy if exists p4_perdas_update on public.p4_ocorrencias_perda;
create policy p4_perdas_update on public.p4_ocorrencias_perda for update to authenticated
using (public.p4_usuario_autorizado())
with check (public.p4_usuario_autorizado());

grant select, insert, update, delete on public.p4_viaturas to authenticated;
grant select, insert, update, delete on public.p4_viaturas_limites to authenticated;
grant select, insert on public.p4_viaturas_historico to authenticated;
grant select, insert, update, delete on public.p4_itens_catalogo to authenticated;
grant select, insert, update on public.p4_movimentacoes to authenticated;
grant select, insert, update on public.p4_ocorrencias_perda to authenticated;
grant select, insert on public.p4_devolucoes to authenticated;
grant execute on function public.p4_usuario_autorizado() to authenticated;
