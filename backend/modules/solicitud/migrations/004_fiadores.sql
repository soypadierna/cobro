-- Varios fiadores por solicitud (ADR-024). Reemplaza la columna fiador_cliente_id: los fiadores van
-- en orden en su propia tabla. El máximo por solicitud lo pone la config (max_fiadores) y lo valida
-- el servidor; aquí solo se garantiza que no se repitan.
CREATE TABLE solicitud_fiadores (
  id                 bigserial PRIMARY KEY,               -- para la auditoría (entidad_id)
  solicitud_id       uuid NOT NULL REFERENCES solicitudes(id) ON DELETE CASCADE,
  cliente_id         text NOT NULL CHECK (char_length(cliente_id) BETWEEN 1 AND 100),
  orden              smallint NOT NULL CHECK (orden >= 1),
  ultima_interaccion timestamptz NOT NULL DEFAULT now(),
  UNIQUE (solicitud_id, orden),
  UNIQUE (solicitud_id, cliente_id)
);
CREATE INDEX solicitud_fiadores_cliente_idx ON solicitud_fiadores (cliente_id);
SELECT cobro_registrar_tabla('solicitud_fiadores');

INSERT INTO solicitud_fiadores (solicitud_id, cliente_id, orden)
  SELECT id, fiador_cliente_id, 1 FROM solicitudes WHERE fiador_cliente_id IS NOT NULL;

ALTER TABLE solicitudes DROP COLUMN fiador_cliente_id;
