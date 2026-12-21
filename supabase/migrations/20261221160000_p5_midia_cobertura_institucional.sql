create extension if not exists pgcrypto;

-- P5 | Mídia e Cobertura Institucional
-- Mantém fotos_batalhao e o bucket fotos-batalhao já utilizados pela página inicial.
-- Fotografias antigas são agrupadas em "Arquivo histórico", sem remover arquivos.

create table if not exists public.p5_albuns (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  categoria text not null,
  data_evento date not null,
  descricao text not null default '',
  destaque boolean not null default false,
  criado_por uuid,
  criado_por_nome text not null default 'Equipe institucional',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.p5_albuns
  add column if not exists destaque boolean not null default false,
  add column if not exists cover_storage_path text,
  add column if not exists criado_por uuid,
  add column if not exists criado_por_nome text not null default 'Equipe institucional',
  add column if not exists updated_at timestamptz not null default now();

alter table public.fotos_batalhao
  add column if not exists album_id uuid,
  add column if not exists destaque boolean not null default false,
  add column if not exists ordem integer not null default 0;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'fotos_batalhao_album_id_fkey'
      and conrelid = 'public.fotos_batalhao'::regclass
  ) then
    alter table public.fotos_batalhao
      add constraint fotos_batalhao_album_id_fkey
      foreign key (album_id) references public.p5_albuns(id) on delete set null;
  end if;
end $$;

create index if not exists p5_albuns_data_evento_idx
  on public.p5_albuns (data_evento desc);
create index if not exists p5_albuns_categoria_idx
  on public.p5_albuns (categoria);
create index if not exists fotos_batalhao_album_id_idx
  on public.fotos_batalhao (album_id, ordem, created_at desc);

-- Preserva e organiza as fotos já publicadas em um álbum histórico.
do $$
declare
  v_album_id uuid;
begin
  if exists (select 1 from public.fotos_batalhao where album_id is null) then
    select id into v_album_id
    from public.p5_albuns
    where nome = 'Arquivo histórico da galeria'
      and categoria = 'Arquivo histórico'
    order by created_at
    limit 1;

    if v_album_id is null then
      insert into public.p5_albuns
        (nome, categoria, data_evento, descricao, destaque, criado_por_nome)
      values
        ('Arquivo histórico da galeria', 'Arquivo histórico', current_date,
         'Fotografias publicadas na galeria anterior do batalhão, preservadas durante a implantação do acervo institucional.',
         false, 'Migração do acervo')
      returning id into v_album_id;
    end if;

    update public.fotos_batalhao
      set album_id = v_album_id
      where album_id is null;
  end if;
end $$;

create or replace function public.p5_atualizar_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists p5_albuns_updated_at on public.p5_albuns;
create trigger p5_albuns_updated_at
before update on public.p5_albuns
for each row execute function public.p5_atualizar_updated_at();

alter table public.p5_albuns enable row level security;

drop policy if exists p5_albuns_select_authenticated on public.p5_albuns;
create policy p5_albuns_select_authenticated
on public.p5_albuns for select
to authenticated
using (true);

-- O portal exibe os controles de criação/edição somente para P5 · CCOMSOC.
-- A política abaixo mantém a compatibilidade com o modelo atual de permissões do portal.
-- Recomenda-se restringir estas três políticas por função no banco quando a coluna
-- oficial de permissões P5 do Registro de Efetivo estiver padronizada.
drop policy if exists p5_albuns_insert_authenticated on public.p5_albuns;
create policy p5_albuns_insert_authenticated
on public.p5_albuns for insert
to authenticated
with check (auth.uid() = criado_por);

drop policy if exists p5_albuns_update_authenticated on public.p5_albuns;
create policy p5_albuns_update_authenticated
on public.p5_albuns for update
to authenticated
using (auth.uid() = criado_por)
with check (auth.uid() = criado_por);

drop policy if exists p5_albuns_delete_authenticated on public.p5_albuns;
create policy p5_albuns_delete_authenticated
on public.p5_albuns for delete
to authenticated
using (auth.uid() = criado_por);


drop policy if exists fotos_batalhao_update_authenticated on public.fotos_batalhao;
create policy fotos_batalhao_update_authenticated
on public.fotos_batalhao for update
to authenticated
using (true)
with check (true);

grant select, insert, update, delete on public.p5_albuns to authenticated;
grant select, insert, update, delete on public.fotos_batalhao to authenticated;
