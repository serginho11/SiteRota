-- ROTA | P3/P4 - Numeração automática de OS e campos flexíveis de viatura
-- Execute no Supabase SQL Editor depois de publicar a atualização do index.html.

-- Numeração sequencial das Ordens de Serviço: 00001, 00002, 00003...
create sequence if not exists public.p3_ordem_servico_numero_seq;

do $$
declare
  maior_numero bigint;
begin
  select coalesce(max((dados->>'numero')::bigint), 0)
    into maior_numero
  from public.p3_planejamento_registros
  where tipo = 'os'
    and coalesce(dados->>'numero', '') ~ '^[0-9]+$';

  if maior_numero > 0 then
    perform setval('public.p3_ordem_servico_numero_seq', maior_numero, true);
  else
    perform setval('public.p3_ordem_servico_numero_seq', 1, false);
  end if;
end $$;

create or replace function public.p3_gerar_numero_ordem_servico()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  proximo_numero bigint;
begin
  if new.tipo = 'os' then
    new.dados := coalesce(new.dados, '{}'::jsonb);
    if nullif(trim(new.dados->>'numero'), '') is null then
      proximo_numero := nextval('public.p3_ordem_servico_numero_seq');
      new.dados := jsonb_set(
        new.dados,
        '{numero}',
        to_jsonb(lpad(proximo_numero::text, 5, '0')),
        true
      );
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists p3_gerar_numero_os on public.p3_planejamento_registros;
create trigger p3_gerar_numero_os
before insert on public.p3_planejamento_registros
for each row execute function public.p3_gerar_numero_ordem_servico();

-- Companhia e pelotão são informações opcionais no cadastro da viatura.
alter table public.p4_viaturas
  alter column pelotao drop not null;

