import { randomUUID } from 'node:crypto';
import type { FastifyInstance } from 'fastify';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { poolAdmin, nombreBdTenant } from '../src/db/tenants.js';
import { appPrueba, auth, cfg, crearTenantPrueba, login, PASSWORD, type TenantPrueba } from './ayudas.js';

describe('auth: login, refresh, revocación', () => {
  let t: TenantPrueba;
  let app: FastifyInstance;

  beforeAll(async () => {
    t = await crearTenantPrueba();
    app = await appPrueba();
  });
  afterAll(async () => {
    await app.close();
    await t.eliminar();
  });

  const refrescar = (refresh: string) =>
    app.inject({ method: 'POST', url: '/auth/refresh', payload: { tenant: t.slug, refresh_token: refresh } });

  it('guarda la contraseña con argon2id', async () => {
    const pool = poolAdmin(cfg(), nombreBdTenant(t.slug), 1);
    const r = await pool.query<{ password_hash: string }>("SELECT password_hash FROM usuarios WHERE usuario = 'jefe'");
    await pool.end();
    expect(r.rows[0]!.password_hash.startsWith('$argon2id$')).toBe(true);
  });

  it('login correcto entrega access (15 min) y refresh; /me responde', async () => {
    const r = await app.inject({
      method: 'POST',
      url: '/auth/login',
      payload: {
        tenant: t.slug,
        credenciales: { usuario: 'JEFE', contrasena: PASSWORD },
        dispositivo: { id: randomUUID(), nombre: 'PC', plataforma: 'windows' },
      },
    });
    expect(r.statusCode).toBe(200);
    const b = r.json<{ access_token: string; refresh_token: string; expires_in: number }>();
    expect(b.expires_in).toBe(900);
    const payload = JSON.parse(Buffer.from(b.access_token.split('.')[1]!, 'base64url').toString());
    expect(payload.exp - payload.iat).toBe(900);
    const me = await app.inject({ method: 'GET', url: '/me', headers: auth(b.access_token) });
    expect(me.statusCode).toBe(200);
    expect(me.json<{ usuario: { rol: string }; permisos: string[] }>().permisos).toContain('dispositivos.revocar');
  });

  it('login incorrecto responde 401 genérico', async () => {
    for (const cred of [
      { usuario: 'jefe', contrasena: 'mala' },
      { usuario: 'noexiste', contrasena: PASSWORD },
    ]) {
      const r = await app.inject({
        method: 'POST',
        url: '/auth/login',
        payload: { tenant: t.slug, credenciales: cred, dispositivo: { id: randomUUID(), nombre: 'x', plataforma: 'test' } },
      });
      expect(r.statusCode).toBe(401);
      expect(r.json<{ codigo: string }>().codigo).toBe('credenciales_invalidas');
    }
  });

  it('sin token o con token basura: 401', async () => {
    expect((await app.inject({ method: 'GET', url: '/me' })).statusCode).toBe(401);
    expect((await app.inject({ method: 'GET', url: '/me', headers: auth('a.b.c') })).statusCode).toBe(401);
  });

  it('refresh rota el token; reutilizar uno usado revoca la familia', async () => {
    const s = await login(app, t.slug);
    const r1 = await refrescar(s.refresh);
    expect(r1.statusCode).toBe(200);
    const nuevo = r1.json<{ refresh_token: string; access_token: string }>();
    expect(nuevo.refresh_token).not.toBe(s.refresh);

    const reuso = await refrescar(s.refresh);
    expect(reuso.statusCode).toBe(401);
    // La familia completa quedó revocada: el token nuevo tampoco sirve.
    expect((await refrescar(nuevo.refresh_token)).statusCode).toBe(401);
  });

  it('el refresh token se guarda solo como hash', async () => {
    const s = await login(app, t.slug);
    const pool = poolAdmin(cfg(), nombreBdTenant(t.slug), 1);
    const r = await pool.query('SELECT 1 FROM refresh_tokens WHERE token_hash = $1', [s.refresh]);
    await pool.end();
    expect(r.rowCount).toBe(0);
  });

  it('revocar un dispositivo invalida access y refresh de inmediato', async () => {
    const jefe = await login(app, t.slug);
    const victima = await login(app, t.slug);
    const rev = await app.inject({
      method: 'POST',
      url: `/dispositivos/${victima.dispositivoId}/revocar`,
      headers: auth(jefe),
    });
    expect(rev.statusCode).toBe(200);

    const me = await app.inject({ method: 'GET', url: '/me', headers: auth(victima) });
    expect(me.statusCode).toBe(401);
    expect(me.json<{ codigo: string }>().codigo).toBe('dispositivo_revocado');

    const ref = await refrescar(victima.refresh);
    expect(ref.statusCode).toBe(401);
    expect(ref.json<{ codigo: string }>().codigo).toBe('dispositivo_revocado');

    // El mismo id de dispositivo no puede volver a iniciar sesión.
    await expect(login(app, t.slug, 'jefe', PASSWORD, victima.dispositivoId)).rejects.toThrow(/401/);
    // El dispositivo del jefe sigue funcionando.
    expect((await app.inject({ method: 'GET', url: '/me', headers: auth(jefe) })).statusCode).toBe(200);
  });

  it('logout revoca los refresh tokens del dispositivo', async () => {
    const s = await login(app, t.slug);
    expect((await app.inject({ method: 'POST', url: '/auth/logout', headers: auth(s) })).statusCode).toBe(200);
    expect((await refrescar(s.refresh)).statusCode).toBe(401);
  });

  it('los permisos se verifican en la API: un cobrador no lista usuarios', async () => {
    const jefe = await login(app, t.slug);
    await app.inject({
      method: 'POST',
      url: '/usuarios',
      headers: auth(jefe),
      payload: { usuario: 'cobrador1', nombre: 'Cobrador', rol: 'cobrador', contrasena: 'contrasena-cobrador' },
    });
    const c = await login(app, t.slug, 'cobrador1', 'contrasena-cobrador');
    const r = await app.inject({ method: 'GET', url: '/usuarios', headers: auth(c) });
    expect(r.statusCode).toBe(403);
    const rev = await app.inject({ method: 'POST', url: `/dispositivos/${jefe.dispositivoId}/revocar`, headers: auth(c) });
    expect(rev.statusCode).toBe(403);
  });

  it('rechaza contraseñas débiles al crear usuarios', async () => {
    const jefe = await login(app, t.slug);
    const r = await app.inject({
      method: 'POST',
      url: '/usuarios',
      headers: auth(jefe),
      payload: { usuario: 'debil', nombre: 'D', rol: 'analista', contrasena: 'corta' },
    });
    expect(r.statusCode).toBe(400);
  });

  it('limita los intentos de login por IP y cliente', async () => {
    const intentar = () =>
      app.inject({
        method: 'POST',
        url: '/auth/login',
        remoteAddress: '203.0.113.9',
        payload: {
          tenant: t.slug,
          credenciales: { usuario: 'jefe', contrasena: 'incorrecta' },
          dispositivo: { id: randomUUID(), nombre: 'x', plataforma: 'test' },
        },
      });
    const codigos: number[] = [];
    for (let i = 0; i < cfg().LOGIN_RATE_MAX + 1; i++) codigos.push((await intentar()).statusCode);
    expect(codigos.slice(0, -1).every((c) => c === 401)).toBe(true);
    expect(codigos.at(-1)).toBe(429);
  });
});
