-- ROTA | P3 - Folha de Ocorrência
create table if not exists public.folhas_ocorrencia (
  id uuid primary key default gen_random_uuid(),
  numero text not null unique,
  data date not null,
  equipe text not null,
  viatura text not null,
  qru_1 text not null default '',
  qtr_1 text not null default '',
  qth_1 text not null default '',
  qru_2 text not null default '',
  qtr_2 text not null default '',
  qth_2 text not null default '',
  qru_3 text not null default '',
  qtr_3 text not null default '',
  qth_3 text not null default '',
  registrado_por uuid not null references auth.users(id) on delete restrict,
  registrado_por_nome text not null default 'Policial',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.folhas_ocorrencia enable row level security;
drop policy if exists rota_folhas_ocorrencia_leitura on public.folhas_ocorrencia;
create policy rota_folhas_ocorrencia_leitura on public.folhas_ocorrencia
for select to authenticated using (public.usuario_ativo());
drop policy if exists rota_folhas_ocorrencia_insercao on public.folhas_ocorrencia;
create policy rota_folhas_ocorrencia_insercao on public.folhas_ocorrencia
for insert to authenticated with check (public.usuario_ativo() and registrado_por=auth.uid());
drop policy if exists rota_folhas_ocorrencia_edicao on public.folhas_ocorrencia;
create policy rota_folhas_ocorrencia_edicao on public.folhas_ocorrencia
for update to authenticated using (public.usuario_ativo() and registrado_por=auth.uid())
with check (public.usuario_ativo() and registrado_por=auth.uid());
grant select, insert, update on public.folhas_ocorrencia to authenticated;
