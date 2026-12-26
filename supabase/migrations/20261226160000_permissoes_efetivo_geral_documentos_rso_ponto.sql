-- ROTA | Complemento das permissões definitivas: documentos, RSO, hierarquia e autosserviço
-- Complementa 20261226150000_permissoes_definitivas_efetivo_geral.sql.

-- A hierarquia do Discord é somente consulta e deve estar visível a todo o efetivo.
alter table public.discord_members enable row level security;
alter table public.discord_role_mappings enable row level security;
drop policy if exists rota_hierarquia_discord_leitura on public.discord_members;
create policy rota_hierarquia_discord_leitura on public.discord_members
for select to authenticated using (auth.uid() is not null);
drop policy if exists rota_hierarquia_cargos_leitura on public.discord_role_mappings;
create policy rota_hierarquia_cargos_leitura on public.discord_role_mappings
for select to authenticated using (auth.uid() is not null);
grant select on public.discord_members, public.discord_role_mappings to authenticated;

-- Consulta geral de ausências para todos; cada policial continua podendo registrar
-- somente a própria ausência, e a análise/decisão permanece administrativa.
drop policy if exists ausencias_proprias_ou_admin on public.ausencias;
drop policy if exists rota_ausencias_consulta_geral on public.ausencias;
create policy rota_ausencias_consulta_geral on public.ausencias
for select to authenticated using (public.usuario_ativo());
grant select, insert on public.ausencias to authenticated;

-- RSO: Efetivo Geral pode consultar, registrar e editar os RSOs.
-- Mantém o controle de autoria do próprio usuário nos novos registros.
drop policy if exists rota_rso_acesso_efetivo_geral on public.rsos;
create policy rota_rso_acesso_efetivo_geral on public.rsos
for all to authenticated using (public.usuario_ativo())
with check (public.usuario_ativo());
drop policy if exists rota_rso_guarnicao_efetivo_geral on public.rso_guarnicoes;
create policy rota_rso_guarnicao_efetivo_geral on public.rso_guarnicoes
for all to authenticated using (public.usuario_ativo())
with check (public.usuario_ativo());
grant select, insert, update, delete on public.rsos, public.rso_guarnicoes to authenticated;

-- P3: leitura dos registros de planejamento liberada ao Efetivo Geral.
-- Cadastro/edição/exclusão seguem restritos ao conjunto P3 e aos administradores.
drop policy if exists "P3 registros leitura autorizados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros leitura autenticados" on public.p3_planejamento_registros;
create policy rota_p3_leitura_efetivo_geral on public.p3_planejamento_registros
for select to authenticated using (public.usuario_ativo());
grant select on public.p3_planejamento_registros to authenticated;

-- Mapa Força: todos consultam e podem registrar; gestão posterior fica com P3/Admin.
do $$
begin
  if to_regclass('public.mapas_forca') is not null then
    execute 'alter table public.mapas_forca enable row level security';
    execute 'drop policy if exists rota_mapa_forca_leitura_geral on public.mapas_forca';
    execute 'create policy rota_mapa_forca_leitura_geral on public.mapas_forca for select to authenticated using (public.usuario_ativo())';
    execute 'drop policy if exists rota_mapa_forca_insercao_geral on public.mapas_forca';
    execute 'create policy rota_mapa_forca_insercao_geral on public.mapas_forca for insert to authenticated with check (public.usuario_ativo())';
    execute 'drop policy if exists rota_mapa_forca_alteracao_p3 on public.mapas_forca';
    execute 'create policy rota_mapa_forca_alteracao_p3 on public.mapas_forca as restrictive for update to authenticated using (public.usuario_pode_acessar_sala(''P3'')) with check (public.usuario_pode_acessar_sala(''P3''))';
    execute 'drop policy if exists rota_mapa_forca_exclusao_p3 on public.mapas_forca';
    execute 'create policy rota_mapa_forca_exclusao_p3 on public.mapas_forca as restrictive for delete to authenticated using (public.usuario_pode_acessar_sala(''P3''))';
    execute 'grant select, insert, update, delete on public.mapas_forca to authenticated';
  end if;
end $$;

-- Documentação institucional: Efetivo Geral pode consultar e produzir documentos.
-- As tabelas são verificadas individualmente para compatibilidade com instalações existentes.
do $$
declare t text;
begin
  foreach t in array array['boletins_internos','bopms','oficios'] loop
    if to_regclass('public.'||t) is not null then
      execute format('alter table public.%I enable row level security',t);
      execute format('drop policy if exists rota_documentos_efetivo_geral on public.%I',t);
      execute format('create policy rota_documentos_efetivo_geral on public.%I for all to authenticated using (public.usuario_ativo()) with check (public.usuario_ativo())',t);
      execute format('grant select, insert, update, delete on public.%I to authenticated',t);
    end if;
  end loop;
end $$;


-- Relatório de Patrulha: qualquer usuário pode registrar e consultar;
-- somente o autor ou Administrador Geral pode editar/excluir o próprio registro.
do $$
begin
  if to_regclass('public.relatorios_patrulha') is not null then
    execute 'alter table public.relatorios_patrulha enable row level security';
    execute 'drop policy if exists rota_relatorio_patrulha_leitura on public.relatorios_patrulha';
    execute 'create policy rota_relatorio_patrulha_leitura on public.relatorios_patrulha for select to authenticated using (public.usuario_ativo())';
    execute 'drop policy if exists rota_relatorio_patrulha_insercao on public.relatorios_patrulha';
    execute 'create policy rota_relatorio_patrulha_insercao on public.relatorios_patrulha for insert to authenticated with check (public.usuario_ativo() and (registrado_por is null or registrado_por=auth.uid()))';
    execute 'drop policy if exists rota_relatorio_patrulha_edicao on public.relatorios_patrulha';
    execute 'create policy rota_relatorio_patrulha_edicao on public.relatorios_patrulha for update to authenticated using (registrado_por=auth.uid() or public.usuario_admin()) with check (registrado_por=auth.uid() or public.usuario_admin())';
    execute 'drop policy if exists rota_relatorio_patrulha_exclusao on public.relatorios_patrulha';
    execute 'create policy rota_relatorio_patrulha_exclusao on public.relatorios_patrulha for delete to authenticated using (registrado_por=auth.uid() or public.usuario_admin())';
    execute 'grant select, insert, update, delete on public.relatorios_patrulha to authenticated';
  end if;
end $$;

-- Ponto: cada policial gerencia somente os próprios registros e pausas.
do $$
begin
  if to_regclass('public.registro_ponto') is not null then
    execute 'alter table public.registro_ponto enable row level security';
    execute 'drop policy if exists rota_ponto_proprio on public.registro_ponto';
    execute 'create policy rota_ponto_proprio on public.registro_ponto for all to authenticated using (profile_id=auth.uid()) with check (profile_id=auth.uid())';
    execute 'grant select, insert, update, delete on public.registro_ponto to authenticated';
  end if;
  if to_regclass('public.registro_ponto_pausas') is not null then
    execute 'alter table public.registro_ponto_pausas enable row level security';
    execute 'drop policy if exists rota_ponto_pausas_proprias on public.registro_ponto_pausas';
    execute 'create policy rota_ponto_pausas_proprias on public.registro_ponto_pausas for all to authenticated using (exists (select 1 from public.registro_ponto p where p.id=ponto_id and p.profile_id=auth.uid())) with check (exists (select 1 from public.registro_ponto p where p.id=ponto_id and p.profile_id=auth.uid()))';
    execute 'grant select, insert, update, delete on public.registro_ponto_pausas to authenticated';
  end if;
end $$;
