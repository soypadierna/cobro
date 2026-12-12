import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import type { Config } from '../config.js';
import type { Tenants } from '../db/tenants.js';
import { fijarActor, transaccion } from '../db/tx.js';
import { auditarEvento } from '../auditoria/lecturas.js';
import { ErrorApi, noAutenticado } from '../http/errores.js';
import { parsear } from '../http/validar.js';
import type { AuthProvider } from './provider.js';
import type { Tokens } from './tokens.js';

const esquemaDispositivo = z.object({
  id: z.uuid(),
  nombre: z.string().min(1).max(100),
  plataforma: z.enum(['android', 'windows', 'ios', 'macos', 'linux', 'test']),
});

const esquemaLogin = z.object({
  tenant: z.string().min(1).max(40),
  metodo: z.string().default('password'),
  credenciales: z.unknown(),
  dispositivo: esquemaDispositivo,
});

const esquemaRefresh = z.object({
  tenant: z.string().min(1).max(40),
  refresh_token: z.string().min(10).max(200),
});

export interface DepsAuth {
  cfg: Config;
  tenants: Tenants;
  tokens: Tokens;
  proveedores: AuthProvider[];
}

export function rutasAuth(app: FastifyInstance, deps: DepsAuth): void {
  const { tenants, tokens } = deps;
  const proveedores = new Map(deps.proveedores.map((p) => [p.metodo, p]));

  app.post(
    '/auth/login',
    {
      config: {
        rateLimit: {
          max: deps.cfg.LOGIN_RATE_MAX,
          timeWindow: deps.cfg.LOGIN_RATE_WINDOW,
          // Por IP y cliente: frena fuerza bruta sin bloquear a otros clientes del servidor.
          keyGenerator: (req) => {
            const b = req.body as { tenant?: unknown } | undefined;
            return `${req.ip}|${typeof b?.tenant === 'string' ? b.tenant : ''}`;
          },
        },
      },
    },
    async (req) => {
      const body = parsear(esquemaLogin, req.body);
      const proveedor = proveedores.get(body.metodo);
      if (!proveedor) throw new ErrorApi(400, 'metodo_no_soportado');
      const credenciales = proveedor.credenciales.safeParse(body.credenciales);
      if (!credenciales.success) throw new ErrorApi(400, 'solicitud_invalida', 'Credenciales incompletas');

      const pool = await tenants.pool(body.tenant);
      if (!pool) throw noAutenticado('credenciales_invalidas');

      const d = body.dispositivo;
      const resultado = await transaccion(pool, { usuarioId: null, dispositivoId: null }, async (db) => {
        const usuarioId = await proveedor.autenticar(db, credenciales.data);
        if (!usuarioId) {
          await auditarEvento(db, {
            accion: 'auth.login_fallido',
            entidad: 'usuarios',
            entidadId: null,
            usuarioId: null,
            dispositivoId: null,
          });
          return null;
        }
        await fijarActor(db, usuarioId, d.id);
        const previo = await db.query<{ revocado: boolean }>('SELECT revocado FROM dispositivos WHERE id = $1 FOR UPDATE', [
          d.id,
        ]);
        if (previo.rows[0]?.revocado) return 'revocado' as const;
        if (previo.rowCount) {
          await db.query(
            'UPDATE dispositivos SET usuario_id = $2, nombre = $3, plataforma = $4, ultimo_uso = now() WHERE id = $1',
            [d.id, usuarioId, d.nombre, d.plataforma],
          );
        } else {
          await db.query('INSERT INTO dispositivos (id, usuario_id, nombre, plataforma) VALUES ($1, $2, $3, $4)', [
            d.id,
            usuarioId,
            d.nombre,
            d.plataforma,
          ]);
        }
        await auditarEvento(db, {
          accion: 'auth.login',
          entidad: 'usuarios',
          entidadId: usuarioId,
          usuarioId,
          dispositivoId: d.id,
        });
        const refresh = await tokens.emitirRefresh(db, usuarioId, d.id);
        return { usuarioId, refresh };
      });

      if (resultado === null) throw noAutenticado('credenciales_invalidas');
      if (resultado === 'revocado') throw noAutenticado('dispositivo_revocado');
      const acceso = await tokens.emitirAcceso({ sub: resultado.usuarioId, tid: body.tenant, did: d.id });
      return {
        access_token: acceso,
        token_type: 'Bearer',
        expires_in: tokens.ttlAccesoSegundos,
        refresh_token: resultado.refresh,
      };
    },
  );

  app.post('/auth/refresh', async (req) => {
    const body = parsear(esquemaRefresh, req.body);
    const pool = await tenants.pool(body.tenant);
    if (!pool) throw noAutenticado('token_invalido');
    // La revocación por reutilización debe persistir: la transacción hace COMMIT siempre.
    const r = await transaccion(pool, { usuarioId: null, dispositivoId: null }, async (db) => {
      const rot = await tokens.rotarRefresh(db, body.refresh_token);
      if (rot.ok || rot.codigo === 'token_reutilizado') {
        await fijarActor(db, rot.usuarioId, rot.dispositivoId);
        await auditarEvento(db, {
          accion: rot.ok ? 'auth.refresh' : 'auth.refresh_reutilizado',
          entidad: 'dispositivos',
          entidadId: rot.dispositivoId,
          usuarioId: rot.usuarioId,
          dispositivoId: rot.dispositivoId,
        });
      }
      return rot;
    });
    if (!r.ok) throw noAutenticado(r.codigo === 'token_reutilizado' ? 'token_invalido' : r.codigo);
    const acceso = await tokens.emitirAcceso({ sub: r.usuarioId, tid: body.tenant, did: r.dispositivoId });
    return {
      access_token: acceso,
      token_type: 'Bearer',
      expires_in: tokens.ttlAccesoSegundos,
      refresh_token: r.refresh,
    };
  });
}
