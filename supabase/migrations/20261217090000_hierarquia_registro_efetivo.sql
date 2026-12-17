-- Sincroniza automaticamente membros da Hierarquia Discord com Registro de Efetivo.
-- Executar no Supabase SQL Editor. A função é SECURITY DEFINER porque as tabelas
-- discord_members e discord_role_mappings não devem ser acessadas pelo navegador.
create or replace function public.criar_prontuario_da_hierarquia()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_patente text;
  v_nome text;
  v_profile_id uuid;
begin
  if new.is_in_guild is distinct from true then
    return new;
  end if;

  if new.discord_user_id is null or new.discord_user_id = '' then
    return new;
  end if;

  -- Serializa a criação por ID Discord para evitar fichas duplicadas em eventos simultâneos.
  perform pg_advisory_xact_lock(hashtextextended(new.discord_user_id, 0));

  -- Seleciona a patente de maior precedência entre os cargos mapeados.
  select drm.mapped_value
    into v_patente
  from public.discord_role_mappings drm
  where drm.enabled = true
    and drm.role_kind = 'patente'
    and drm.role_id = any(coalesce(new.role_ids, '{}'::text[]))
  order by case lower(drm.mapped_value)
    when 'coronel' then 130
    when 'tenente_coronel' then 120
    when 'major' then 110
    when 'capitao' then 100
    when '1_tenente' then 90
    when '2_tenente' then 80
    when 'aspirante' then 70
    when 'subtenente' then 60
    when '1_sargento' then 50
    when '2_sargento' then 40
    when '3_sargento' then 30
    when 'cabo' then 20
    when 'soldado' then 10
    else 0
  end desc
  limit 1;

  -- Sem patente mapeada, não cria ficha incompleta de membro que não seja policial.
  if v_patente is null then
    return new;
  end if;

  v_nome := coalesce(
    nullif(btrim(new.nickname), ''),
    nullif(btrim(new.global_name), ''),
    nullif(btrim(new.username), ''),
    'Policial Discord'
  );

  select p.id
    into v_profile_id
  from public.profiles p
  where p.discord_user_id = new.discord_user_id
  limit 1;

  -- Se já existe ficha vinculada ao Discord ou ao perfil, não sobrescreve nenhum dado da P1.
  if exists (
    select 1
    from public.registro_efetivo re
    where re.discord_id = new.discord_user_id
       or (v_profile_id is not null and re.profile_id = v_profile_id)
  ) then
    return new;
  end if;

  insert into public.registro_efetivo
    (profile_id, nome_completo, discord_id, patente, status)
  values
    (v_profile_id, v_nome, new.discord_user_id, v_patente, 'Ativo');

  return new;
end;
$$;

drop trigger if exists trg_criar_prontuario_hierarquia on public.discord_members;

create trigger trg_criar_prontuario_hierarquia
after insert or update of is_in_guild, role_ids, nickname, global_name, username
on public.discord_members
for each row
execute function public.criar_prontuario_da_hierarquia();

-- Processa os membros que já estavam na Hierarquia antes da instalação do gatilho.
update public.discord_members
set role_ids = coalesce(role_ids, '{}'::text[])
where is_in_guild = true;
