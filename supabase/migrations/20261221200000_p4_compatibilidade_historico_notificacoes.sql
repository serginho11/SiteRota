-- ROTA | P4 - compatibilidade do fluxo de retiradas, histórico e notificações
-- Executar depois de 20261221140000_p4_viaturas_armamento_equipamentos.sql
-- e 20261221190000_central_comando_notificacoes_auditoria.sql.

-- Campos já utilizados pelo formulário e pelo fluxo de autorização/devolução.
alter table public.p4_movimentacoes
  add column if not exists quantidade_avariada integer not null default 0,
  add column if not exists autorizado_por uuid references auth.users(id) on delete set null,
  add column if not exists autorizado_por_nome text,
  add column if not exists autorizado_em timestamptz;

-- Compatibilidade com os estados efetivamente usados pelo módulo P4.
alter table public.p4_movimentacoes
  drop constraint if exists p4_movimentacoes_status_check;
alter table public.p4_movimentacoes
  add constraint p4_movimentacoes_status_check
  check (status in ('aguardando_autorizacao','pendente','parcial','devolvido','baixado'));

alter table public.p4_movimentacoes
  drop constraint if exists p4_movimentacao_saldo_valido;
alter table public.p4_movimentacoes
  add constraint p4_movimentacao_saldo_valido
  check (
    quantidade_devolvida + quantidade_perdida + quantidade_avariada
    <= quantidade_retirada
  );

-- Diferencia perda e avaria, campos que a tela já registra.
alter table public.p4_ocorrencias_perda
  add column if not exists tipo text not null default 'perda';
alter table public.p4_ocorrencias_perda
  drop constraint if exists p4_ocorrencias_perda_tipo_check;
alter table public.p4_ocorrencias_perda
  add constraint p4_ocorrencias_perda_tipo_check
  check (tipo in ('perda','avaria'));

-- Trilha imutável de eventos das movimentações.
create table if not exists public.p4_movimentacoes_historico (
  id uuid primary key default gen_random_uuid(),
  movimentacao_id uuid not null references public.p4_movimentacoes(id) on delete restrict,
  evento text not null,
  descricao text not null,
  autor_id uuid references auth.users(id) on delete set null,
  autor_nome text,
  created_at timestamptz not null default now()
);
create index if not exists p4_mov_hist_mov_data_idx
  on public.p4_movimentacoes_historico(movimentacao_id, created_at desc);
alter table public.p4_movimentacoes_historico enable row level security;
drop policy if exists p4_mov_hist_select on public.p4_movimentacoes_historico;
create policy p4_mov_hist_select on public.p4_movimentacoes_historico
  for select to authenticated
  using (
    exists (
      select 1 from public.p4_movimentacoes m
      where m.id = movimentacao_id
        and (m.policial_id = auth.uid() or public.p4_usuario_autorizado())
    )
  );
drop policy if exists p4_mov_hist_insert on public.p4_movimentacoes_historico;
create policy p4_mov_hist_insert on public.p4_movimentacoes_historico
  for insert to authenticated
  with check (
    autor_id = auth.uid()
    and exists (
      select 1 from public.p4_movimentacoes m
      where m.id = movimentacao_id
        and (m.policial_id = auth.uid() or public.p4_usuario_autorizado())
    )
  );
grant select, insert on public.p4_movimentacoes_historico to authenticated;

create index if not exists p4_movimentacoes_autorizacao_idx
  on public.p4_movimentacoes(status, created_at desc);

-- Gera notificações globais quando uma solicitação é criada, autorizada ou encerrada.
create or replace function public.p4_notificar_movimentacao()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_titulo text;
  v_descricao text;
begin
  if tg_op = 'INSERT' then
    if new.status <> 'aguardando_autorizacao' then return new; end if;
    v_titulo := 'Nova retirada aguardando autorização';
    v_descricao := coalesce(new.policial_nome,'Policial') || ' solicitou ' ||
      new.quantidade_retirada::text || ' unidade(s) de ' || new.item_nome || '.';
  elsif tg_op = 'UPDATE' and old.status is distinct from new.status then
    if new.status = 'pendente' and old.status = 'aguardando_autorizacao' then
      v_titulo := 'Retirada autorizada pela P4';
      v_descricao := coalesce(new.item_nome,'Material') || ' · ' ||
        coalesce(new.policial_nome,'Policial') || '.';
    elsif new.status in ('parcial','devolvido','baixado') then
      v_titulo := case when new.status = 'devolvido'
        then 'Material devolvido' when new.status = 'baixado' then 'Material baixado por perda/avaria' else 'Devolução parcial registrada' end;
      v_descricao := coalesce(new.item_nome,'Material') || ' · ' ||
        coalesce(new.policial_nome,'Policial') || '.';
    else
      return new;
    end if;
  else
    return new;
  end if;

  insert into public.notificacoes_portal
    (titulo, descricao, modulo, destino, registro_id, ator_id, ator_nome)
  values
    (v_titulo, v_descricao, 'P4 · Patrimônio',
     'paginaControleEquipamentos', new.id::text, auth.uid(),
     coalesce(auth.jwt()->'user_metadata'->>'nome',
              auth.jwt()->>'email', 'Sistema'));
  return new;
end;
$$;

drop trigger if exists p4_notificar_movimentacao_trg on public.p4_movimentacoes;
create trigger p4_notificar_movimentacao_trg
after insert or update of status on public.p4_movimentacoes
for each row execute function public.p4_notificar_movimentacao();

grant execute on function public.p4_notificar_movimentacao() to authenticated;
