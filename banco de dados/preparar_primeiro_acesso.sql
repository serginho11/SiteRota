-- Preparação da patente para o primeiro administrador do Portal ROTA.
-- Execute no Supabase > SQL Editor antes de publicar a função.

update public.patentes
set nome = '1º Tenente'
where nome = 'Tenente';

insert into public.patentes (nome, ordem, ativo)
select '1º Tenente', coalesce((select max(ordem) + 1 from public.patentes), 5), true
where not exists (select 1 from public.patentes where nome = '1º Tenente');
