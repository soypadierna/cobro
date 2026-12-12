import multipart from '@fastify/multipart';
import rateLimit from '@fastify/rate-limit';
import Fastify, { type FastifyError, type FastifyInstance, type FastifyRequest } from 'fastify';
import { rutasArchivos } from './archivos/rutas.js';
import { auditarLectura } from './auditoria/lecturas.js';
import { PasswordAuthProvider, type AuthProvider } from './auth/provider.js';
import { rutasAuth } from './auth/rutas.js';
import { conTransaccion, crearAutenticador, exigirPermiso } from './auth/sesion.js';
import { Tokens } from './auth/tokens.js';
import type { Config } from './config.js';
import { Tenants } from './db/tenants.js';
import { ErrorApi } from './http/errores.js';
import type { ModuleContext, ModuloBackend } from './modules/tipos.js';
import { rutasCuenta } from './rutas/cuenta.js';
import { rutasSync } from './sync/rutas.js';
import type { ManejadorSync } from './sync/tipos.js';

export interface OpcionesApp {
  cfg: Config;
  /** Módulos de backend habilitados en este servidor (modules.generated.ts). */
  modulos?: Record<string, ModuloBackend>;
  proveedores?: AuthProvider[];
  logger?: boolean;
}

export interface App {
  app: FastifyInstance;
  tenants: Tenants;
}

/** Ruta sin query string: nada sensible en los logs (regla 6). */
function rutaSinQuery(url: string): string {
  const i = url.indexOf('?');
  return i === -1 ? url : url.slice(0, i);
}

export async function construirApp(o: OpcionesApp): Promise<App> {
  const { cfg } = o;
  const app = Fastify({
    trustProxy: true,
    bodyLimit: 2 * 1024 * 1024,
    logger: o.logger === false ? false : {
      level: cfg.NODE_ENV === 'production' ? 'info' : 'debug',
      serializers: {
        req: (req) => ({ method: req.method, url: rutaSinQuery(req.url) }),
        res: (res) => ({ statusCode: res.statusCode }),
      },
    },
  });

  const tenants = new Tenants(cfg);
  const tokens = new Tokens(cfg);
  const autenticar = crearAutenticador(tokens, tenants);
  const manejadoresSync = new Map<string, ManejadorSync>();

  await app.register(rateLimit, { global: false });
  await app.register(multipart);

  app.setErrorHandler((err: FastifyError | ErrorApi, req, reply) => {
    if (err instanceof ErrorApi) {
      return reply.code(err.status).send({ codigo: err.codigo, mensaje: err.message });
    }
    const status = err.statusCode ?? 500;
    if (status === 429) return reply.code(429).send({ codigo: 'demasiados_intentos', mensaje: 'Intenta más tarde' });
    if (status >= 500) {
      req.log.error({ err: { message: err.message, code: err.code } }, 'error interno');
      return reply.code(500).send({ codigo: 'error_interno', mensaje: 'Error interno' });
    }
    return reply.code(status).send({ codigo: err.code ?? 'solicitud_invalida', mensaje: 'Solicitud inválida' });
  });

  app.addHook('onSend', async (_req, reply) => {
    reply.header('Cache-Control', reply.getHeader('Cache-Control') ?? 'no-store');
  });

  app.get('/health', async (_req, reply) => {
    try {
      await tenants.ping();
      return { estado: 'ok' };
    } catch {
      return reply.code(503).send({ estado: 'sin_base' });
    }
  });

  rutasAuth(app, { cfg, tenants, tokens, proveedores: o.proveedores ?? [new PasswordAuthProvider()] });
  rutasCuenta(app, autenticar, tenants);
  rutasArchivos(app, autenticar, cfg);
  rutasSync(app, autenticar, tenants, manejadoresSync);

  for (const [id, modulo] of Object.entries(o.modulos ?? {})) {
    // El módulo debe estar habilitado para el cliente del token, además del permiso.
    const exigirModulo = async (req: FastifyRequest): Promise<void> => {
      const info = await tenants.info(req.sesion!.tenant);
      if (!info?.modulos.includes(id)) throw new ErrorApi(404, 'modulo_no_habilitado');
    };
    const ctx: ModuleContext = {
      config: cfg,
      requierePermiso: (permiso) => [autenticar, exigirModulo, exigirPermiso(permiso)],
      conTransaccion,
      auditarLectura,
      registrarManejadorSync: (m, manejador) => manejadoresSync.set(m, manejador),
    };
    await app.register(async (sub) => modulo.registerModule(sub, ctx), { prefix: `/m/${id}` });
  }

  app.addHook('onClose', async () => tenants.cerrar());
  return { app, tenants };
}
