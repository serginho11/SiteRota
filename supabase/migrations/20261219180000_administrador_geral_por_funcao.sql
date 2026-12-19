-- Reconhece a função Administrador Geral como acesso às cinco salas.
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
    where re.profile_id = auth.uid()
      and coalesce(re.status, 'Ativo') = 'Ativo'
      and (
        upper(coalesce(re.funcao, '')) like '%ADMINISTRADOR GERAL%'
        or upper(coalesce(re.funcao, '')) ~ ('(^|[^A-Z0-9])' || v_sala || '([^A-Z0-9]|$)')
      )
  );
end;
$$;

grant execute on function public.usuario_pode_acessar_sala(text) to authenticated;
