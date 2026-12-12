import type pg from 'pg';

/** Transacción con actor opcional para la auditoría (login/refresh, antes de tener sesión). */
export async function transaccion<T>(
  pool: pg.Pool,
  actor: { usuarioId: string | null; dispositivoId: string | null },
  fn: (db: pg.PoolClient) => Promise<T>,
): Promise<T> {
  const db = await pool.connect();
  try {
    await db.query('BEGIN');
    await db.query("SELECT set_config('cobro.usuario_id', $1, true), set_config('cobro.dispositivo_id', $2, true)", [
      actor.usuarioId ?? '',
      actor.dispositivoId ?? '',
    ]);
    const r = await fn(db);
    await db.query('COMMIT');
    return r;
  } catch (e) {
    await db.query('ROLLBACK').catch(() => undefined);
    throw e;
  } finally {
    db.release();
  }
}

/** Fija el actor dentro de una transacción ya abierta. */
export async function fijarActor(db: pg.ClientBase, usuarioId: string, dispositivoId: string): Promise<void> {
  await db.query("SELECT set_config('cobro.usuario_id', $1, true), set_config('cobro.dispositivo_id', $2, true)", [
    usuarioId,
    dispositivoId,
  ]);
}
