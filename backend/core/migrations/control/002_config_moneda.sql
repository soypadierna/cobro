-- Configuración por cliente: moneda del cliente y config de cada módulo (desde clients/<slug>.yaml).

ALTER TABLE tenants
  ADD COLUMN moneda_codigo    text     NOT NULL DEFAULT 'XXX' CHECK (moneda_codigo ~ '^[A-Z]{3}$'),
  ADD COLUMN moneda_decimales smallint NOT NULL DEFAULT 0 CHECK (moneda_decimales BETWEEN 0 AND 4);
-- Sin valor por defecto en adelante: crear-cliente / actualizar-cliente la escriben desde el yaml.
ALTER TABLE tenants ALTER COLUMN moneda_codigo DROP DEFAULT, ALTER COLUMN moneda_decimales DROP DEFAULT;

ALTER TABLE tenant_modules
  ADD COLUMN config jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(config) = 'object');
