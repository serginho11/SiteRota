-- Mural interno de avisos do Painel PMSP.
-- Separado de "comunicados" para que os avisos internos nunca sejam publicados na página pública.
create table if not exists public.mural_avisos (
  id uuid primary key default gen_random_uuid(),
  titulo text not null check (char_length(trim(titulo)) between 1 and 140),
  texto text not null check (char_length(trim(texto)) between 1 and 10000),
  criado_por uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists mural_avisos_created_at_idx
  on public.mural_avisos (created_at desc);

alter table public.mural_avisos enable row level security;

drop policy if exists mural_avisos_visualizar_ativos on public.mural_avisos;
create policy mural_avisos_visualizar_ativos
  on public.mural_avisos for select
  to authenticated
  using (public.usuario_ativo());

drop policy if exists mural_avisos_publicar_ativos on public.mural_avisos;
create policy mural_avisos_publicar_ativos
  on public.mural_avisos for insert
  to authenticated
  with check (public.usuario_ativo() and (criado_por is null or criado_por = auth.uid()));

drop policy if exists mural_avisos_excluir_admin on public.mural_avisos;
create policy mural_avisos_excluir_admin
  on public.mural_avisos for delete
  to authenticated
  using (public.usuario_admin());

grant select, insert, delete on public.mural_avisos to authenticated;
