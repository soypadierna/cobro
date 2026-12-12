import { randomBytes, randomUUID } from 'node:crypto';
import type { FastifyInstance } from 'fastify';
import { construirApp, type OpcionesApp } from '../src/app.js';
import { hashPassword } from '../src/auth/passwords.js';
import { cargarConfig, type Config } from '../src/config.js';
import { asegurarControl, crearTenant, eliminarTenantSoloPruebas, insertarUsuario } from '../src/db/provision.js';
import type { ModuloCatalogo } from '../src/modules/tipos.js';

export const PASSWORD = 'contrasena-de-prueba-123';

export function cfg(): Config {
  return cargarConfig();
}

export function slugPrueba(prefijo = 'p'): string {
  return `${prefijo}${randomBytes(4).toString('hex')}`;
}

export interface TenantPrueba {
  slug: string;
  jefeId: string;
  eliminar(): Promise<void>;
}

export async function crearTenantPrueba(
  slug = slugPrueba(),
  modulos: ModuloCatalogo[] = [],
  opciones: Parameters<typeof crearTenant>[2] = undefined,
): Promise<TenantPrueba> {
  const c = cfg();
  await asegurarControl(c);
  await crearTenant(c, { slug, nombre: `Prueba ${slug}`, modulos }, opciones);
  const jefeId = await insertarUsuario(c, slug, {
    usuario: 'jefe',
    nombre: 'Jefe Prueba',
    rol: 'jefe',
    passwordHash: await hashPassword(PASSWORD),
  });
  return { slug, jefeId, eliminar: () => eliminarTenantSoloPruebas(c, slug) };
}

export async function appPrueba(extra: Partial<OpcionesApp> = {}): Promise<FastifyInstance> {
  const { app } = await construirApp({ cfg: cfg(), logger: false, ...extra });
  await app.ready();
  return app;
}

export interface SesionPrueba {
  access: string;
  refresh: string;
  dispositivoId: string;
}

export async function login(
  app: FastifyInstance,
  tenant: string,
  usuario = 'jefe',
  contrasena = PASSWORD,
  dispositivoId: string = randomUUID(),
): Promise<SesionPrueba> {
  const r = await app.inject({
    method: 'POST',
    url: '/auth/login',
    remoteAddress: `10.0.${Math.floor(Math.random() * 250)}.${Math.floor(Math.random() * 250)}`,
    payload: {
      tenant,
      credenciales: { usuario, contrasena },
      dispositivo: { id: dispositivoId, nombre: 'Equipo de prueba', plataforma: 'test' },
    },
  });
  if (r.statusCode !== 200) throw new Error(`login falló: ${r.statusCode} ${r.body}`);
  const b = r.json<{ access_token: string; refresh_token: string }>();
  return { access: b.access_token, refresh: b.refresh_token, dispositivoId };
}

export const auth = (s: SesionPrueba | string): Record<string, string> => ({
  authorization: `Bearer ${typeof s === 'string' ? s : s.access}`,
});
