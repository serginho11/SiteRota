-- ROTA | Reforço de permissões no P3 e P5
-- Executar após as migrações de P3 e P5 já existentes.

-- P3: leitura permanece disponível a todos os usuários autenticados;
-- gravação e exclusão ficam restritas a administradores e integrantes autorizados da P3.
drop policy if exists "P3 registros insercao autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros atualizacao autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros exclusao autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros insercao autorizados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros atualizacao autorizados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros exclusao autorizados" on public.p3_planejamento_registros;

create policy "P3 registros insercao autorizados"
on public.p3_planejamento_registros for insert to authenticated
with check (
  (coalesce(public.usuario_admin(), false)
   or coalesce(public.usuario_pode_acessar_sala('P3'), false))
  and (autor_id is null or autor_id = auth.uid())
);
create policy "P3 registros atualizacao autorizados"
on public.p3_planejamento_registros for update to authenticated
using (
  coalesce(public.usuario_admin(), false)
  or coalesce(public.usuario_pode_acessar_sala('P3'), false)
)
with check (
  coalesce(public.usuario_admin(), false)
  or coalesce(public.usuario_pode_acessar_sala('P3'), false)
);
create policy "P3 registros exclusao autorizados"
on public.p3_planejamento_registros for delete to authenticated
using (
  coalesce(public.usuario_admin(), false)
  or coalesce(public.usuario_pode_acessar_sala('P3'), false)
);

-- P5: reconhece P5, CCOMSOC, CCO e MSOC no Registro de Efetivo.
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

-- Álbuns: somente equipe autorizada controla criação, edição e exclusão.
do $$
declare p record;
begin
  for p in select policyname from pg_policies
    where schemaname='public' and tablename='p5_albuns'
      and cmd in ('INSERT','UPDATE','DELETE','ALL')
  loop
    execute format('drop policy %I on public.p5_albuns', p.policyname);
  end loop;
end $$;
create policy p5_albuns_insert_autorizado
on public.p5_albuns for insert to authenticated
with check (public.p5_usuario_autorizado() and criado_por = auth.uid());
create policy p5_albuns_update_autorizado
on public.p5_albuns for update to authenticated
using (public.p5_usuario_autorizado())
with check (public.p5_usuario_autorizado());
create policy p5_albuns_delete_autorizado
on public.p5_albuns for delete to authenticated
using (public.p5_usuario_autorizado());

-- Fotos: todos os autenticados podem enviar; somente P5/CCO/MSOC/Admin gerenciam.
do $$
declare p record;
begin
  for p in select policyname from pg_policies
    where schemaname='public' and tablename='fotos_batalhao'
      and cmd in ('INSERT','UPDATE','DELETE','ALL')
  loop
    execute format('drop policy %I on public.fotos_batalhao', p.policyname);
  end loop;
end $$;
drop policy if exists fotos_batalhao_select_autenticado on public.fotos_batalhao;
create policy fotos_batalhao_select_autenticado
on public.fotos_batalhao for select to authenticated
using (true);
create policy fotos_batalhao_insert_autenticado
on public.fotos_batalhao for insert to authenticated
with check (auth.uid() is not null);
create policy fotos_batalhao_update_autorizado
on public.fotos_batalhao for update to authenticated
using (public.p5_usuario_autorizado())
with check (public.p5_usuario_autorizado());
create policy fotos_batalhao_delete_autorizado
on public.fotos_batalhao for delete to authenticated
using (public.p5_usuario_autorizado());

grant select, insert, update, delete on public.p5_albuns to authenticated;
grant select, insert, update, delete on public.fotos_batalhao to authenticated;
