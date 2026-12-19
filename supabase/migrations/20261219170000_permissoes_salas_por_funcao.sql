-- Acesso automático às salas P1-P5 conforme a função no Registro de Efetivo.
-- Administradores do portal (usuario_admin()) têm acesso irrestrito a todas as salas.
-- A função é consultada no banco para não depender apenas da interface do navegador.

create or replace function public.usuario_pode_acessar_sala(p_sala text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_sala text := upper(regexp_replace(coalesce(p_sala, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if auth.uid() is null or v_sala not in ('P1','P2','P3','P4','P5') then
    return false;
  end if;

  if coalesce(public.usuario_admin(), false) then
    return true;
  end if;

  return exists (
    select 1
    from public.registro_efetivo re
    left join public.profiles p on p.id = auth.uid()
    where (re.profile_id = auth.uid()
       or (p.discord_user_id is not null and re.discord_id = p.discord_user_id))
      and coalesce(re.status, 'Ativo') = 'Ativo'
      and (
        (upper(coalesce(re.funcao, '')) like '%ADMINISTRADOR GERAL%' or upper(coalesce(re.funcao, '')) like '%CHEFE DE SEÇÃO%' or upper(coalesce(re.funcao, '')) like '%CHEFE DE SECAO%')
        or upper(coalesce(re.funcao, '')) ~ ('(^|[^A-Z0-9])' || v_sala || '([^A-Z0-9]|$)')
      )
  );
end;
$$;

grant execute on function public.usuario_pode_acessar_sala(text) to authenticated;

-- A P2 passa a reconhecer automaticamente o Responsável P2 no Registro de Efetivo.
-- Mantém a tabela antiga como autorização adicional temporária, sem exigir cadastro manual.
create or replace function public.p2_pode_acessar()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.usuario_pode_acessar_sala('P2')
      or exists (
        select 1 from public.p2_usuarios u
        where u.user_id = auth.uid() and u.ativo = true
      );
$$;

grant execute on function public.p2_pode_acessar() to authenticated;

-- Corrige a permissão de leitura usada pelo painel para consultar a autorização antiga.
grant select on public.p2_usuarios to authenticated;
