import { createHash, randomUUID } from 'node:crypto';
import { createReadStream, createWriteStream } from 'node:fs';
import { mkdir, rename, rm, stat } from 'node:fs/promises';
import { join, resolve, sep } from 'node:path';
import { Transform } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import type { FastifyInstance, preHandlerHookHandler } from 'fastify';
import { z } from 'zod';
import { conTransaccion, exigirPermiso } from '../auth/sesion.js';
import { auditarLectura } from '../auditoria/lecturas.js';
import type { Config } from '../config.js';
import { validarSlug } from '../db/tenants.js';
import { ErrorApi, noEncontrado, solicitudInvalida } from '../http/errores.js';
import { parsear } from '../http/validar.js';

const MIME_PERMITIDOS = new Set(['image/jpeg', 'image/png', 'image/webp', 'application/pdf']);
const esquemaId = z.object({ id: z.uuid() });

/** /data/tenants/{slug}/files — en el host es un disco cifrado con LUKS. */
export function dirArchivosTenant(cfg: Config, slug: string): string {
  return resolve(cfg.DATA_DIR, 'tenants', validarSlug(slug), 'files');
}

/** Resuelve una ruta relativa sin permitir salir de la carpeta del cliente. */
function rutaSegura(base: string, relativa: string): string {
  const abs = resolve(base, relativa);
  if (!abs.startsWith(base + sep)) throw new ErrorApi(500, 'ruta_invalida');
  return abs;
}

/**
 * Archivos: se suben y se entregan solo por la API, con sesión y permisos.
 * Se guarda el SHA-256. No existen URLs públicas.
 */
export function rutasArchivos(app: FastifyInstance, autenticar: preHandlerHookHandler, cfg: Config): void {
  app.post('/archivos', { preHandler: [autenticar, exigirPermiso('archivos.subir')] }, async (req, reply) => {
    const s = req.sesion!;
    const parte = await req.file({ limits: { fileSize: cfg.MAX_UPLOAD_BYTES, files: 1 } });
    if (!parte) throw solicitudInvalida('Falta el archivo');
    if (!MIME_PERMITIDOS.has(parte.mimetype)) {
      parte.file.resume();
      throw new ErrorApi(415, 'tipo_no_permitido');
    }

    const id = randomUUID();
    const ahora = new Date();
    const relativa = join(String(ahora.getUTCFullYear()), String(ahora.getUTCMonth() + 1).padStart(2, '0'), id);
    const base = dirArchivosTenant(cfg, s.tenant);
    const destino = rutaSegura(base, relativa);
    const temporal = `${destino}.subiendo`;
    await mkdir(resolve(destino, '..'), { recursive: true, mode: 0o700 });

    const hash = createHash('sha256');
    let tamano = 0;
    const medir = new Transform({
      transform(chunk: Buffer, _enc, cb) {
        hash.update(chunk);
        tamano += chunk.length;
        cb(null, chunk);
      },
    });
    try {
      await pipeline(parte.file, medir, createWriteStream(temporal, { mode: 0o600 }));
      if (parte.file.truncated) throw new ErrorApi(413, 'archivo_muy_grande');
      const sha256 = hash.digest('hex');
      await conTransaccion(req, async (db) => {
        await db.query(
          'INSERT INTO archivos (id, sha256, tamano, mime, ruta, creado_por) VALUES ($1, $2, $3, $4, $5, $6)',
          [id, sha256, tamano, parte.mimetype, relativa.split(sep).join('/'), s.usuarioId],
        );
        await rename(temporal, destino);
      });
      reply.code(201);
      return { id, sha256, tamano, mime: parte.mimetype };
    } catch (e) {
      await rm(temporal, { force: true });
      throw e;
    }
  });

  app.get('/archivos/:id', { preHandler: [autenticar, exigirPermiso('archivos.ver')] }, async (req, reply) => {
    const { id } = parsear(esquemaId, req.params);
    const s = req.sesion!;
    const fila = await conTransaccion(req, async (db) => {
      const r = await db.query<{ ruta: string; mime: string; sha256: string; tamano: string }>(
        'SELECT ruta, mime, sha256, tamano FROM archivos WHERE id = $1',
        [id],
      );
      if (!r.rows[0]) throw noEncontrado();
      await auditarLectura(db, { entidad: 'archivos', entidadId: id, accion: 'lectura.archivo' });
      return r.rows[0];
    });
    const abs = rutaSegura(dirArchivosTenant(cfg, s.tenant), fila.ruta);
    await stat(abs).catch(() => {
      throw noEncontrado();
    });
    reply
      .header('Content-Type', fila.mime)
      .header('Content-Length', fila.tamano)
      .header('Cache-Control', 'no-store')
      .header('Content-Disposition', 'attachment')
      .header('X-Content-SHA256', fila.sha256);
    return reply.send(createReadStream(abs));
  });
}
