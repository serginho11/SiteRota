-- ROTA | Modelo definitivo de permissões cumulativas
-- Efetivo Geral é automático para toda conta autenticada.
-- Funções adicionais são acumulativas e derivadas das funções ativas no Registro de Efetivo.
-- Esta migração substitui a lógica antiga de autorização por sala sem remover dados do portal.

create table if not exists public.usuario_conjuntos_acesso (
  user_id uuid not null references auth.users(id) on delete cascade,
  conjunto text not null,
  origem text not null default 'sistema',
  created_at timestamptz not null default now(),
  primary key (user_id, conjunto),
  constraint usuario_conjuntos_acesso_nome_chk check (
    conjunto in ('Efetivo Geral','P1','P2','P3','P4','P5','Chefe de Seções','Comandante','Subcomandante')
  )
);
alter table public.usuario_conjuntos_acesso enable row level security;
drop policy if exists usuario_conjuntos_acesso_proprio on public.usuario_conjuntos_acesso;
create policy usuario_conjuntos_acesso_proprio on public.usuario_conjuntos_acesso
for select to authenticated using (user_id = auth.uid() or coalesce(public.usuario_admin(),false));
grant select on public.usuario_conjuntos_acesso to authenticated;

-- Todo cadastro novo recebe Efetivo Geral automaticamente.
create or replace function public.rota_atribuir_efetivo_geral()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  insert into public.usuario_conjuntos_acesso(user_id,conjunto,origem)
  values (new.id,'Efetivo Geral','cadastro')
  on conflict (user_id,conjunto) do nothing;
  return new;
end;
$$;
drop trigger if exists rota_efetivo_geral_auth_user on auth.users;
create trigger rota_efetivo_geral_auth_user
after insert on auth.users
for each row execute function public.rota_atribuir_efetivo_geral();

-- Concede o conjunto base aos usuários já existentes.
insert into public.usuario_conjuntos_acesso(user_id,conjunto,origem)
select id,'Efetivo Geral','migração'
from auth.users
on conflict (user_id,conjunto) do nothing;

-- Sincroniza os conjuntos adicionais a partir das funções efetivamente selecionadas.
create or replace function public.rota_sincronizar_conjuntos_usuario(p_user_id uuid)
returns void language plpgsql security definer set search_path = public
as $$
declare v_discord text; v_funcoes text;
begin
  if p_user_id is null then return; end if;
  select discord_user_id into v_discord from public.profiles where id=p_user_id;
  select lower(coalesce(string_agg(funcao,' '),'')) into v_funcoes
  from public.registro_efetivo
  where coalesce(status,'Ativo') in ('Ativo','ativo','ACTIVE','Active')
    and (profile_id=p_user_id or (v_discord is not null and discord_id=v_discord));

  insert into public.usuario_conjuntos_acesso(user_id,conjunto,origem)
  values (p_user_id,'Efetivo Geral','sistema')
  on conflict (user_id,conjunto) do nothing;

  delete from public.usuario_conjuntos_acesso
  where user_id=p_user_id and conjunto <> 'Efetivo Geral' and origem='registro_efetivo';

  if v_funcoes ~ '(^|[^a-z0-9])p1([^a-z0-9]|$)' then
    insert into public.usuario_conjuntos_acesso values (p_user_id,'P1','registro_efetivo',now()) on conflict do nothing;
  end if;
  if v_funcoes ~ '(^|[^a-z0-9])p2([^a-z0-9]|$)' then
    insert into public.usuario_conjuntos_acesso values (p_user_id,'P2','registro_efetivo',now()) on conflict do nothing;
  end if;
  if v_funcoes ~ '(^|[^a-z0-9])p3([^a-z0-9]|$)' then
    insert into public.usuario_conjuntos_acesso values (p_user_id,'P3','registro_efetivo',now()) on conflict do nothing;
  end if;
  if v_funcoes ~ '(^|[^a-z0-9])p4([^a-z0-9]|$)' then
    insert into public.usuario_conjuntos_acesso values (p_user_id,'P4','registro_efetivo',now()) on conflict do nothing;
  end if;
  if v_funcoes ~ '(^|[^a-z0-9])p5([^a-z0-9]|$)|ccomsoc|cco|msoc' then
    insert into public.usuario_conjuntos_acesso values (p_user_id,'P5','registro_efetivo',now()) on conflict do nothing;
  end if;
  if v_funcoes like '%chefe de secao%' or v_funcoes like '%chefe de seção%' then
    insert into public.usuario_conjuntos_acesso values (p_user_id,'Chefe de Seções','registro_efetivo',now()) on conflict do nothing;
  end if;
  if v_funcoes like '%comando aguiar%' or (v_funcoes like '%comandante%' and v_funcoes not like '%subcomandante%') then
    insert into public.usuario_conjuntos_acesso values (p_user_id,'Comandante','registro_efetivo',now()) on conflict do nothing;
  end if;
  if v_funcoes like '%subcomando aguiar%' or v_funcoes like '%subcomandante%' then
    insert into public.usuario_conjuntos_acesso values (p_user_id,'Subcomandante','registro_efetivo',now()) on conflict do nothing;
  end if;
