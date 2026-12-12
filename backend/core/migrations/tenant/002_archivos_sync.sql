-- Archivos (metadatos; el contenido vive en /data/tenants/{slug}/files) y sync base.

CREATE TABLE archivos (
  id                 uuid PRIMARY KEY,
  sha256             text   NOT NULL CHECK (sha256 ~ '^[0-9a-f]{64}$'),
  tamano             bigint NOT NULL CHECK (tamano >= 0),
  mime               text   NOT NULL,
  ruta               text   NOT NULL,  -- relativa a /data/tenants/{slug}/files
  creado_por         uuid   NOT NULL REFERENCES usuarios(id),
  creado             timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);
SELECT cobro_registrar_tabla('archivos');

-- Registro genérico de entidades sincronizables (almacén por defecto de los módulos offline).
CREATE TABLE sync_registros (
  modulo             text    NOT NULL,
  entidad            text    NOT NULL,
  entidad_id         text    NOT NULL,
  version            integer NOT NULL,
  datos              jsonb,
  eliminado          boolean NOT NULL DEFAULT false,
  actualizado        timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (modulo, entidad, entidad_id)
);
-- La auditoría de sync_registros guarda el id compuesto en entidad_id vía columna generada.
ALTER TABLE sync_registros ADD COLUMN id text GENERATED ALWAYS AS (modulo || ':' || entidad || ':' || entidad_id) STORED;
SELECT cobro_registrar_tabla('sync_registros');

-- Diario de cambios: el cursor de /sync/pull es "cursor".
CREATE TABLE sync_cambios (
  cursor             bigserial PRIMARY KEY,
  modulo             text    NOT NULL,
  entidad            text    NOT NULL,
  entidad_id         text    NOT NULL,
  operacion          text    NOT NULL CHECK (operacion IN ('upsert', 'delete')),
  version            integer NOT NULL,
  datos              jsonb,
  creado             timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX sync_cambios_modulo_idx ON sync_cambios (modulo, cursor);

-- Operaciones ya procesadas (idempotencia por UUIDv7 del cliente).
CREATE TABLE sync_ops (
  id                 uuid PRIMARY KEY,
  usuario_id         uuid NOT NULL REFERENCES usuarios(id),
  dispositivo_id     uuid NOT NULL REFERENCES dispositivos(id),
  resultado          jsonb NOT NULL,
  recibido           timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);
