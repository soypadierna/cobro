-- Base de control de Cobro: clientes (tenants), sus módulos, superadmins y builds.

CREATE TABLE tenants (
  slug               text PRIMARY KEY CHECK (slug ~ '^[a-z][a-z0-9]{1,30}$'),
  nombre             text        NOT NULL,
  pais               text        NOT NULL,
  activo             boolean     NOT NULL DEFAULT true,
  creado             timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE tenant_modules (
  tenant_slug        text        NOT NULL REFERENCES tenants(slug) ON DELETE CASCADE,
  modulo_id          text        NOT NULL CHECK (modulo_id ~ '^[a-z][a-z0-9_]*$'),
  version            text        NOT NULL,
  offline            boolean     NOT NULL DEFAULT false,  -- supportsOffline: puede usar /sync
  habilitado         boolean     NOT NULL DEFAULT true,
  actualizado        timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tenant_slug, modulo_id)
);

CREATE TABLE superadmins (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  usuario            text        NOT NULL UNIQUE CHECK (usuario = lower(usuario)),
  password_hash      text        NOT NULL,
  activo             boolean     NOT NULL DEFAULT true,
  creado             timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE builds (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_slug        text        NOT NULL REFERENCES tenants(slug),
  version_app        text        NOT NULL,
  modulos            jsonb       NOT NULL,
  server_url         text        NOT NULL,
  plataforma         text        NOT NULL,
  creado             timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);
