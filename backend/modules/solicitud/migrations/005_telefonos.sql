-- Varios teléfonos por solicitud, con tipo (ADR-027). Reemplaza la columna telefono_cifrado: los
-- teléfonos van en orden en su propia tabla; el primero es el principal. El número va en E.164,
-- cifrado por campo con el mismo contexto que la columna anterior ('solicitudes.telefono'), así
-- que se copia sin descifrar.
CREATE TABLE solicitud_telefonos (
  id                 bigserial PRIMARY KEY,               -- para la auditoría (entidad_id)
  solicitud_id       uuid NOT NULL REFERENCES solicitudes(id) ON DELETE CASCADE,
  tipo               text NOT NULL CHECK (tipo IN ('movil', 'casa', 'trabajo', 'referencia', 'otro')),
  numero_cifrado     bytea NOT NULL,
  orden              smallint NOT NULL CHECK (orden >= 1),
  ultima_interaccion timestamptz NOT NULL DEFAULT now(),
  UNIQUE (solicitud_id, orden)
);
SELECT cobro_registrar_tabla('solicitud_telefonos');

INSERT INTO solicitud_telefonos (solicitud_id, tipo, numero_cifrado, orden)
  SELECT id, 'movil', telefono_cifrado, 1 FROM solicitudes WHERE telefono_cifrado IS NOT NULL;

ALTER TABLE solicitudes DROP COLUMN telefono_cifrado;
