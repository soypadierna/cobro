-- Módulo solicitud (Fase 1). Datos muy sensibles cifrados por campo (ADR-016):
-- cédula y fecha de nacimiento en solicitudes, GPS en solicitud_documentos.

CREATE TABLE solicitudes (
  id                       uuid PRIMARY KEY,                -- UUIDv7 generado en la app
  estado                   text NOT NULL CHECK (estado IN ('enviada', 'en_revision', 'aprobada', 'rechazada', 'devuelta')),
  cliente_id               text NULL,                       -- null si es un cliente nuevo
  cedula_cifrada           bytea NOT NULL,
  cedula_hmac              bytea NOT NULL CHECK (octet_length(cedula_hmac) = 32),
  nombres                  text NOT NULL CHECK (char_length(nombres) BETWEEN 1 AND 80),
  apellidos                text NOT NULL CHECK (char_length(apellidos) BETWEEN 1 AND 80),
  fecha_nacimiento_cifrada bytea NOT NULL,
  monto_solicitado         bigint NOT NULL CHECK (monto_solicitado > 0),
  monto_aprobado           bigint NULL CHECK (monto_aprobado > 0 AND monto_aprobado <= monto_solicitado),
  metodo                   text NOT NULL,
  fiador_cliente_id        text NULL,
  nota                     text NULL CHECK (char_length(nota) <= 500),
  motivo                   text NULL CHECK (char_length(motivo) <= 500),
  consentimiento_at        timestamptz NOT NULL,
  consentimiento_version   text NOT NULL,
  creado_por               uuid NOT NULL REFERENCES usuarios(id),
  dispositivo_id           uuid NULL REFERENCES dispositivos(id),
  version                  integer NOT NULL DEFAULT 1,
  creado                   timestamptz NOT NULL DEFAULT now(),
  actualizado              timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion       timestamptz NOT NULL DEFAULT now(),
  CHECK (estado <> 'aprobada' OR monto_aprobado IS NOT NULL),
  CHECK (estado = 'aprobada' OR monto_aprobado IS NULL)
);
-- Una sola solicitud activa por cédula (índice ciego, nunca la cédula en claro).
CREATE UNIQUE INDEX solicitudes_cedula_activa ON solicitudes (cedula_hmac) WHERE estado IN ('enviada', 'en_revision');
CREATE INDEX solicitudes_creado_por_idx ON solicitudes (creado_por, actualizado DESC);
CREATE INDEX solicitudes_estado_idx ON solicitudes (estado, actualizado);
SELECT cobro_registrar_tabla('solicitudes');

CREATE TABLE solicitud_documentos (
  id                 uuid PRIMARY KEY,
  solicitud_id       uuid NOT NULL REFERENCES solicitudes(id) ON DELETE CASCADE,
  tipo               text NOT NULL CHECK (tipo ~ '^[a-z][a-z0-9_]{1,40}$'),
  archivo_id         uuid NOT NULL REFERENCES archivos(id),
  origen             text NOT NULL CHECK (origen IN ('camara', 'galeria')),
  gps_cifrado        bytea NULL,
  capturado_at       timestamptz NULL,
  sha256             text NOT NULL CHECK (sha256 ~ '^[0-9a-f]{64}$'),
  ocr_confianza      real NULL CHECK (ocr_confianza BETWEEN 0 AND 1),
  ultima_interaccion timestamptz NOT NULL DEFAULT now(),
  UNIQUE (solicitud_id, archivo_id)
);
CREATE INDEX solicitud_documentos_archivo_idx ON solicitud_documentos (archivo_id);
SELECT cobro_registrar_tabla('solicitud_documentos');

-- Historial con valores. Append-only: el rol del cliente no puede modificarlo ni borrarlo.
CREATE TABLE solicitud_eventos (
  id                 bigserial PRIMARY KEY,
  solicitud_id       uuid NOT NULL REFERENCES solicitudes(id),
  de_estado          text NULL,
  a_estado           text NOT NULL,
  actor              uuid NULL REFERENCES usuarios(id),
  motivo             text NULL,
  monto              bigint NULL,
  at                 timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX solicitud_eventos_solicitud_idx ON solicitud_eventos (solicitud_id, id);
SELECT cobro_registrar_tabla('solicitud_eventos');
COMMENT ON TABLE solicitud_eventos IS 'cobro:append-only';
