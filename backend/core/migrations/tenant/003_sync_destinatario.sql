-- Cambios dirigidos a un usuario (p. ej. el estado de una solicitud le llega solo a su creador).
-- NULL = para todos los usuarios del cliente con sync.usar (comportamiento anterior).
ALTER TABLE sync_cambios ADD COLUMN destinatario uuid NULL REFERENCES usuarios(id);
CREATE INDEX sync_cambios_destinatario_idx ON sync_cambios (destinatario, cursor) WHERE destinatario IS NOT NULL;
