import type pg from 'pg';

export interface RegistroLectura {
  /** Ej. 'archivos', 'clientes'. */
  entidad: string;
  entidadId: string;
  /** Ej. 'lectura', 'lectura.imagen'. */
  accion?: string;
}

/**
 * Registra una lectura sensible. Usa el usuario/dispositivo de la transacción actual
 * (SET LOCAL cobro.*), igual que los triggers. Nunca guarda el contenido leído.
 */
export async function auditarLectura(db: pg.ClientBase, r: RegistroLectura): Promise<void> {
  await db.query(
    `INSERT INTO auditoria (usuario_id, dispositivo_id, accion, entidad, entidad_id)
     VALUES (NULLIF(current_setting('cobro.usuario_id', true), '')::uuid,
             NULLIF(current_setting('cobro.dispositivo_id', true), '')::uuid,
             $1, $2, $3)`,
    [r.accion ?? 'lectura', r.entidad, r.entidadId],
  );
}

/** Registra un evento (login, logout, revocación...) con actor explícito. */
export async function auditarEvento(
  db: pg.ClientBase,
  e: { accion: string; entidad: string; entidadId: string | null; usuarioId: string | null; dispositivoId: string | null },
): Promise<void> {
  await db.query(
    `INSERT INTO auditoria (usuario_id, dispositivo_id, accion, entidad, entidad_id)
     VALUES ($1, $2, $3, $4, $5)`,
    [e.usuarioId, e.dispositivoId, e.accion, e.entidad, e.entidadId],
  );
}