end;
$$;

create or replace function public.rota_sync_registro_efetivo_conjuntos()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  if tg_op='DELETE' then
    if old.profile_id is not null then perform public.rota_sincronizar_conjuntos_usuario(old.profile_id); elsif old.discord_id is not null then perform public.rota_sincronizar_conjuntos_usuario((select id from public.profiles where discord_user_id=old.discord_id limit 1)); end if;
    return old;
  end if;
  if new.profile_id is not null then perform public.rota_sincronizar_conjuntos_usuario(new.profile_id); elsif new.discord_id is not null then perform public.rota_sincronizar_conjuntos_usuario((select id from public.profiles where discord_user_id=new.discord_id limit 1)); end if;
  return new;
end;
$$;
drop trigger if exists rota_sync_conjuntos_registro_efetivo on public.registro_efetivo;
create trigger rota_sync_conjuntos_registro_efetivo
after insert or update of funcao,status,profile_id,discord_id or delete
on public.registro_efetivo
for each row execute function public.rota_sync_registro_efetivo_conjuntos();

-- Reprocessa o efetivo já cadastrado e vinculado.
do $$
declare r record;
begin
  for r in select id from public.profiles loop
    perform public.rota_sincronizar_conjuntos_usuario(r.id);
  end loop;
end $$;

create or replace function public.usuario_tem_conjunto(p_conjunto text)
returns boolean language sql stable security definer set search_path = public
as $$
  select auth.uid() is not null and (
    coalesce(public.usuario_admin(),false)
    or exists (
      select 1 from public.usuario_conjuntos_acesso a
      where a.user_id=auth.uid() and a.conjunto=p_conjunto
    )
    or exists (
      select 1
      from public.registro_efetivo re
      left join public.profiles p on p.id=auth.uid()
      where coalesce(re.status,'Ativo') in ('Ativo','ativo','ACTIVE','Active')
        and (re.profile_id=auth.uid() or (p.discord_user_id is not null and re.discord_id=p.discord_user_id))
        and case p_conjunto
          when 'P1' then lower(coalesce(re.funcao,'')) ~ '(^|[^a-z0-9])p1([^a-z0-9]|$)'
          when 'P2' then lower(coalesce(re.funcao,'')) ~ '(^|[^a-z0-9])p2([^a-z0-9]|$)'
          when 'P3' then lower(coalesce(re.funcao,'')) ~ '(^|[^a-z0-9])p3([^a-z0-9]|$)'
          when 'P4' then lower(coalesce(re.funcao,'')) ~ '(^|[^a-z0-9])p4([^a-z0-9]|$)'
          when 'P5' then lower(coalesce(re.funcao,'')) ~ '(^|[^a-z0-9])p5([^a-z0-9]|$)|ccomsoc|cco|msoc'
          when 'Chefe de Seções' then lower(coalesce(re.funcao,'')) like '%chefe de secao%' or lower(coalesce(re.funcao,'')) like '%chefe de seção%'
          when 'Comandante' then (lower(coalesce(re.funcao,'')) like '%comando aguiar%' or lower(coalesce(re.funcao,'')) like '%comandante%') and lower(coalesce(re.funcao,'')) not like '%subcomandante%'
          when 'Subcomandante' then lower(coalesce(re.funcao,'')) like '%subcomando aguiar%' or lower(coalesce(re.funcao,'')) like '%subcomandante%'
          else false
        end
    )
  );
$$;

