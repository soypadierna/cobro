import { createHash } from 'node:crypto';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import type pg from 'pg';

/** Una carpeta de migraciones SQL versionadas de un módulo (o del core). */
export interface FuenteMigraciones {
  modulo: string;
  dir: string;
}

/** Raíz de /backend, tanto desde el código fuente como desde dist/. */
export function raizBackend(): string {
  let dir = dirname(fileURLToPath(import.meta.url));
  for (let i = 0; i < 8; i++) {
    if (existsSync(join(dir, 'core', 'migrations'))) return dir;
    dir = resolve(dir, '..');
  }
  throw new Error('No se encontró la raíz del backend (core/migrations)');
}

export function migracionesCore(tipo: 'control' | 'tenant'): FuenteMigraciones {
  return { modulo: 'core', dir: join(raizBackend(), 'core', 'migrations', tipo) };
}

export function migracionesModulo(moduloId: string): FuenteMigraciones {
  return { modulo: moduloId, dir: join(raizBackend(), 'modules', moduloId, 'migrations') };
}

/**
 * Aplica, en orden, las migraciones pendientes de cada fuente. Cada archivo corre en su
 * propia transacción. Una migración ya aplicada no puede cambiar (se verifica el checksum).
 * Devuelve la lista de migraciones aplicadas ("modulo/archivo").
 */
export async function aplicarMigraciones(
  client: pg.ClientBase,
  fuentes: FuenteMigraciones[],
): Promise<string[]> {
  await client.query(`
    CREATE TABLE IF NOT EXISTS schema_migraciones (
      modulo   text NOT NULL,
      version  text NOT NULL,
      checksum text NOT NULL,
      aplicado timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (modulo, version)
    )`);
  const aplicadas: string[] = [];
  for (const fuente of fuentes) {
    if (!existsSync(fuente.dir)) continue;
    const archivos = readdirSync(fuente.dir)
      .filter((f) => /^\d{3}_[a-z0-9_]+\.sql$/.test(f))
      .sort();
    const previas = await client.query<{ version: string; checksum: string }>(
      'SELECT version, checksum FROM schema_migraciones WHERE modulo = $1',
      [fuente.modulo],
    );
    const mapa = new Map(previas.rows.map((r) => [r.version, r.checksum]));
    for (const archivo of archivos) {
      const sql = readFileSync(join(fuente.dir, archivo), 'utf8');
      const checksum = createHash('sha256').update(sql).digest('hex');
      const previa = mapa.get(archivo);
      if (previa !== undefined) {
        if (previa !== checksum) {
          throw new Error(
            `La migración ${fuente.modulo}/${archivo} ya fue aplicada y su contenido cambió. Crea una nueva migración.`,
          );
        }
        continue;
      }
      await client.query('BEGIN');
      try {
        await client.query(sql);
        await client.query(
          'INSERT INTO schema_migraciones (modulo, version, checksum) VALUES ($1, $2, $3)',
          [fuente.modulo, archivo, checksum],
        );
        await client.query('COMMIT');
      } catch (e) {
        await client.query('ROLLBACK');
        throw new Error(`Falló la migración ${fuente.modulo}/${archivo}: ${(e as Error).message}`);
      }
      aplicadas.push(`${fuente.modulo}/${archivo}`);
    }
  }
  return aplicadas;
}
