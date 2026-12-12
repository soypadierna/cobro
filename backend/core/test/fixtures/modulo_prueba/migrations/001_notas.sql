-- Módulo de prueba: una tabla de negocio registrada con auditoría y retención.
CREATE TABLE prueba_notas (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  texto              text NOT NULL,
  creado_por         uuid NOT NULL,
  ultima_interaccion timestamptz NOT NULL DEFAULT now()
);
SELECT cobro_registrar_tabla('prueba_notas');
