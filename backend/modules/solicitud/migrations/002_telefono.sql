-- Teléfono del solicitante (ADR-018), cifrado por campo igual que la cédula (ADR-016).
-- Nullable solo por las filas anteriores a esta migración: el servidor lo exige en todo envío.
ALTER TABLE solicitudes ADD COLUMN telefono_cifrado bytea NULL;
