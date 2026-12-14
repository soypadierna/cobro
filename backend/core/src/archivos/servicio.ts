import { createHash } from 'node:crypto';
import { mkdir, readFile, rename, rm, writeFile } from 'node:fs/promises';
import { join, resolve, sep } from 'node:path';
import type pg from 'pg';
import { ErrorApi } from '../http/errores.js';
import { slugDeTx, validarSlug } from '../db/tenants.js';

/** /data/tenants/{slug}/files — en el host es un disco cifrado con LUKS. */
export function dirArchivos(dataDir: string, slug: string): string {
  return resolve(dataDir, 'tenants', validarSlug(slug), 'files');
}

/** Resuelve una ruta relativa sin permitir salir de la carpeta del cliente. */
export function rutaSegura(base: string, relativa: string): string {
  const abs = resolve(base, relativa);
  if (!abs.startsWith(base + sep)) throw new ErrorApi(500, 'ruta_invalida');
  return abs;
}

export interface ArchivoGuardado {
  id: string;
  sha256: string;
  tamano: number;
  /** false si ya existía con el mismo contenido (subida repetida: idempotente). */
  nuevo: boolean;
}

export interface ArchivoLeido {
  id: string;
  mime: string;
  sha256: string;
  tamano: number;
  creadoPor: string;
  contenido: Buffer;
}

/**
 * Almacén de archivos para los módulos (ctx.archivos). El id lo genera el cliente (UUIDv7):
 * subir dos veces el mismo id con el mismo contenido es idempotente; con otro contenido, 409.
 * Los módulos deciden quién puede leer cada archivo y auditan la lectura.
 */
export interface ServicioArchivos {
  guardar(db: pg.ClientBase, a: { id: string; mime: string; contenido: Buffer; creadoPor: string }): Promise<ArchivoGuardado>;
  leer(db: pg.ClientBase, id: string): Promise<ArchivoLeido | null>;
}

export function crearServicioArchivos(dataDir: string): ServicioArchivos {
  return {
    async guardar(db, a) {
      const sha256 = createHash('sha256').update(a.contenido).digest('hex');
      const previo = await db.query<{ sha256: string; tamano: string }>(
        'SELECT sha256, tamano FROM archivos WHERE id = $1 FOR UPDATE',
        [a.id],
      );
      if (previo.rows[0]) {
        if (previo.rows[0].sha256 !== sha256) throw new ErrorApi(409, 'archivo_distinto');
        return { id: a.id, sha256, tamano: Number(previo.rows[0].tamano), nuevo: false };
      }
      const slug = await slugDeTx(db);
      const ahora = new Date();
      const relativa = join(String(ahora.getUTCFullYear()), String(ahora.getUTCMonth() + 1).padStart(2, '0'), a.id);
      const destino = rutaSegura(dirArchivos(dataDir, slug), relativa);
      const temporal = `${destino}.subiendo`;
      await mkdir(resolve(destino, '..'), { recursive: true, mode: 0o700 });
      try {
        await writeFile(temporal, a.contenido, { mode: 0o600 });
        await db.query(
          'INSERT INTO archivos (id, sha256, tamano, mime, ruta, creado_por) VALUES ($1, $2, $3, $4, $5, $6)',
          [a.id, sha256, a.contenido.length, a.mime, relativa.split(sep).join('/'), a.creadoPor],
        );
        await rename(temporal, destino);
      } catch (e) {
        await rm(temporal, { force: true });
        throw e;
      }
      return { id: a.id, sha256, tamano: a.contenido.length, nuevo: true };
    },

    async leer(db, id) {
      const r = await db.query<{ ruta: string; mime: string; sha256: string; tamano: string; creado_por: string }>(
        'SELECT ruta, mime, sha256, tamano, creado_por FROM archivos WHERE id = $1',
        [id],
      );
      const f = r.rows[0];
      if (!f) return null;
      const slug = await slugDeTx(db);
      const contenido = await readFile(rutaSegura(dirArchivos(dataDir, slug), f.ruta));
      return { id, mime: f.mime, sha256: f.sha256, tamano: Number(f.tamano), creadoPor: f.creado_por, contenido };
    },
  };
}
