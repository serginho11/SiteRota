-- ROTA | Ajustes de integração P3, autorização P4 e numeração central do RSO
create extension if not exists pgcrypto;

-- P3: vínculos entre Mapa Força, Operações e Ordens de Serviço.
alter table public.p3_planejamento_registros
  add column if not exists resultado text,
  add column if not exists resultado_em timestamptz,
  add column if not exists resultado_por uuid references auth.users(id) on delete set null,
  add column if not exists operacao_id uuid references public.p3_planejamento_registros(id) on delete set null,
  add column if not exists mapa_forca_id uuid references public.mapas_forca(id) on delete set null;

create index if not exists p3_registros_operacao_idx on public.p3_planejamento_registros(operacao_id,created_at desc);
create index if not exists p3_registros_mapa_forca_idx on public.p3_planejamento_registros(mapa_forca_id);
create unique index if not exists p3_registro_relacionado_os_uidx
  on public.p3_planejamento_registros(tipo,(vinculos->>'os_id'))
  where tipo='historico' and vinculos ? 'os_id';
create unique index if not exists p3_relatorio_operacao_uidx
  on public.p3_planejamento_registros(operacao_id)
  where tipo='relatorio' and operacao_id is not null;

alter table public.p3_planejamento_registros enable row level security;
drop policy if exists "P3 registros leitura autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros insercao autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros atualizacao autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros exclusao autenticados" on public.p3_planejamento_registros;
create policy "P3 registros leitura autorizados" on public.p3_planejamento_registros
  for select to authenticated using (public.usuario_pode_acessar_sala('P3'));
create policy "P3 registros insercao autorizados" on public.p3_planejamento_registros
  for insert to authenticated with check (public.usuario_pode_acessar_sala('P3') and (autor_id is null or autor_id=auth.uid()));
create policy "P3 registros atualizacao autorizados" on public.p3_planejamento_registros
  for update to authenticated using (public.usuario_pode_acessar_sala('P3')) with check (public.usuario_pode_acessar_sala('P3'));
create policy "P3 registros exclusao autorizados" on public.p3_planejamento_registros
  for delete to authenticated using (public.usuario_pode_acessar_sala('P3'));
grant select,insert,update,delete on public.p3_planejamento_registros to authenticated;

-- P4: autorização de retirada, registro de avarias e histórico individual.
create or replace function public.p4_usuario_autorizado()
returns boolean language sql stable security definer set search_path=public as $$
  select coalesce(public.usuario_admin(),false) or coalesce(public.usuario_pode_acessar_sala('P4'),false);
$$;

alter table public.p4_movimentacoes
  add column if not exists autorizado_por uuid references auth.users(id) on delete set null,
  add column if not exists autorizado_por_nome text,
  add column if not exists autorizado_em timestamptz,
  add column if not exists quantidade_avariada integer not null default 0;

alter table public.p4_movimentacoes
  drop constraint if exists p4_movimentacao_saldo_valido,
  drop constraint if exists p4_movimentacoes_status_check;
alter table public.p4_movimentacoes
  add constraint p4_movimentacao_saldo_valido
    check (quantidade_devolvida+quantidade_perdida+quantidade_avariada<=quantidade_retirada),
  add constraint p4_movimentacoes_status_check
    check (status in ('aguardando_autorizacao','pendente','parcial','baixado','devolvido'));

alter table public.p4_ocorrencias_perda add column if not exists tipo text not null default 'perda';
do $$
begin
  if not exists(select 1 from pg_constraint where conname='p4_ocorrencias_tipo_check' and conrelid='public.p4_ocorrencias_perda'::regclass) then
    alter table public.p4_ocorrencias_perda add constraint p4_ocorrencias_tipo_check check(tipo in ('perda','avaria'));
  end if;
end $$;

create table if not exists public.p4_movimentacoes_historico(
  id uuid primary key default gen_random_uuid(),
  movimentacao_id uuid not null references public.p4_movimentacoes(id) on delete cascade,
  evento text not null,
  descricao text not null,
  autor_id uuid references auth.users(id) on delete set null,
  autor_nome text,
  created_at timestamptz not null default now()
);
create index if not exists p4_mov_hist_movimentacao_idx on public.p4_movimentacoes_historico(movimentacao_id,created_at desc);

