-- ROTA | Central de Comando, Notificações e Auditoria Geral
create extension if not exists pgcrypto;

create table if not exists public.auditoria_geral (
  id uuid primary key default gen_random_uuid(),
  acao text not null,
  tabela text not null,
  registro_id text,
  ator_id uuid,
  ator_nome text,
  ator_email text,
  resumo text,
  dados_anteriores jsonb,
  dados_novos jsonb,
  created_at timestamptz not null default now()
);
create index if not exists auditoria_geral_data_idx on public.auditoria_geral(created_at desc);
create index if not exists auditoria_geral_tabela_idx on public.auditoria_geral(tabela,created_at desc);
alter table public.auditoria_geral enable row level security;
drop policy if exists auditoria_geral_admin_select on public.auditoria_geral;
create policy auditoria_geral_admin_select on public.auditoria_geral
 for select to authenticated using (coalesce(public.usuario_admin(),false));
revoke all on public.auditoria_geral from anon,authenticated;
grant select on public.auditoria_geral to authenticated;

create table if not exists public.notificacoes_portal (
  id uuid primary key default gen_random_uuid(),
  titulo text not null,
  descricao text not null default '',
  modulo text not null,
  destino text not null default 'painelInicio',
  registro_id text,
  ator_id uuid,
  ator_nome text,
  created_at timestamptz not null default now()
);
create index if not exists notificacoes_portal_data_idx on public.notificacoes_portal(created_at desc);
alter table public.notificacoes_portal enable row level security;
drop policy if exists notificacoes_portal_select_auth on public.notificacoes_portal;
create policy notificacoes_portal_select_auth on public.notificacoes_portal
 for select to authenticated using (auth.uid() is not null);
revoke all on public.notificacoes_portal from anon,authenticated;
grant select on public.notificacoes_portal to authenticated;

create or replace function public.rota_registrar_auditoria_notificacao()
returns trigger
language plpgsql
security definer
set search_path=public,auth
as $$
declare
  v_old jsonb;
  v_new jsonb;
  v_row jsonb;
  v_id text;
  v_email text;
  v_nome text;
  v_titulo text;
  v_desc text;
  v_modulo text;
  v_destino text;
  v_acao text;
begin
  if tg_op in ('UPDATE','DELETE') then v_old:=to_jsonb(old); end if;
  if tg_op in ('INSERT','UPDATE') then v_new:=to_jsonb(new); end if;
  v_row:=coalesce(v_new,v_old);
  v_id:=coalesce(v_row->>'id',v_row->>'numero','');
  v_email:=coalesce(auth.jwt()->>'email','');
  v_nome:=coalesce(auth.jwt()->'user_metadata'->>'nome_completo',auth.jwt()->'user_metadata'->>'nome',v_email,'Usuário autenticado');
  v_acao:=lower(tg_op);

  insert into public.auditoria_geral(acao,tabela,registro_id,ator_id,ator_nome,ator_email,resumo,dados_anteriores,dados_novos)
  values(v_acao,tg_table_name,v_id,auth.uid(),v_nome,v_email,
    coalesce(v_row->>'titulo',v_row->>'nome',v_row->>'numero',v_row->>'prefixo',v_row->>'descricao','Registro alterado'),
    v_old,v_new);

  if tg_op='INSERT' and (
    (tg_table_name='p3_planejamento_registros' and v_row->>'tipo' in ('os','operacao')) or
    tg_table_name in ('rsos','comunicados','mural_avisos','gi_cursos','cursos','boletins_internos','oficios','bopms')
  ) then
    if v_row->>'publicado'='false' then return new; end if;
    v_modulo:=case
      when tg_table_name in ('p3_planejamento_registros') then 'P3 · Planejamento'
      when tg_table_name='rsos' then 'P3 · RSO'
      when tg_table_name in ('comunicados','mural_avisos') then 'Comunicados do Comando'
      when tg_table_name in ('gi_cursos','cursos') then 'Gabinete de Instrução'
      when tg_table_name='boletins_internos' then 'Boletim Interno'
      when tg_table_name='oficios' then 'Ofícios'
      when tg_table_name='bopms' then 'BOPM'
      else 'Portal ROTA' end;
    v_destino:=case
      when tg_table_name='p3_planejamento_registros' and v_row->>'tipo'='os' then 'paginaOrdemServico'
      when tg_table_name='p3_planejamento_registros' and v_row->>'tipo'='operacao' then 'paginaOperacoes'
      when tg_table_name='rsos' then 'paginaRSO'
      when tg_table_name in ('comunicados','mural_avisos') then 'paginaComunicados'
      when tg_table_name in ('gi_cursos','cursos') then 'paginaGabineteInstrucao'
      when tg_table_name='boletins_internos' then 'paginaBoletins'
      when tg_table_name='oficios' then 'paginaOficios'
      when tg_table_name='bopms' then 'paginaBOPM'
      else 'painelInicio' end;
    v_titulo:=case
      when tg_table_name='p3_planejamento_registros' and v_row->>'tipo'='os' then 'Nova Ordem de Serviço publicada'
      when tg_table_name='p3_planejamento_registros' and v_row->>'tipo'='operacao' then 'Nova operação cadastrada'
      when tg_table_name='rsos' then 'Novo RSO registrado'
      when tg_table_name in ('comunicados','mural_avisos') then 'Novo comunicado do comando'
      when tg_table_name in ('gi_cursos','cursos') then 'Novo curso ou convocação'
      when tg_table_name='boletins_internos' then 'Novo Boletim Interno'
      when tg_table_name='oficios' then 'Novo ofício publicado'
      when tg_table_name='bopms' then 'Novo BOPM registrado'
      else 'Nova atividade registrada no portal' end;
    v_desc:=coalesce(v_row->>'titulo',v_row->>'nome',v_row->>'numero',v_row->>'prefixo',v_row->>'descricao','Um novo registro foi incluído.');
    insert into public.notificacoes_portal(titulo,descricao,modulo,destino,registro_id,ator_id,ator_nome)
    values(v_titulo,v_desc,v_modulo,v_destino,v_id,auth.uid(),v_nome);
  end if;
  if tg_op='DELETE' then return old; end if;
  return new;
end;
$$;

-- Instala auditoria nos módulos/tabelas que já existem neste projeto.
do $$
declare t text;
begin
  foreach t in array array[
    'p3_planejamento_registros','rsos','p4_viaturas','p4_movimentacoes',
    'p4_devolucoes','p4_ocorrencias_perda','comunicados','mural_avisos',
    'boletins_internos','oficios','bopms','gi_cursos','cursos',
    'registro_efetivo','ausencias','mapas_forca','fotos_batalhao',
    'p2_individuos','p2_organizacoes','p2_investigacoes','p2_relatorios_inteligencia','p2_anexos'
  ] loop
    if to_regclass('public.'||t) is not null then
      execute format('drop trigger if exists rota_auditoria_notificacao_trg on public.%I',t);
      execute format('create trigger rota_auditoria_notificacao_trg after insert or update or delete on public.%I for each row execute function public.rota_registrar_auditoria_notificacao()',t);
    end if;
  end loop;
end $$;

grant execute on function public.rota_registrar_auditoria_notificacao() to authenticated;
