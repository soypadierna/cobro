import type { FastifyReply, FastifyRequest, preHandlerHookHandler } from 'fastify';
import type pg from 'pg';
import type { Tenants } from '../db/tenants.js';
import { noAutenticado, sinPermiso } from '../http/errores.js';
import type { Tokens } from './tokens.js';

export interface Sesion {
  tenant: string;
  usuarioId: string;
  dispositivoId: string;
  rol: string;
  permisos: Set<string>;
  pool: pg.Pool;
}

declare module 'fastify' {
  interface FastifyRequest {
    sesion?: Sesion;
  }
}

/**
 * Autenticación por petición: verifica el JWT y luego, en la base del cliente del token,
 * que el usuario siga activo y el dispositivo no esté revocado. Los permisos se leen de la
 * base en cada petición (no se confía en el token ni en la UI).
 */
export function crearAutenticador(tokens: Tokens, tenants: Tenants): preHandlerHookHandler {
  return async function autenticar(req: FastifyRequest, _reply: FastifyReply): Promise<void> {
    const h = req.headers.authorization;
    if (!h?.startsWith('Bearer ')) throw noAutenticado();
    let claims;
    try {
      claims = await tokens.verificarAcceso(h.slice(7));
    } catch {
      throw noAutenticado('token_invalido');
    }
    const pool = await tenants.pool(claims.tid);
    if (!pool) throw noAutenticado('token_invalido');

    const r = await pool.query<{ rol: string; activo: boolean; revocado: boolean; usado_hace: number; permisos: string[] }>(
      `SELECT u.rol, u.activo, d.revocado,
              EXTRACT(EPOCH FROM now() - d.ultimo_uso)::int AS usado_hace,
              COALESCE((SELECT array_agg(rp.permiso) FROM roles_permisos rp WHERE rp.rol = u.rol), '{}') AS permisos
         FROM usuarios u
         JOIN dispositivos d ON d.usuario_id = u.id
        WHERE u.id = $1 AND d.id = $2`,
      [claims.sub, claims.did],
    );
    const f = r.rows[0];
    if (!f) throw noAutenticado('token_invalido');
    if (f.revocado) throw noAutenticado('dispositivo_revocado');
    if (!f.activo) throw noAutenticado('usuario_inactivo');
    if (f.usado_hace > 300) {
      await pool.query('UPDATE dispositivos SET ultimo_uso = now() WHERE id = $1', [claims.did]);
    }
    req.sesion = {
      tenant: claims.tid,
      usuarioId: claims.sub,
      dispositivoId: claims.did,
      rol: f.rol,
      permisos: new Set(f.permisos),
      pool,
    };
  };
}

/** Exige el permiso; con una lista, basta cualquiera. */
export function exigirPermiso(permiso: string | readonly string[]): preHandlerHookHandler {
  const permisos = typeof permiso === 'string' ? [permiso] : permiso;
  return async function verificarPermiso(req: FastifyRequest): Promise<void> {
    if (!req.sesion) throw noAutenticado();
    if (!permisos.some((p) => req.sesion!.permisos.has(p))) throw sinPermiso();
  };
}

/** Transacción en la base del cliente con el actor fijado para la auditoría. */
export async function conTransaccion<T>(req: FastifyRequest, fn: (db: pg.PoolClient) => Promise<T>): Promise<T> {
  const s = req.sesion;
  if (!s) throw noAutenticado();
  const db = await s.pool.connect();
  try {
    await db.query('BEGIN');
    await db.query("SELECT set_config('cobro.usuario_id', $1, true), set_config('cobro.dispositivo_id', $2, true)", [
      s.usuarioId,
      s.dispositivoId,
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
