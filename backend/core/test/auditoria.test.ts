import type { FastifyInstance } from 'fastify';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { derivarPassword, nombreBdTenant, poolAdmin } from '../src/db/tenants.js';
import { appPrueba, auth, cfg, crearTenantPrueba, login, type TenantPrueba } from './ayudas.js';

interface FilaAuditoria {
  id: string;
  usuario_id: string | null;
  dispositivo_id: string | null;
  accion: string;
  entidad: string;
  entidad_id: string | null;
  diff: { campos?: string[] };
}

describe('auditoría', () => {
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

  async function auditoria(): Promise<FilaAuditoria[]> {
    const pool = poolAdmin(cfg(), nombreBdTenant(t.slug), 1);
    const r = await pool.query<FilaAuditoria>('SELECT * FROM auditoria ORDER BY id');
    await pool.end();
    return r.rows;
  }

  it('cada cambio genera su fila, con actor y sin valores sensibles', async () => {
    const s = await login(app, t.slug);
    const antes = (await auditoria()).length;

    const crear = await app.inject({
      method: 'POST',
      url: '/usuarios',
      headers: auth(s),
      payload: { usuario: 'analista1', nombre: 'Ana Lista', rol: 'analista', contrasena: 'contrasena-analista' },
    });
    const nuevoId = crear.json<{ id: string }>().id;
    const otro = await login(app, t.slug, 'analista1', 'contrasena-analista');
    await app.inject({ method: 'POST', url: `/dispositivos/${otro.dispositivoId}/revocar`, headers: auth(s) });

    const filas = (await auditoria()).slice(antes);
    const insercion = filas.find((f) => f.accion === 'insert' && f.entidad === 'usuarios' && f.entidad_id === nuevoId);
    expect(insercion).toBeDefined();
    expect(insercion!.usuario_id).toBe(t.jefeId);
    expect(insercion!.dispositivo_id).toBe(s.dispositivoId);
    expect(insercion!.diff.campos).toContain('password_hash');

    const revocacion = filas.find(
      (f) => f.accion === 'update' && f.entidad === 'dispositivos' && f.entidad_id === otro.dispositivoId,
    );
    expect(revocacion?.diff.campos).toEqual(['revocado', 'revocado_en', 'revocado_por']);
    expect(filas.some((f) => f.accion === 'update' && f.entidad === 'refresh_tokens')).toBe(true);
    expect(filas.some((f) => f.accion === 'auth.login')).toBe(true);

    // Ningún valor en claro: ni el nombre, ni el hash, ni la contraseña.
    const texto = JSON.stringify(filas);
    expect(texto).not.toContain('Ana Lista');
    expect(texto).not.toContain('contrasena-analista');
    expect(texto).not.toContain('$argon2id$');
  });

  it('es append-only incluso para el superusuario y para el rol del cliente', async () => {
    const admin = poolAdmin(cfg(), nombreBdTenant(t.slug), 1);
    await expect(admin.query('UPDATE auditoria SET accion = accion')).rejects.toThrow(/append-only/);
    await expect(admin.query('DELETE FROM auditoria')).rejects.toThrow(/append-only/);
    await expect(admin.query('TRUNCATE auditoria')).rejects.toThrow(/append-only/);
    await admin.end();

    const rol = nombreBdTenant(t.slug);
    const c = cfg();
    const cliente = new pg.Client({
      host: c.PG_HOST,
      port: c.PG_PORT,
      user: rol,
      password: derivarPassword(c, rol),
      database: rol,
    });
    await cliente.connect();
    await expect(cliente.query('DELETE FROM auditoria')).rejects.toThrow(/permission denied|permiso denegado/i);
    await expect(cliente.query('UPDATE schema_migraciones SET checksum = checksum')).rejects.toThrow(
      /permission denied|permiso denegado/i,
    );
    await cliente.end();
  });

  it('GET /auditoria exige permiso y pagina por id', async () => {
    const s = await login(app, t.slug);
    const r = await app.inject({ method: 'GET', url: '/auditoria?desde=0&limite=2', headers: auth(s) });
    expect(r.statusCode).toBe(200);
    expect(r.json<{ registros: unknown[] }>().registros).toHaveLength(2);
  });
});
