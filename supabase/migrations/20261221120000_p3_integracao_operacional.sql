-- ROTA | P3 integrado: numeração sequencial e vínculos entre módulos
create sequence if not exists public.p3_planejamento_numero_seq start 1;

create table if not exists public.p3_planejamento_registros (
  id uuid primary key default gen_random_uuid(),
  tipo text not null check (tipo in ('escala','operacao','os','planejamento','relatorio','historico')),
  numero bigint,
  dados jsonb not null default '{}'::jsonb,
  vinculos jsonb not null default '{}'::jsonb,
  autor_id uuid references auth.users(id) on delete set null,
  autor_nome text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.p3_planejamento_registros
  add column if not exists numero bigint,
  add column if not exists vinculos jsonb not null default '{}'::jsonb,
  add column if not exists updated_at timestamptz not null default now();

create index if not exists p3_planejamento_registros_tipo_data_idx
  on public.p3_planejamento_registros (tipo, created_at desc);
create index if not exists p3_planejamento_registros_vinculos_idx
  on public.p3_planejamento_registros using gin (vinculos);
create unique index if not exists p3_planejamento_registros_tipo_numero_uidx
  on public.p3_planejamento_registros (tipo, numero) where numero is not null;

create or replace function public.p3_atualizar_registro()
returns trigger language plpgsql set search_path=public as $$
begin
  if new.numero is null then
    new.numero := nextval('public.p3_planejamento_numero_seq');
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists p3_registro_numero_trg on public.p3_planejamento_registros;
create trigger p3_registro_numero_trg
before insert or update on public.p3_planejamento_registros
for each row execute function public.p3_atualizar_registro();

alter table public.p3_planejamento_registros enable row level security;
drop policy if exists "P3 registros leitura autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros insercao autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros atualizacao autenticados" on public.p3_planejamento_registros;
drop policy if exists "P3 registros exclusao autenticados" on public.p3_planejamento_registros;

create policy "P3 registros leitura autenticados"
on public.p3_planejamento_registros for select to authenticated
using (auth.uid() is not null);

create policy "P3 registros insercao autenticados"
on public.p3_planejamento_registros for insert to authenticated
with check (auth.uid() is not null and (autor_id is null or autor_id = auth.uid()));

create policy "P3 registros atualizacao autenticados"
on public.p3_planejamento_registros for update to authenticated
using (auth.uid() is not null) with check (auth.uid() is not null);

create policy "P3 registros exclusao autenticados"
on public.p3_planejamento_registros for delete to authenticated
using (auth.uid() is not null);

grant select, insert, update, delete on public.p3_planejamento_registros to authenticated;
grant usage, select on sequence public.p3_planejamento_numero_seq to authenticated;
