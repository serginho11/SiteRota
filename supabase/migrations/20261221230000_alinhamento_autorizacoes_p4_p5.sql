-- ROTA | Alinhamento das autorizações P4 e Storage P5

-- Garante que a função P5 exista mesmo se a migração de reforço P3/P5
-- ainda não tiver sido concluída no banco.
create or replace function public.p5_usuario_autorizado()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.usuario_admin(), false)
    or exists (
      select 1
      from public.registro_efetivo re
      where re.profile_id = auth.uid()
        and lower(coalesce(re.status, 'ativo')) in ('ativo','active')
        and lower(coalesce(re.funcao,'')) ~
          '(^|[^a-z0-9])(p5|ccomsoc|cco|msoc)([^a-z0-9]|$)'
    )
    or exists (
      select 1
      from public.profiles p
      where p.id = auth.uid()
        and lower(coalesce(to_jsonb(p)->>'secao','') || ' ' || coalesce(to_jsonb(p)->>'funcao','')) ~
          '(^|[^a-z0-9])(p5|ccomsoc|cco|msoc)([^a-z0-9]|$)'
    );
$$;
grant execute on function public.p5_usuario_autorizado() to authenticated;

-- O mesmo critério de acesso P4 usado pelo menu/RPC também autoriza operações no banco.
create or replace function public.p4_usuario_autorizado()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.usuario_admin(), false)
    or coalesce(public.usuario_pode_acessar_sala('P4'), false)
    or exists (
      select 1
      from public.registro_efetivo re
      where re.profile_id = auth.uid()
        and lower(coalesce(re.status,'')) in ('ativo','active')
        and lower(coalesce(re.funcao,'')) ~
          '(^|[^a-z0-9])(p4|responsavel p4|auxiliar p4|chefe de secao)([^a-z0-9]|$)'
    );
$$;
grant execute on function public.p4_usuario_autorizado() to authenticated;

-- Registra também os eventos da trilha P4 na Auditoria Geral, se a função já estiver instalada.
do $$
begin
  if to_regclass('public.p4_movimentacoes_historico') is not null
     and to_regprocedure('public.rota_registrar_auditoria_notificacao()') is not null then
    execute 'drop trigger if exists rota_auditoria_notificacao_trg on public.p4_movimentacoes_historico';
    execute 'create trigger rota_auditoria_notificacao_trg after insert or update or delete on public.p4_movimentacoes_historico for each row execute function public.rota_registrar_auditoria_notificacao()';
  end if;
end $$;

-- Permite excluir arquivos ao pessoal P5 e aplica uma restrição adicional
-- para impedir que políticas permissivas antigas liberem exclusão a outros usuários.
drop policy if exists fotos_batalhao_storage_delete_p5_grant on storage.objects;
create policy fotos_batalhao_storage_delete_p5_grant
on storage.objects for delete to authenticated
using (bucket_id = 'fotos-batalhao' and public.p5_usuario_autorizado());
drop policy if exists fotos_batalhao_storage_delete_p5 on storage.objects;
create policy fotos_batalhao_storage_delete_p5
on storage.objects as restrictive for delete to authenticated
using (
  bucket_id = 'fotos-batalhao'
  and public.p5_usuario_autorizado()
);
