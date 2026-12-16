import type { FastifyInstance, preHandlerHookHandler } from 'fastify';
import { z } from 'zod';
import { hashPassword, validarFortaleza } from '../auth/passwords.js';
import { conTransaccion, exigirPermiso } from '../auth/sesion.js';
import { auditarEvento } from '../auditoria/lecturas.js';
import type { Tenants } from '../db/tenants.js';
import type { ResolverConfig } from './config.js';
import { ErrorApi, noEncontrado, solicitudInvalida } from '../http/errores.js';
import { parsear } from '../http/validar.js';

const esquemaNuevoUsuario = z.object({
  usuario: z.string().regex(/^[a-z0-9._-]{3,50}$/i),
  nombre: z.string().min(1).max(120),
  rol: z.enum(['jefe', 'supervisor', 'analista', 'cobrador']),
  contrasena: z.string().min(1).max(256),
});

const esquemaId = z.object({ id: z.uuid() });
const esquemaAuditoria = z.object({
  desde: z.coerce.number().int().nonnegative().default(0),
  limite: z.coerce.number().int().min(1).max(500).default(100),
});

/** Rutas del núcleo: sesión actual, usuarios, dispositivos, auditoría. */
export function rutasCuenta(
  app: FastifyInstance,
  autenticar: preHandlerHookHandler,
  tenants: Tenants,
  config: ResolverConfig,
): void {
  const con = (permiso: string): preHandlerHookHandler[] => [autenticar, exigirPermiso(permiso)];

  app.get('/me', { preHandler: [autenticar] }, async (req) => {
    const s = req.sesion!;
    const u = await s.pool.query<{ id: string; usuario: string; nombre: string; rol: string }>(
      'SELECT id, usuario, nombre, rol FROM usuarios WHERE id = $1',
      [s.usuarioId],
    );
    const info = await tenants.info(s.tenant);
    return {
      usuario: u.rows[0],
      tenant: s.tenant,
      dispositivo_id: s.dispositivoId,
      permisos: [...s.permisos].sort(),
      modulos: info?.modulos ?? [],
      // Config efectiva de cada módulo (la editada o la semilla del yaml, ADR-022) y moneda del
      // cliente: la app la guarda cifrada para trabajar offline. No contiene secretos.
      config_modulos: info ? await config.todas(s.pool, info) : {},
      moneda: info?.moneda ?? null,
    };
  });

  app.post('/auth/logout', { preHandler: [autenticar] }, async (req) => {
    await conTransaccion(req, async (db) => {
      await db.query(
        'UPDATE refresh_tokens SET revocado_en = now() WHERE dispositivo_id = $1 AND revocado_en IS NULL',
        [req.sesion!.dispositivoId],
      );
      await auditarEvento(db, {
        accion: 'auth.logout',
        entidad: 'dispositivos',
        entidadId: req.sesion!.dispositivoId,
        usuarioId: req.sesion!.usuarioId,
        dispositivoId: req.sesion!.dispositivoId,
      });
    });
    return { ok: true };
  });

  app.get('/usuarios', { preHandler: con('usuarios.ver') }, async (req) => {
    const r = await req.sesion!.pool.query(
      'SELECT id, usuario, nombre, rol, activo, creado FROM usuarios ORDER BY usuario',
    );
    return { usuarios: r.rows };
  });

  app.post('/usuarios', { preHandler: con('usuarios.crear') }, async (req, reply) => {
    const b = parsear(esquemaNuevoUsuario, req.body);
    const debil = validarFortaleza(b.contrasena);
    if (debil) throw solicitudInvalida(debil);
    const hash = await hashPassword(b.contrasena);
    const id = await conTransaccion(req, async (db) => {
      const existe = await db.query('SELECT 1 FROM usuarios WHERE usuario = $1', [b.usuario.toLowerCase()]);
      if (existe.rowCount) throw new ErrorApi(409, 'usuario_existe');
      const r = await db.query<{ id: string }>(
        'INSERT INTO usuarios (usuario, nombre, rol, password_hash) VALUES ($1, $2, $3, $4) RETURNING id',
        [b.usuario.toLowerCase(), b.nombre, b.rol, hash],
      );
      return r.rows[0]!.id;
    });
    reply.code(201);
    return { id };
  });

  app.get('/dispositivos', { preHandler: con('dispositivos.ver') }, async (req) => {
    const r = await req.sesion!.pool.query(
      `SELECT d.id, d.usuario_id, u.usuario, d.nombre, d.plataforma, d.revocado, d.revocado_en, d.creado, d.ultimo_uso
         FROM dispositivos d JOIN usuarios u ON u.id = d.usuario_id
        ORDER BY d.ultimo_uso DESC`,
    );
    return { dispositivos: r.rows };
  });

  /** Revoca un dispositivo: invalida sus refresh tokens y, desde ya, sus access tokens. */
  app.post('/dispositivos/:id/revocar', { preHandler: con('dispositivos.revocar') }, async (req) => {
    const { id } = parsear(esquemaId, req.params);
    await conTransaccion(req, async (db) => {
      const r = await db.query(
        `UPDATE dispositivos SET revocado = true, revocado_en = now(), revocado_por = $2
          WHERE id = $1 AND NOT revocado`,
        [id, req.sesion!.usuarioId],
      );
      if (r.rowCount === 0) {
        const existe = await db.query('SELECT 1 FROM dispositivos WHERE id = $1', [id]);
        if (!existe.rowCount) throw noEncontrado();
      }
      await db.query('UPDATE refresh_tokens SET revocado_en = now() WHERE dispositivo_id = $1 AND revocado_en IS NULL', [
        id,
      ]);
    });
    return { ok: true };
  });

  app.get('/auditoria', { preHandler: con('auditoria.ver') }, async (req) => {
    const q = parsear(esquemaAuditoria, req.query);
    const r = await req.sesion!.pool.query(
      `SELECT id, fecha, usuario_id, dispositivo_id, accion, entidad, entidad_id, diff
         FROM auditoria WHERE id > $1 ORDER BY id LIMIT $2`,
      [q.desde, q.limite],
    );
    return { registros: r.rows };
  });
}
