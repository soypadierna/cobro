import pg from 'pg';
import type { Config } from '../config.js';
import type { Tenants } from '../db/tenants.js';

export interface ConteoRetencion {
  tenant: string;
  tabla: string;
  registros: number;
}

/**
 * Lista (NO borra) cuántos registros de cada tabla con ultima_interaccion llevan más de
 * N años sin interacción. Solo conteos: nada sensible en los logs. La auditoría no se toca.
 */
export async function listarVencidos(tenants: Tenants, anios: number): Promise<ConteoRetencion[]> {
  const salida: ConteoRetencion[] = [];
  for (const slug of await tenants.slugs()) {
    // Con el rol del propio cliente (solo lectura de sus tablas): nunca con el migrador.
    const pool = await tenants.pool(slug);
    if (!pool) continue;
    const tablas = await pool.query<{ table_name: string }>(
      `SELECT c.table_name FROM information_schema.columns c
         JOIN information_schema.tables t USING (table_schema, table_name)
        WHERE c.table_schema = 'public' AND c.column_name = 'ultima_interaccion'
          AND t.table_type = 'BASE TABLE'
        ORDER BY 1`,
    );
    for (const { table_name } of tablas.rows) {
      const r = await pool.query<{ n: string }>(
        `SELECT count(*) AS n FROM ${pg.escapeIdentifier(table_name)}
          WHERE ultima_interaccion < now() - make_interval(years => $1)`,
        [anios],
      );
      const n = Number(r.rows[0]?.n ?? 0);
      if (n > 0) salida.push({ tenant: slug, tabla: table_name, registros: n });
    }
  }
  return salida;
}

const UN_DIA_MS = 24 * 60 * 60 * 1000;

/** Tarea programada diaria. Devuelve una función para detenerla. */
export function programarRetencion(
  cfg: Config,
  tenants: Tenants,
  log: { info(o: object, m: string): void; error(o: object, m: string): void },
): () => void {
  const correr = (): void => {
    listarVencidos(tenants, cfg.RETENCION_ANIOS)
      .then((r) => log.info({ vencidos: r }, 'retencion: registros sin interacción (solo listado)'))
      .catch((e: Error) => log.error({ err: e.message }, 'retencion: falló el listado'));
  };
  const inicial = setTimeout(correr, 60_000);
  const intervalo = setInterval(correr, UN_DIA_MS);
  inicial.unref();
  intervalo.unref();
  return () => {
    clearTimeout(inicial);
    clearInterval(intervalo);
  };
}
