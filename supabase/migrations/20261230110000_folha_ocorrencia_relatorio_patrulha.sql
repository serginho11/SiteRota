-- ROTA | Acesso geral à Folha de Ocorrência e vínculo no Relatório de Patrulha
-- Todos os usuários autenticados e ativos podem consultar e registrar folhas.
-- A edição continua limitada ao autor do registro.

alter table public.folhas_ocorrencia enable row level security;

drop policy if exists rota_folhas_ocorrencia_leitura on public.folhas_ocorrencia;
create policy rota_folhas_ocorrencia_leitura
on public.folhas_ocorrencia
for select to authenticated
using (public.usuario_ativo());

drop policy if exists rota_folhas_ocorrencia_insercao on public.folhas_ocorrencia;
create policy rota_folhas_ocorrencia_insercao
on public.folhas_ocorrencia
for insert to authenticated
with check (public.usuario_ativo() and registrado_por = auth.uid());

drop policy if exists rota_folhas_ocorrencia_edicao on public.folhas_ocorrencia;
create policy rota_folhas_ocorrencia_edicao
on public.folhas_ocorrencia
for update to authenticated
using (public.usuario_ativo() and registrado_por = auth.uid())
with check (public.usuario_ativo() and registrado_por = auth.uid());

grant select, insert, update on public.folhas_ocorrencia to authenticated;

-- Guarda a referência da Folha de Ocorrência no Relatório de Patrulha.
alter table public.relatorios_patrulha
  add column if not exists folha_ocorrencia_id uuid;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'relatorios_patrulha_folha_ocorrencia_id_fkey'
      and conrelid = 'public.relatorios_patrulha'::regclass
  ) then
    alter table public.relatorios_patrulha
      add constraint relatorios_patrulha_folha_ocorrencia_id_fkey
      foreign key (folha_ocorrencia_id)
      references public.folhas_ocorrencia(id)
      on delete set null;
  end if;
end $$;

create index if not exists relatorios_patrulha_folha_ocorrencia_idx
  on public.relatorios_patrulha(folha_ocorrencia_id);

grant select, insert, update on public.relatorios_patrulha to authenticated;