drop policy if exists p4_mov_insert on public.p4_movimentacoes;
create policy p4_mov_insert on public.p4_movimentacoes for insert to authenticated
  with check(policial_id=auth.uid() and status='aguardando_autorizacao' and autorizado_por is null and autorizado_em is null);
drop policy if exists p4_mov_update on public.p4_movimentacoes;
create policy p4_mov_update on public.p4_movimentacoes for update to authenticated
  using(policial_id=auth.uid() or public.p4_usuario_autorizado())
  with check(policial_id=auth.uid() or public.p4_usuario_autorizado());

create or replace function public.p4_proteger_autorizacao_retirada()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if auth.uid()=old.policial_id and not public.p4_usuario_autorizado() then
    if new.autorizado_por is distinct from old.autorizado_por
      or new.autorizado_por_nome is distinct from old.autorizado_por_nome
      or new.autorizado_em is distinct from old.autorizado_em
      or new.policial_id is distinct from old.policial_id
      or new.policial_nome is distinct from old.policial_nome
      or new.item_id is distinct from old.item_id
      or new.item_nome is distinct from old.item_nome
      or new.quantidade_retirada is distinct from old.quantidade_retirada
      or new.viatura_id is distinct from old.viatura_id
      or new.equipe is distinct from old.equipe then
      raise exception 'O policial não pode alterar os dados de autorização ou identificação da retirada.';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists p4_proteger_autorizacao_retirada_trg on public.p4_movimentacoes;
create trigger p4_proteger_autorizacao_retirada_trg before update on public.p4_movimentacoes
  for each row execute function public.p4_proteger_autorizacao_retirada();

alter table public.p4_movimentacoes_historico enable row level security;
drop policy if exists p4_mov_hist_select on public.p4_movimentacoes_historico;
create policy p4_mov_hist_select on public.p4_movimentacoes_historico for select to authenticated
  using(public.p4_usuario_autorizado() or exists(select 1 from public.p4_movimentacoes m where m.id=movimentacao_id and m.policial_id=auth.uid()));
drop policy if exists p4_mov_hist_insert on public.p4_movimentacoes_historico;
create policy p4_mov_hist_insert on public.p4_movimentacoes_historico for insert to authenticated
  with check(autor_id=auth.uid() and (public.p4_usuario_autorizado() or exists(select 1 from public.p4_movimentacoes m where m.id=movimentacao_id and m.policial_id=auth.uid())));
grant select,insert on public.p4_movimentacoes_historico to authenticated;
grant execute on function public.p4_usuario_autorizado() to authenticated;

-- RSO: contador anual atômico no banco; preserva os números históricos já existentes.
create table if not exists public.rso_contadores(
  ano integer primary key,
  ultimo_numero bigint not null default 0 check(ultimo_numero>=0),
  updated_at timestamptz not null default now()
);
alter table public.rso_contadores enable row level security;
revoke all on public.rso_contadores from anon,authenticated;

insert into public.rso_contadores(ano,ultimo_numero)
select (mm.parts[2])::integer,max((mm.parts[1])::bigint)
from public.rsos r
cross join lateral (select regexp_match(coalesce(r.numero,''),'ROTA-([0-9]+)/([0-9]{4})') as parts) mm
where mm.parts is not null
group by (mm.parts[2])::integer
on conflict(ano) do update
set ultimo_numero=greatest(public.rso_contadores.ultimo_numero,excluded.ultimo_numero),updated_at=now();

create or replace function public.rso_gerar_numero()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_ano integer; v_numero bigint;
begin
  if new.numero is null or btrim(new.numero::text)='' then
    v_ano:=extract(year from coalesce(new.data_operacao,current_date))::integer;
    insert into public.rso_contadores(ano,ultimo_numero) values(v_ano,1)
    on conflict(ano) do update
      set ultimo_numero=public.rso_contadores.ultimo_numero+1,updated_at=now()
    returning ultimo_numero into v_numero;
    new.numero:=format('RSO-1BPCHQ-ROTA-%s/%s',lpad(v_numero::text,3,'0'),v_ano);
  end if;
  return new;
end $$;
drop trigger if exists rsos_numero_automatico_trg on public.rsos;
create trigger rsos_numero_automatico_trg before insert on public.rsos
  for each row execute function public.rso_gerar_numero();
