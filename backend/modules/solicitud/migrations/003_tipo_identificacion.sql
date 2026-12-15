-- Tipo de identificación del solicitante (ADR-019): cédula o DIMEX (extranjeros en Costa Rica).
-- Define qué imágenes se exigen (el DIMEX trae todos los datos al frente). No es un dato sensible.
-- Las solicitudes previas eran todas con cédula.
ALTER TABLE solicitudes
  ADD COLUMN tipo_identificacion text NOT NULL DEFAULT 'cedula'
    CHECK (tipo_identificacion IN ('cedula', 'dimex'));
