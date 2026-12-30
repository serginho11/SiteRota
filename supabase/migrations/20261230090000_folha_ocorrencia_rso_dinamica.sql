-- ROTA | Folha de Ocorrência dinâmica integrada ao RSO
-- Mantém compatibilidade com folhas antigas (qru_1/qtr_1/qth_1 etc.).

alter table public.folhas_ocorrencia
  add column if not exists rso_id uuid,
  add column if not exists ocorrencias jsonb not null default '[]'::jsonb,
  add column if not exists assinatura_nome text,
  add column if not exists assinatura_patente text;

do $$
begin
  if to_regclass('public.rsos') is not null
     and not exists (
       select 1 from pg_constraint
       where conname = 'folhas_ocorrencia_rso_id_fkey'
         and conrelid = 'public.folhas_ocorrencia'::regclass
     ) then
    alter table public.folhas_ocorrencia
      add constraint folhas_ocorrencia_rso_id_fkey
      foreign key (rso_id) references public.rsos(id) on delete set null;
  end if;
end $$;

create index if not exists folhas_ocorrencia_rso_id_idx
  on public.folhas_ocorrencia(rso_id);

create index if not exists folhas_ocorrencia_data_idx
  on public.folhas_ocorrencia(data desc);

-- Migra as três ocorrências antigas para o novo formato JSON, sem apagar os campos anteriores.
update public.folhas_ocorrencia
set ocorrencias = jsonb_build_array(
  jsonb_build_object('qru', coalesce(qru_1,''), 'qtr', coalesce(qtr_1,''), 'qth', coalesce(qth_1,'')),
  jsonb_build_object('qru', coalesce(qru_2,''), 'qtr', coalesce(qtr_2,''), 'qth', coalesce(qth_2,'')),
  jsonb_build_object('qru', coalesce(qru_3,''), 'qtr', coalesce(qtr_3,''), 'qth', coalesce(qth_3,''))
)
where ocorrencias = '[]'::jsonb;

-- Registra o nome/patente do autor nas folhas antigas quando esses dados já existem.
update public.folhas_ocorrencia
set assinatura_nome = coalesce(nullif(assinatura_nome,''), registrado_por_nome, 'Policial'),
    assinatura_patente = coalesce(nullif(assinatura_patente,''), 'Patente não informada')
where assinatura_nome is null or assinatura_patente is null;

grant select, insert, update on public.folhas_ocorrencia to authenticated;
