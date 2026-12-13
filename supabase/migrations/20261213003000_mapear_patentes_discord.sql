-- Mapeamento inicial dos cargos de patente do servidor ROTA.
-- Executar uma única vez no Supabase SQL Editor.
-- IDs são os IDs de cargos Discord fornecidos pelo administrador.

insert into public.discord_role_mappings
  (role_id, role_name, role_kind, mapped_value, enabled, updated_at)
values
  ('967896906812493844', 'Coronel', 'patente', 'coronel', true, now()),
  ('967896906787344444', 'Tenente-Coronel', 'patente', 'tenente_coronel', true, now()),
  ('967896906787344443', 'Major', 'patente', 'major', true, now()),
  ('967896906787344442', 'Capitão', 'patente', 'capitao', true, now()),
  ('967896906787344441', '1º Tenente', 'patente', '1_tenente', true, now()),
  ('967896906787344440', '2º Tenente', 'patente', '2_tenente', true, now()),
  ('967896906787344439', 'Aspirante', 'patente', 'aspirante', true, now()),
  ('967896906787344438', 'Subtenente', 'patente', 'subtenente', true, now()),
  ('967896906787344437', '1º Sargento', 'patente', '1_sargento', true, now()),
  ('967896906787344436', '2º Sargento', 'patente', '2_sargento', true, now()),
  ('967896906787344435', '3º Sargento', 'patente', '3_sargento', true, now()),
  ('967896906770546737', 'Cabo', 'patente', 'cabo', true, now()),
  ('967896906770546736', 'Soldado', 'patente', 'soldado', true, now())
on conflict (role_id) do update set
  role_name = excluded.role_name,
  role_kind = excluded.role_kind,
  mapped_value = excluded.mapped_value,
  enabled = excluded.enabled,
  updated_at = now();
