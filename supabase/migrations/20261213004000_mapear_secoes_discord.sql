-- Mapeamento dos cargos de seção do servidor ROTA.
-- Ordem conforme informada: P1, P2, P3, P4 e P5.
-- Executar uma única vez no Supabase SQL Editor.

insert into public.discord_role_mappings
  (role_id, role_name, role_kind, mapped_value, enabled, updated_at)
values
  ('1214726930591653918', 'P1', 'secao', 'P1', true, now()),
  ('1214726962929598504', 'P2', 'secao', 'P2', true, now()),
  ('1214726969472712704', 'P3', 'secao', 'P3', true, now()),
  ('1214726973276815380', 'P4', 'secao', 'P4', true, now()),
  ('1214727034371186790', 'P5', 'secao', 'P5', true, now())
on conflict (role_id) do update set
  role_name = excluded.role_name,
  role_kind = excluded.role_kind,
  mapped_value = excluded.mapped_value,
  enabled = excluded.enabled,
  updated_at = now();
