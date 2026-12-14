import type { FastifyInstance, preHandlerHookHandler } from 'fastify';
import type pg from 'pg';
import { z } from 'zod';
import { conTransaccion, exigirPermiso } from '../auth/sesion.js';
import type { Tenants } from '../db/tenants.js';
import { parsear } from '../http/validar.js';
import { esquemaOp, type ManejadorSync, type OpSync, type ResultadoOp } from './tipos.js';

const esquemaPush = z.object({ ops: z.array(esquemaOp).min(1).max(500) });
const esquemaPull = z.object({
  cursor: z.coerce.number().int().nonnegative().default(0),
  limite: z.coerce.number().int().min(1).max(1000).default(500),
});

/** Almacén genérico: versión por entidad, el servidor tiene la última palabra. */
export const manejadorGenerico: ManejadorSync = {
  async aplicar(db: pg.ClientBase, op: OpSync): Promise<ResultadoOp> {
    const actual = await db.query<{ version: number; datos: unknown; eliminado: boolean }>(
      `SELECT version, datos, eliminado FROM sync_registros
        WHERE modulo = $1 AND entidad = $2 AND entidad_id = $3 FOR UPDATE`,
      [op.modulo, op.entidad, op.entidad_id],
    );
    const fila = actual.rows[0];
    if ((fila?.version ?? null) !== op.version_base) {
      if (!fila) return { id: op.id, estado: 'rechazada', motivo: 'version_base_inexistente' };
      return { id: op.id, estado: 'conflicto', servidor: fila };
    }
    const version = (fila?.version ?? 0) + 1;
    const eliminado = op.operacion === 'delete';
    const datos = eliminado ? null : (op.datos ?? {});
    await db.query(
      `INSERT INTO sync_registros (modulo, entidad, entidad_id, version, datos, eliminado)
       VALUES ($1, $2, $3, $4, $5, $6)
       ON CONFLICT (modulo, entidad, entidad_id)
       DO UPDATE SET version = EXCLUDED.version, datos = EXCLUDED.datos, eliminado = EXCLUDED.eliminado,
                     actualizado = now()`,
      [op.modulo, op.entidad, op.entidad_id, version, datos, eliminado],
    );
    await db.query(
      `INSERT INTO sync_cambios (modulo, entidad, entidad_id, operacion, version, datos)
       VALUES ($1, $2, $3, $4, $5, $6)`,
      [op.modulo, op.entidad, op.entidad_id, op.operacion, version, datos],
    );
    return { id: op.id, estado: 'aplicada', version };
  },
};

/**
 * /sync/push y /sync/pull. Solo participan los módulos habilitados para el cliente con
 * supportsOffline = true. Cada operación es idempotente por su UUIDv7.
 */
export function rutasSync(
  app: FastifyInstance,
  autenticar: preHandlerHookHandler,
  tenants: Tenants,
  manejadores: Map<string, ManejadorSync>,
): void {
  const pre = [autenticar, exigirPermiso('sync.usar')];

  app.post('/sync/push', { preHandler: pre }, async (req) => {
    const { ops } = parsear(esquemaPush, req.body);
    const info = await tenants.info(req.sesion!.tenant);
    const offline = info?.modulosOffline ?? new Set<string>();
    const resultados: ResultadoOp[] = [];
    for (const op of ops) {
      const r = await conTransaccion(req, async (db) => {
        const previa = await db.query<{ resultado: ResultadoOp }>('SELECT resultado FROM sync_ops WHERE id = $1', [op.id]);
        if (previa.rows[0]) return previa.rows[0].resultado;
        let res: ResultadoOp;
        if (!offline.has(op.modulo)) {
          res = { id: op.id, estado: 'rechazada', motivo: 'modulo_no_sincroniza' };
        } else {
          const s = req.sesion!;
          res = await (manejadores.get(op.modulo) ?? manejadorGenerico).aplicar(db, op, {
            usuarioId: s.usuarioId,
            dispositivoId: s.dispositivoId,
            permisos: s.permisos,
          });
        }
        await db.query('INSERT INTO sync_ops (id, usuario_id, dispositivo_id, resultado) VALUES ($1, $2, $3, $4)', [
          op.id,
          req.sesion!.usuarioId,
          req.sesion!.dispositivoId,
          res,
        ]);
        return res;
      });
      resultados.push(r);
    }
    return { resultados };
  });

  app.get('/sync/pull', { preHandler: pre }, async (req) => {
    const q = parsear(esquemaPull, req.query);
    const info = await tenants.info(req.sesion!.tenant);
    const modulos = [...(info?.modulosOffline ?? [])];
    const r = await req.sesion!.pool.query<{ cursor: string }>(
      `SELECT cursor, modulo, entidad, entidad_id, operacion, version, datos
         FROM sync_cambios
        WHERE cursor > $1 AND modulo = ANY($2::text[])
          AND (destinatario IS NULL OR destinatario = $4)
        ORDER BY cursor LIMIT $3`,
      [q.cursor, modulos, q.limite + 1, req.sesion!.usuarioId],
    );
    const hayMas = r.rows.length > q.limite;
    const cambios = r.rows.slice(0, q.limite).map((c) => ({ ...c, cursor: Number(c.cursor) }));
    return {
      cambios,
      cursor: cambios.length ? cambios[cambios.length - 1]!.cursor : q.cursor,
      hay_mas: hayMas,
    };
  });
}
