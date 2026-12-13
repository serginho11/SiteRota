alter table public.rsos
  add column if not exists enc_nome text,
  add column if not exists mot_nome text,
  add column if not exists primeiro_aux_nome text,
  add column if not exists segundo_aux_nome text,
  add column if not exists apreensoes_texto text,
  add column if not exists veiculos_texto text,
  add column if not exists bopms_texto text,
  add column if not exists registrado_por_nome text;

drop policy if exists rsos_criar_ativo on public.rsos;
create policy rsos_criar_ativo
on public.rsos
for insert
to authenticated
with check (public.usuario_ativo());
