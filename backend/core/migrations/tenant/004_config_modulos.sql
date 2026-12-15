-- Config de cada módulo editada desde la API (PUT /config/modulos/:id, ADR-022).
-- Sin fila, vale la semilla del yaml del cliente (tenant_modules.config en la base de control,
-- que la API solo puede leer: ADR-014). `actualizar-cliente --forzar-config` borra la fila.
CREATE TABLE config_modulos (
  id                 text PRIMARY KEY CHECK (id ~ '^[a-z][a-z0-9_]*$'),  -- id del módulo
  config             jsonb       NOT NULL,
  version            integer     NOT NULL CHECK (version > 0),
  actualizado        timestamptz NOT NULL DEFAULT now(),
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);
SELECT cobro_registrar_tabla('config_modulos');

INSERT INTO permisos (codigo, modulo) VALUES ('config.editar', 'core');
INSERT INTO roles_permisos (rol, permiso) VALUES ('jefe', 'config.editar');
