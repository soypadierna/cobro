import type pg from 'pg';
import { z } from 'zod';

export const esquemaOp = z.object({
  /** UUIDv7 generado en el cliente: idempotencia. */
  id: z.uuid({ version: 'v7' }),
  modulo: z.string().regex(/^[a-z][a-z0-9_]*$/),
  entidad: z.string().regex(/^[a-z][a-z0-9_]*$/),
  entidad_id: z.string().min(1).max(100),
  operacion: z.enum(['upsert', 'delete']),
  /** Versión del servidor sobre la que el cliente hizo el cambio (null = nuevo). */
  version_base: z.number().int().nonnegative().nullable(),
  datos: z.record(z.string(), z.unknown()).nullable().optional(),
});
export type OpSync = z.infer<typeof esquemaOp>;

export type ResultadoOp =
  | { id: string; estado: 'aplicada'; version: number }
  | {
      id: string;
      estado: 'conflicto';
      /** El servidor tiene la última palabra: el cliente adopta esta versión. */
      servidor: { version: number; datos: unknown; eliminado: boolean };
    }
  | { id: string; estado: 'rechazada'; motivo: string };

/** Quién envía la operación (de la sesión; los permisos se leen de la base en cada petición). */
export interface ActorSync {
  usuarioId: string;
  dispositivoId: string;
  permisos: ReadonlySet<string>;
}

/**
 * Un módulo puede reemplazar el almacén genérico con su propia lógica (tablas tipadas, sin
 * datos sensibles en el jsonb genérico). Debe verificar los permisos del actor.
 */
export interface ManejadorSync {
  aplicar(db: pg.ClientBase, op: OpSync, actor: ActorSync): Promise<ResultadoOp>;
}

/** Cambio que /sync/pull entrega. Con destinatario, solo a ese usuario. */
export interface CambioSync {
  modulo: string;
  entidad: string;
  entidadId: string;
  operacion: 'upsert' | 'delete';
  version: number;
  /** Solo datos que el destinatario puede ver; nada sensible que no necesite. */
  datos: Record<string, unknown> | null;
  destinatario: string | null;
}

export async function publicarCambio(db: pg.ClientBase, c: CambioSync): Promise<void> {
  await db.query(
    `INSERT INTO sync_cambios (modulo, entidad, entidad_id, operacion, version, datos, destinatario)
     VALUES ($1, $2, $3, $4, $5, $6, $7)`,
    [c.modulo, c.entidad, c.entidadId, c.operacion, c.version, c.datos, c.destinatario],
  );
}
