-- Núcleo de la base de un cliente: auditoría, usuarios, roles, permisos, dispositivos, tokens.

-- ---------------------------------------------------------------------------
-- Auditoría (append-only)
-- ---------------------------------------------------------------------------
CREATE TABLE auditoria (
  id             bigserial PRIMARY KEY,
  fecha          timestamptz NOT NULL DEFAULT now(),
  usuario_id     uuid,
  dispositivo_id uuid,
  accion         text NOT NULL,
  entidad        text NOT NULL,
  entidad_id     text,
  -- Resumen del cambio: solo nombres de campos, nunca valores en claro.
  diff           jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX auditoria_fecha_idx ON auditoria (fecha);
CREATE INDEX auditoria_entidad_idx ON auditoria (entidad, entidad_id);

CREATE FUNCTION cobro_auditoria_inmutable() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'auditoria es append-only (% no permitido)', TG_OP
    USING ERRCODE = 'insufficient_privilege';
END;
$$;

CREATE TRIGGER auditoria_inmutable
  BEFORE UPDATE OR DELETE ON auditoria
  FOR EACH ROW EXECUTE FUNCTION cobro_auditoria_inmutable();
CREATE TRIGGER auditoria_sin_truncate
  BEFORE TRUNCATE ON auditoria
  FOR EACH STATEMENT EXECUTE FUNCTION cobro_auditoria_inmutable();

-- Trigger genérico de auditoría. TG_ARGV: columnas a ignorar (ruido).
-- El usuario y el dispositivo vienen de la transacción (SET LOCAL cobro.*).
CREATE FUNCTION cobro_auditar() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
  ignorar text[] := COALESCE(TG_ARGV::text[], '{}') || ARRAY['actualizado', 'ultima_interaccion'];
  campos  text[];
  fila    jsonb;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    SELECT array_agg(n.key ORDER BY n.key) INTO campos
      FROM jsonb_each(to_jsonb(NEW)) n
      JOIN jsonb_each(to_jsonb(OLD)) o USING (key)
     WHERE n.value IS DISTINCT FROM o.value
       AND NOT (n.key = ANY (ignorar));
    IF campos IS NULL THEN
      RETURN NULL;  -- sin cambios relevantes
    END IF;
    fila := to_jsonb(NEW);
  ELSIF TG_OP = 'INSERT' THEN
    SELECT array_agg(k ORDER BY k) INTO campos
      FROM jsonb_object_keys(to_jsonb(NEW)) k
     WHERE NOT (k = ANY (ignorar));
    fila := to_jsonb(NEW);
  ELSE
    campos := '{}';
    fila := to_jsonb(OLD);
  END IF;

  INSERT INTO auditoria (usuario_id, dispositivo_id, accion, entidad, entidad_id, diff)
  VALUES (
    NULLIF(current_setting('cobro.usuario_id', true), '')::uuid,
    NULLIF(current_setting('cobro.dispositivo_id', true), '')::uuid,
    lower(TG_OP),
    TG_TABLE_NAME,
    fila ->> 'id',
    jsonb_build_object('campos', to_jsonb(campos))
  );
  RETURN NULL;
END;
$$;

-- Mantiene ultima_interaccion en cada UPDATE (retención).
CREATE FUNCTION cobro_tocar() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.ultima_interaccion := now();
  RETURN NEW;
END;
$$;

-- Registra una tabla de negocio: auditoría + ultima_interaccion.
-- Los módulos la llaman en sus migraciones:
--   SELECT cobro_registrar_tabla('mi_tabla', ARRAY['columna_ruidosa']);
CREATE FUNCTION cobro_registrar_tabla(tabla text, ignorar text[] DEFAULT '{}')
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = 'public' AND table_name = tabla AND column_name = 'ultima_interaccion'
  ) THEN
    RAISE EXCEPTION 'la tabla % debe tener la columna ultima_interaccion', tabla;
  END IF;
  EXECUTE format(
    'CREATE TRIGGER %I AFTER INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION cobro_auditar(%s)',
    tabla || '_auditar', tabla,
    COALESCE((SELECT string_agg(quote_literal(c), ', ') FROM unnest(ignorar) c), '')
  );
  EXECUTE format(
    'CREATE TRIGGER %I BEFORE UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION cobro_tocar()',
    tabla || '_tocar', tabla
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- Roles y permisos
-- ---------------------------------------------------------------------------
CREATE TABLE roles (
  codigo             text PRIMARY KEY,
  descripcion        text NOT NULL,
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);
INSERT INTO roles (codigo, descripcion) VALUES
  ('jefe',       'Jefe'),
  ('supervisor', 'Supervisor'),
  ('analista',   'Analista'),
  ('cobrador',   'Cobrador');

CREATE TABLE permisos (
  codigo             text PRIMARY KEY CHECK (codigo ~ '^[a-z][a-z0-9_]*\.[a-z][a-z0-9_.]*$'),
  modulo             text NOT NULL,
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE roles_permisos (
  rol                text NOT NULL REFERENCES roles(codigo),
  permiso            text NOT NULL REFERENCES permisos(codigo) ON DELETE CASCADE,
  ultima_interaccion timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (rol, permiso)
);

INSERT INTO permisos (codigo, modulo) VALUES
  ('usuarios.ver',         'core'),
  ('usuarios.crear',       'core'),
  ('dispositivos.ver',     'core'),
  ('dispositivos.revocar', 'core'),
  ('auditoria.ver',        'core'),
  ('archivos.subir',       'core'),
  ('archivos.ver',         'core'),
  ('sync.usar',            'core');

INSERT INTO roles_permisos (rol, permiso)
SELECT 'jefe', codigo FROM permisos;
INSERT INTO roles_permisos (rol, permiso) VALUES
  ('supervisor', 'usuarios.ver'),
  ('supervisor', 'dispositivos.ver'),
  ('supervisor', 'auditoria.ver'),
  ('supervisor', 'archivos.subir'),
  ('supervisor', 'archivos.ver'),
  ('supervisor', 'sync.usar'),
  ('analista',   'archivos.subir'),
  ('analista',   'archivos.ver'),
  ('analista',   'sync.usar'),
  ('cobrador',   'archivos.subir'),
  ('cobrador',   'sync.usar');

-- ---------------------------------------------------------------------------
-- Usuarios, dispositivos y refresh tokens
-- ---------------------------------------------------------------------------
CREATE TABLE usuarios (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  usuario            text NOT NULL UNIQUE CHECK (usuario = lower(usuario)),
  nombre             text NOT NULL,
  rol                text NOT NULL REFERENCES roles(codigo),
  password_hash      text NOT NULL,
  activo             boolean NOT NULL DEFAULT true,
  creado             timestamptz NOT NULL DEFAULT now(),
  actualizado        timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE dispositivos (
  id                 uuid PRIMARY KEY,  -- generado en el dispositivo
  usuario_id         uuid NOT NULL REFERENCES usuarios(id),
  nombre             text NOT NULL,
  plataforma         text NOT NULL,
  revocado           boolean NOT NULL DEFAULT false,
  revocado_en        timestamptz,
  revocado_por       uuid REFERENCES usuarios(id),
  creado             timestamptz NOT NULL DEFAULT now(),
  ultimo_uso         timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX dispositivos_usuario_idx ON dispositivos (usuario_id);

CREATE TABLE refresh_tokens (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  usuario_id         uuid NOT NULL REFERENCES usuarios(id),
  dispositivo_id     uuid NOT NULL REFERENCES dispositivos(id),
  familia            uuid NOT NULL,
  token_hash         text NOT NULL UNIQUE,  -- SHA-256 del token, nunca el token
  creado             timestamptz NOT NULL DEFAULT now(),
  expira             timestamptz NOT NULL,
  usado_en           timestamptz,
  revocado_en        timestamptz,
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX refresh_tokens_dispositivo_idx ON refresh_tokens (dispositivo_id);
CREATE INDEX refresh_tokens_familia_idx ON refresh_tokens (familia);

SELECT cobro_registrar_tabla('roles_permisos');
SELECT cobro_registrar_tabla('usuarios');
SELECT cobro_registrar_tabla('dispositivos', ARRAY['ultimo_uso']);
SELECT cobro_registrar_tabla('refresh_tokens');
