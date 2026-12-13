-- Provisionamento automático de perfis autenticados pelo Discord.
-- Execute no Supabase SQL Editor antes de publicar a Edge Function.
alter table public.profiles
  add column if not exists secao text;

create unique index if not exists profiles_discord_user_id_uidx
  on public.profiles (discord_user_id)
  where discord_user_id is not null;

-- Só cria unicidade de matrícula se os dados existentes não tiverem duplicatas.
do $$
begin
  if not exists (
    select 1 from public.profiles
    group by matricula
    having count(*) > 1
  ) then
    execute 'create unique index if not exists profiles_matricula_uidx on public.profiles (matricula)';
  else
    raise notice 'Existem matrículas duplicadas; índice único não foi criado. Corrija-as antes de liberar novos cadastros.';
  end if;
end $$;

comment on column public.profiles.secao is
  'Seção P1-P5 derivada dos cargos autorizados do servidor Discord.';
