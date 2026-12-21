-- ROTA | P3 - colunas de vínculo e resultado usadas pelo portal
-- Executar após 20261221120000_p3_integracao_operacional.sql.

alter table public.p3_planejamento_registros
  add column if not exists resultado text,
  add column if not exists resultado_em timestamptz,
  add column if not exists resultado_por uuid references auth.users(id) on delete set null,
  add column if not exists mapa_forca_id uuid,
  add column if not exists operacao_id uuid;

-- Cria vínculos referenciais somente quando as tabelas/colunas esperadas existem.
do $$
begin
  if to_regclass('public.mapas_forca') is not null
     and not exists (
       select 1 from pg_constraint
       where conname='p3_planejamento_mapa_forca_fk'
         and conrelid='public.p3_planejamento_registros'::regclass
     ) then
    alter table public.p3_planejamento_registros
      add constraint p3_planejamento_mapa_forca_fk
      foreign key (mapa_forca_id) references public.mapas_forca(id)
      on delete set null;
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname='p3_planejamento_operacao_fk'
      and conrelid='public.p3_planejamento_registros'::regclass
  ) then
    alter table public.p3_planejamento_registros
      add constraint p3_planejamento_operacao_fk
      foreign key (operacao_id) references public.p3_planejamento_registros(id)
      on delete set null;
  end if;
end $$;

create index if not exists p3_planejamento_mapa_forca_idx
  on public.p3_planejamento_registros(mapa_forca_id)
  where mapa_forca_id is not null;
create index if not exists p3_planejamento_operacao_idx
  on public.p3_planejamento_registros(operacao_id)
  where operacao_id is not null;
create index if not exists p3_planejamento_resultado_data_idx
  on public.p3_planejamento_registros(resultado_em desc)
  where resultado_em is not null;
