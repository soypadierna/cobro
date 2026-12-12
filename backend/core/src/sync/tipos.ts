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

/** Un módulo puede reemplazar el almacén genérico con su propia lógica. */
export interface ManejadorSync {
  aplicar(db: pg.ClientBase, op: OpSync): Promise<ResultadoOp>;
}
