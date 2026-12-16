import multipart from '@fastify/multipart';
import rateLimit from '@fastify/rate-limit';
import Fastify, { type FastifyError, type FastifyInstance, type FastifyRequest } from 'fastify';
import { rutasArchivos } from './archivos/rutas.js';
import { crearServicioArchivos } from './archivos/servicio.js';
import { auditarLectura } from './auditoria/lecturas.js';
import { PasswordAuthProvider, type AuthProvider } from './auth/provider.js';
import { rutasAuth } from './auth/rutas.js';
import { conTransaccion, crearAutenticador, exigirPermiso } from './auth/sesion.js';
import { Tokens } from './auth/tokens.js';
import type { Config } from './config.js';
import { ContratoNoDisponible, ErrorContrato, type ContratosBackend, type NombreContrato } from './contracts/index.js';
import { crearCifradorCampos, type CifradorCampos } from './cripto/campos.js';
import { slugDeTx, Tenants } from './db/tenants.js';
import { ErrorApi } from './http/errores.js';
import type { ModuleContext, ModuloBackend, ModuloCatalogo } from './modules/tipos.js';
import { crearResolverConfig, rutasConfig } from './rutas/config.js';
import { rutasCuenta } from './rutas/cuenta.js';
import { rutasSync } from './sync/rutas.js';
import { publicarCambio, type ManejadorSync } from './sync/tipos.js';

export interface OpcionesApp {
  cfg: Config;
  /** Módulos de backend habilitados en este servidor (modules.generated.ts). */
  modulos?: Record<string, ModuloBackend>;
  /** Metadatos de los módulos (modules.generated.ts): contratos que proveen y requieren. */
  catalogo?: ModuloCatalogo[];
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
    if (err instanceof ErrorApi || err instanceof ErrorContrato) {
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
  const modulos = o.modulos ?? {};
  const resolverConfig = crearResolverConfig(modulos);
  rutasCuenta(app, autenticar, tenants, resolverConfig);
  rutasConfig(app, autenticar, tenants, modulos, resolverConfig);
  rutasArchivos(app, autenticar, cfg);
  rutasSync(app, autenticar, tenants, manejadoresSync);

  // Contratos de backend (ADR-015): se validan al arrancar, nunca fallan en una petición.
  const catalogo = new Map((o.catalogo ?? []).map((m) => [m.id, m]));
  const contratos = new Map<NombreContrato, { modulo: string; impl: unknown }>();
  const proveedorDe = new Map<string, string>();
  for (const id of Object.keys(modulos)) {
    for (const c of catalogo.get(id)?.proveeBackend ?? []) proveedorDe.set(c, id);
  }
  const faltan = Object.keys(modulos).flatMap((id) =>
    (catalogo.get(id)?.requiereBackend ?? []).filter((c) => !proveedorDe.has(c)).map((c) => `"${id}" requiere ${c}`),
  );
  if (faltan.length) {
    throw new Error(`Contratos de backend sin proveedor: ${faltan.join('; ')}. Regenera con tools/build_client.`);
  }

  const cifradores = new Map<string, CifradorCampos>();
  const archivos = crearServicioArchivos(cfg.DATA_DIR);
  for (const [id, modulo] of Object.entries(modulos)) {
    const meta = catalogo.get(id);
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
      configCliente: async (db) => {
        const info = await tenants.info(await slugDeTx(db));
        if (!info) throw new ErrorApi(404, 'cliente_no_encontrado');
        return { config: (await resolverConfig.de(db, info, id)).config, moneda: info.moneda };
      },
      campos: async (db) => {
        const slug = await slugDeTx(db);
        let c = cifradores.get(slug);
        if (!c) cifradores.set(slug, (c = crearCifradorCampos(cfg.CAMPOS_SECRET, slug)));
        return c;
      },
      archivos,
      publicarCambio,
      proveer: (nombre, impl) => {
        if (meta && !(meta.proveeBackend ?? []).includes(nombre)) {
          throw new Error(`El módulo "${id}" provee ${nombre} sin declararlo en provides.backend`);
        }
        contratos.set(nombre, { modulo: id, impl });
      },
      contrato: <K extends NombreContrato>(nombre: K): ContratosBackend[K] => {
        if (meta && !(meta.requiereBackend ?? []).includes(nombre)) {
          throw new ContratoNoDisponible(nombre, `el módulo "${id}" no lo declara en requires.backend`);
        }
        const r = contratos.get(nombre);
        if (!r) throw new ContratoNoDisponible(nombre, 'ningún módulo lo registró');
        return r.impl as ContratosBackend[K];
      },
    };
    await app.register(async (sub) => modulo.registerModule(sub, ctx), { prefix: `/m/${id}` });
  }

  await app.after();
  for (const [c, id] of proveedorDe) {
    if (contratos.get(c as NombreContrato)?.modulo !== id) {
      throw new Error(`El módulo "${id}" declara que provee ${c} pero no lo registró con ctx.proveer`);
    }
  }

  app.addHook('onClose', async () => tenants.cerrar());
  return { app, tenants };
}
