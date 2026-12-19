-- Acrescenta ao RSO o total de pessoas conduzidas à delegacia.
-- O campo presos existente continua representando pessoas apreendidas.
ALTER TABLE public.rsos
  ADD COLUMN IF NOT EXISTS conduzidos integer NOT NULL DEFAULT 0
  CHECK (conduzidos >= 0);
