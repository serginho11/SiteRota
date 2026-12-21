-- P3 · Planejamento operacional
create table if not exists public.p3_planejamento_registros (
  id uuid primary key default gen_random_uuid(),
  tipo text not null check (tipo in ('escala','operacao','os','planejamento','relatorio','historico')),
  dados jsonb not null default '{}'::jsonb,
  autor_id uuid references auth.users(id) on delete set null,
  autor_nome text,
  created_at timestamptz not null default now()
);
create index if not exists p3_planejamento_registros_tipo_data_idx
  on public.p3_planejamento_registros (tipo, created_at desc);
alter table public.p3_planejamento_registros enable row level security;
drop policy if exists "P3 registros leitura autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros insercao autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros atualizacao autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros exclusao autenticados" on public.p3_planejamento_registros;
create policy "P3 registros leitura autenticados"
  on public.p3_planejamento_registros for select to authenticated
  using (auth.uid() is not null);
create policy "P3 registros insercao autenticados"
  on public.p3_planejamento_registros for insert to authenticated
  with check (auth.uid() is not null and (autor_id is null or autor_id = auth.uid()));
create policy "P3 registros atualizacao autenticados"
  on public.p3_planejamento_registros for update to authenticated
  using (auth.uid() is not null) with check (auth.uid() is not null);
create policy "P3 registros exclusao autenticados"
  on public.p3_planejamento_registros for delete to authenticated
  using (auth.uid() is not null);
grant select, insert, update, delete on public.p3_planejamento_registros to authenticated;