-- Atualiza conjuntos no momento da consulta também: contempla registros legados ou perfis
-- associados ao Discord antes da instalação do gatilho.
create or replace function public.usuario_pode_acessar_sala(p_sala text)
returns boolean language plpgsql stable security definer set search_path = public
as $$
declare v_sala text := upper(regexp_replace(coalesce(p_sala,''),'[^A-Za-z0-9]','','g'));
begin
  if auth.uid() is null or v_sala not in ('P1','P2','P3','P4','P5') then return false; end if;
  if coalesce(public.usuario_admin(),false) then return true; end if;
  if public.usuario_tem_conjunto('Chefe de Seções') then return true; end if;
  if public.usuario_tem_conjunto(v_sala) then return true; end if;
  return exists (
    select 1 from public.registro_efetivo re
    left join public.profiles p on p.id=auth.uid()
    where coalesce(re.status,'Ativo') in ('Ativo','ativo','ACTIVE','Active')
      and (re.profile_id=auth.uid() or (p.discord_user_id is not null and re.discord_id=p.discord_user_id))
      and (
        lower(coalesce(re.funcao,'')) like '%chefe de seção%'
        or lower(coalesce(re.funcao,'')) like '%chefe de secao%'
        or lower(coalesce(re.funcao,'')) ~ ('(^|[^a-z0-9])'||lower(v_sala)||'([^a-z0-9]|$)')
      )
  );
end;
$$;

create or replace function public.p2_pode_acessar()
returns boolean language sql stable security definer set search_path = public
as $$ select public.usuario_pode_acessar_sala('P2'); $$;

create or replace function public.p4_usuario_autorizado()
returns boolean language sql stable security definer set search_path = public
as $$ select coalesce(public.usuario_admin(),false)
  or public.usuario_pode_acessar_sala('P4'); $$;

create or replace function public.p5_usuario_autorizado()
returns boolean language sql stable security definer set search_path = public
as $$ select coalesce(public.usuario_admin(),false)
  or public.usuario_pode_acessar_sala('P5')
  or public.usuario_tem_conjunto('Chefe de Seções'); $$;

grant execute on function public.usuario_tem_conjunto(text) to authenticated;
grant execute on function public.usuario_pode_acessar_sala(text) to authenticated;
grant execute on function public.p2_pode_acessar() to authenticated;
grant execute on function public.p4_usuario_autorizado() to authenticated;
grant execute on function public.p5_usuario_autorizado() to authenticated;

-- P2: somente P2/Chefe de Seções/Admin pode consultar ou alterar dados de inteligência.
do $$
declare t text;
begin
  foreach t in array array['p2_individuos','p2_organizacoes','p2_investigacoes','p2_relatorios_inteligencia','p2_anexos'] loop
    execute format('drop policy if exists rota_p2_acesso_definitivo on public.%I',t);
    execute format('create policy rota_p2_acesso_definitivo on public.%I as restrictive for all to authenticated using (public.p2_pode_acessar()) with check (public.p2_pode_acessar())',t);
  end loop;
end $$;

-- P3: leitura geral para autenticados; alterações operacionais apenas P3/Chefe/Admin.
drop policy if exists rota_p3_escrita_definitiva on public.p3_planejamento_registros;
drop policy if exists rota_p3_insert_definitiva on public.p3_planejamento_registros;
drop policy if exists rota_p3_update_definitiva on public.p3_planejamento_registros;
drop policy if exists rota_p3_delete_definitiva on public.p3_planejamento_registros;
create policy rota_p3_insert_definitiva on public.p3_planejamento_registros as restrictive for insert to authenticated with check (auth.uid() is not null and (coalesce(public.usuario_admin(),false) or public.usuario_pode_acessar_sala('P3')));
create policy rota_p3_update_definitiva on public.p3_planejamento_registros as restrictive for update to authenticated using (auth.uid() is not null and (coalesce(public.usuario_admin(),false) or public.usuario_pode_acessar_sala('P3'))) with check (auth.uid() is not null and (coalesce(public.usuario_admin(),false) or public.usuario_pode_acessar_sala('P3')));
create policy rota_p3_delete_definitiva on public.p3_planejamento_registros as restrictive for delete to authenticated using (auth.uid() is not null and (coalesce(public.usuario_admin(),false) or public.usuario_pode_acessar_sala('P3')));

-- P4: consulta das viaturas, limites, histórico e catálogo para todos os autenticados;
-- administração do material/viaturas somente P4/Chefe/Admin. A retirada/devolução individual
-- permanece permitida ao próprio policial pelas políticas de movimentação já existentes.
do $$
declare t text;
begin
  foreach t in array array['p4_viaturas','p4_viaturas_limites','p4_itens_catalogo'] loop
    execute format('drop policy if exists rota_p4_escrita_definitiva on public.%I',t);
    execute format('create policy rota_p4_escrita_definitiva on public.%I as restrictive for all to authenticated using (auth.uid() is not null) with check (public.p4_usuario_autorizado())',t);
  end loop;
end $$;

-- As funções auxiliares são SECURITY DEFINER para que a RLS não dependa da leitura direta
-- das fichas de efetivo por usuários comuns.
