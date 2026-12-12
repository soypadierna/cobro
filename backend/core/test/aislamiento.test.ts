import { randomUUID } from 'node:crypto';
import type { FastifyInstance } from 'fastify';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { Tokens } from '../src/auth/tokens.js';
import { derivarPassword, nombreBdTenant } from '../src/db/tenants.js';
import { appPrueba, auth, cfg, crearTenantPrueba, login, type TenantPrueba } from './ayudas.js';

describe('aislamiento entre clientes', () => {
  let a: TenantPrueba;
  let b: TenantPrueba;
  let app: FastifyInstance;

  beforeAll(async () => {
    a = await crearTenantPrueba();
    b = await crearTenantPrueba();
    app = await appPrueba();
  });
  afterAll(async () => {
    await app.close();
    await a.eliminar();
    await b.eliminar();
  });

  it('un token del cliente A solo ve y escribe datos de A', async () => {
    const sa = await login(app, a.slug);
    const crear = await app.inject({
      method: 'POST',
      url: '/usuarios',
      headers: auth(sa),
      payload: { usuario: 'solo.en.a', nombre: 'Solo A', rol: 'cobrador', contrasena: 'una-contrasena-larga' },
    });
    expect(crear.statusCode).toBe(201);

    const sb = await login(app, b.slug);
    const enB = await app.inject({ method: 'GET', url: '/usuarios', headers: auth(sb) });
    const usuariosB = enB.json<{ usuarios: { usuario: string; id: string }[] }>().usuarios;
    expect(usuariosB.map((u) => u.usuario)).toEqual(['jefe']);
    expect(usuariosB[0]!.id).toBe(b.jefeId);

    const enA = await app.inject({ method: 'GET', url: '/usuarios', headers: auth(sa) });
    expect(enA.json<{ usuarios: { usuario: string }[] }>().usuarios.map((u) => u.usuario)).toEqual(['jefe', 'solo.en.a']);
  });

  it('cambiar el tenant dentro del token invalida la firma', async () => {
    const sa = await login(app, a.slug);
    const [h, p, s] = sa.access.split('.');
    const payload = JSON.parse(Buffer.from(p!, 'base64url').toString());
    payload.tid = b.slug;
    const falso = `${h}.${Buffer.from(JSON.stringify(payload)).toString('base64url')}.${s}`;
    const r = await app.inject({ method: 'GET', url: '/usuarios', headers: auth(falso) });
    expect(r.statusCode).toBe(401);
  });

  it('un token firmado con tid=B pero con usuario/dispositivo de A es rechazado', async () => {
    const sa = await login(app, a.slug);
    const token = await new Tokens(cfg()).emitirAcceso({ sub: a.jefeId, tid: b.slug, did: sa.dispositivoId });
    const r = await app.inject({ method: 'GET', url: '/me', headers: auth(token) });
    expect(r.statusCode).toBe(401);
  });

  it('las credenciales de A no inician sesión en B', async () => {
    await app.inject({
      method: 'POST',
      url: '/usuarios',
      headers: auth(await login(app, a.slug)),
      payload: { usuario: 'exclusivo', nombre: 'X', rol: 'analista', contrasena: 'otra-contrasena-larga' },
    });
    const r = await app.inject({
      method: 'POST',
      url: '/auth/login',
      payload: {
        tenant: b.slug,
        credenciales: { usuario: 'exclusivo', contrasena: 'otra-contrasena-larga' },
        dispositivo: { id: randomUUID(), nombre: 'x', plataforma: 'test' },
      },
    });
    expect(r.statusCode).toBe(401);
  });

  it('el rol PostgreSQL de A no puede conectarse a la base de B', async () => {
    const c = cfg();
    const rolA = nombreBdTenant(a.slug);
    const cliente = new pg.Client({
      host: c.PG_HOST,
      port: c.PG_PORT,
      user: rolA,
      password: derivarPassword(c, rolA),
      database: nombreBdTenant(b.slug),
    });
    await expect(cliente.connect()).rejects.toThrow(/permission denied|permiso denegado/i);
    await cliente.end().catch(() => undefined);
  });
});
