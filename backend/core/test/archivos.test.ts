import { createHash } from 'node:crypto';
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import type { FastifyInstance } from 'fastify';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { nombreBdTenant, poolAdmin } from '../src/db/tenants.js';
import { appPrueba, auth, cfg, crearTenantPrueba, login, type TenantPrueba } from './ayudas.js';

function multipart(contenido: Buffer, mime: string): { payload: Buffer; headers: Record<string, string> } {
  const limite = '----cobroprueba';
  const payload = Buffer.concat([
    Buffer.from(`--${limite}\r\nContent-Disposition: form-data; name="archivo"; filename="x.bin"\r\nContent-Type: ${mime}\r\n\r\n`),
    contenido,
    Buffer.from(`\r\n--${limite}--\r\n`),
  ]);
  return { payload, headers: { 'content-type': `multipart/form-data; boundary=${limite}` } };
}

describe('archivos', () => {
  let t: TenantPrueba;
  let app: FastifyInstance;
  const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47]), Buffer.alloc(2048, 7)]);

  beforeAll(async () => {
    t = await crearTenantPrueba();
    app = await appPrueba();
  });
  afterAll(async () => {
    await app.close();
    await t.eliminar();
  });

  it('sube, guarda SHA-256 bajo /data/tenants/{slug}/files y entrega solo con sesión', async () => {
    const s = await login(app, t.slug);
    const m = multipart(png, 'image/png');
    const sub = await app.inject({ method: 'POST', url: '/archivos', headers: { ...auth(s), ...m.headers }, payload: m.payload });
    expect(sub.statusCode).toBe(201);
    const { id, sha256, tamano } = sub.json<{ id: string; sha256: string; tamano: number }>();
    expect(sha256).toBe(createHash('sha256').update(png).digest('hex'));
    expect(tamano).toBe(png.length);

    const pool = poolAdmin(cfg(), nombreBdTenant(t.slug), 1);
    const fila = await pool.query<{ ruta: string }>('SELECT ruta FROM archivos WHERE id = $1', [id]);
    expect(existsSync(join(cfg().DATA_DIR, 'tenants', t.slug, 'files', fila.rows[0]!.ruta))).toBe(true);

    expect((await app.inject({ method: 'GET', url: `/archivos/${id}` })).statusCode).toBe(401);

    const baj = await app.inject({ method: 'GET', url: `/archivos/${id}`, headers: auth(s) });
    expect(baj.statusCode).toBe(200);
    expect(baj.rawPayload.equals(png)).toBe(true);
    expect(baj.headers['cache-control']).toBe('no-store');

    const lectura = await pool.query("SELECT 1 FROM auditoria WHERE accion = 'lectura.archivo' AND entidad_id = $1", [id]);
    expect(lectura.rowCount).toBe(1);
    await pool.end();
  });

  it('rechaza tipos no permitidos', async () => {
    const s = await login(app, t.slug);
    const m = multipart(Buffer.from('<script>'), 'text/html');
    const r = await app.inject({ method: 'POST', url: '/archivos', headers: { ...auth(s), ...m.headers }, payload: m.payload });
    expect(r.statusCode).toBe(415);
  });

  it('un cobrador puede subir pero no ver archivos', async () => {
    const jefe = await login(app, t.slug);
    await app.inject({
      method: 'POST',
      url: '/usuarios',
      headers: auth(jefe),
      payload: { usuario: 'cob', nombre: 'C', rol: 'cobrador', contrasena: 'contrasena-cobrador' },
    });
    const c = await login(app, t.slug, 'cob', 'contrasena-cobrador');
    const m = multipart(png, 'image/png');
    const sub = await app.inject({ method: 'POST', url: '/archivos', headers: { ...auth(c), ...m.headers }, payload: m.payload });
    expect(sub.statusCode).toBe(201);
    const ver = await app.inject({ method: 'GET', url: `/archivos/${sub.json<{ id: string }>().id}`, headers: auth(c) });
    expect(ver.statusCode).toBe(403);
  });
});
