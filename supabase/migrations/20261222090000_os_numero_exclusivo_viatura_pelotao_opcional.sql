-- ROTA | Ajustes finais da Ordem de Serviço e cadastro de viaturas
-- Execute no Supabase SQL Editor após publicar o index.html atualizado.

-- Numeração exclusiva e sequencial das Ordens de Serviço: 00001, 00002...
create sequence if not exists public.p3_ordem_servico_numero_seq start 1;

-- Continua a sequência a partir do maior número de OS já existente.
select setval(
  'public.p3_ordem_servico_numero_seq',
  coalesce((select max(numero) from public.p3_planejamento_registros where tipo = 'os' and numero is not null), 0) + 1,
  false
);

create or replace function public.p3_atualizar_registro()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.numero is null then
    if new.tipo = 'os' then
      new.numero := nextval('public.p3_ordem_servico_numero_seq');
    else
      new.numero := nextval('public.p3_planejamento_numero_seq');
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists p3_registro_numero_trg on public.p3_planejamento_registros;
create trigger p3_registro_numero_trg
before insert or update on public.p3_planejamento_registros
for each row execute function public.p3_atualizar_registro();

grant usage, select on sequence public.p3_ordem_servico_numero_seq to authenticated;

-- Pelotão e companhia são classificações opcionais da viatura.
alter table public.p4_viaturas
  alter column pelotao drop not null;

