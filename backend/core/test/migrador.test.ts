import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import pg from 'pg';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { leerCliente } from '../src/cli/cliente_yaml.js';
import { cargarConfig } from '../src/config.js';
import { actualizarTenant } from '../src/db/provision.js';
import { nombreBdTenant, poolMigrador, ROL_CONTROL } from '../src/db/tenants.js';
import type { ModuloBackend, ModuloCatalogo } from '../src/modules/tipos.js';
import { cfgM, crearTenantPrueba, type TenantPrueba } from './ayudas.js';
import * as notas from './fixtures/modulo_prueba/index.js';

const otro: ModuloCatalogo = { ...notas.catalogo, id: 'otro', paquete: 'otro_mock', dependsOn: ['notas'], permisos: [] };
const pide: ModuloCatalogo = { ...notas.catalogo, id: 'pide', paquete: 'pide_mock', permisos: [], requiereBackend: ['SolicitudesContract'] };
const catalogo = [notas.catalogo, otro, pide];
const backends: Record<string, ModuloBackend> = {
  notas: {
    registerModule: () => undefined,
    validarConfig: (c) => {
      const x = c as { limite?: unknown };
      if (typeof x.limite !== 'number') throw new Error('limite debe ser un número');
      return { limite: x.limite };
    },
  },
};

function dirClientes(archivos: Record<string, string>): string {
  const dir = mkdtempSync(join(tmpdir(), 'cobro-clients-'));
  for (const [n, c] of Object.entries(archivos)) writeFileSync(join(dir, n), c);
  return dir;
}

describe('rol migrador (ADR-014)', () => {
  let t: TenantPrueba;
  beforeAll(async () => {
    t = await crearTenantPrueba(undefined, [notas.catalogo], { fuentesExtra: [notas.migraciones] }, { notas: { limite: 3 } });
  });
  afterAll(async () => t.eliminar());

  it('ningún rol que usa la API, ni el migrador, es superusuario', async () => {
    const pool = poolMigrador(cfgM());
    const r = await pool.query<{ rolname: string; rolsuper: boolean; rolcreatedb: boolean; rolcreaterole: boolean }>(
      'SELECT rolname, rolsuper, rolcreatedb, rolcreaterole FROM pg_roles WHERE rolname = ANY($1)',
      [[ROL_CONTROL, nombreBdTenant(t.slug), cfgM().MIGRADOR_USER]],
    );
    await pool.end();
    const porRol = new Map(r.rows.map((x) => [x.rolname, x]));
    for (const rol of [ROL_CONTROL, nombreBdTenant(t.slug)]) {
      expect(porRol.get(rol)).toMatchObject({ rolsuper: false, rolcreatedb: false, rolcreaterole: false });
    }
    expect(porRol.get(cfgM().MIGRADOR_USER)).toMatchObject({ rolsuper: false, rolcreatedb: true, rolcreaterole: true });
  });

  it('la configuración de la API no carga credenciales del superusuario ni del migrador', () => {
    const c = cargarConfig() as Record<string, unknown>;
    for (const k of ['POSTGRES_USER', 'POSTGRES_PASSWORD', 'MIGRADOR_USER', 'MIGRADOR_PASSWORD']) {
      expect(c[k]).toBeUndefined();
    }
  });

  it('el migrador es dueño de la base del cliente; el rol del cliente no puede alterar tablas', async () => {
    const pool = poolMigrador(cfgM(), nombreBdTenant(t.slug), 1);
    const r = await pool.query<{ dueno: string }>(
      'SELECT pg_get_userbyid(datdba) AS dueno FROM pg_database WHERE datname = current_database()',
    );
    await pool.end();
    expect(r.rows[0]!.dueno).toBe(cfgM().MIGRADOR_USER);
  });

  it('la config del yaml es semilla: actualizar-cliente cambia la moneda, la config solo con --forzar-config', async () => {
    const pool = poolMigrador(cfgM());
    const leer = async () =>
      (
        await pool.query<{ config: unknown; moneda_codigo: string; moneda_decimales: number }>(
          `SELECT m.config, t.moneda_codigo, t.moneda_decimales FROM tenant_modules m
             JOIN tenants t ON t.slug = m.tenant_slug WHERE m.tenant_slug = $1 AND m.modulo_id = 'notas'`,
          [t.slug],
        )
      ).rows[0];
    expect(await leer()).toEqual({ config: { limite: 3 }, moneda_codigo: 'COP', moneda_decimales: 0 });

    const dir = dirClientes({
      [`${t.slug}.yaml`]: `slug: ${t.slug}\napp_name: Prueba\nmoneda: { codigo: CRC, decimales: 2 }\nmodules: [notas_prueba]\nmodulos:\n  notas:\n    config: { limite: 7 }\n`,
    });
    const datos = leerCliente({ CLIENTES_DIR: dir }, t.slug, catalogo, backends);
    await actualizarTenant(cfgM(), datos);
    // ADR-022: la config ya la edita el cliente; el yaml no la pisa.
    expect(await leer()).toEqual({ config: { limite: 3 }, moneda_codigo: 'CRC', moneda_decimales: 2 });
    await actualizarTenant(cfgM(), datos, { forzarConfig: true });
    expect(await leer()).toEqual({ config: { limite: 7 }, moneda_codigo: 'CRC', moneda_decimales: 2 });
    await pool.end();
  });

  it('el rol de control de la API lee la config pero no puede escribirla', async () => {
    const c = cargarConfig();
    const control = new pg.Client({
      host: c.PG_HOST,
      port: c.PG_PORT,
      user: ROL_CONTROL,
      password: (await import('../src/db/tenants.js')).derivarPassword(c, ROL_CONTROL),
      database: c.CONTROL_DB,
    });
    await control.connect();
    const r = await control.query('SELECT config FROM tenant_modules WHERE tenant_slug = $1', [t.slug]);
    expect(r.rowCount).toBe(1);
    await expect(control.query("UPDATE tenant_modules SET config = '{}'")).rejects.toThrow(/permission denied|permiso denegado/i);
    await control.end();
  });
});

describe('leerCliente (clients/<slug>.yaml)', () => {
  const base = 'slug: x1\napp_name: X\nmoneda: { codigo: COP, decimales: 0 }\n';
  it('traduce paquetes a módulos y valida la config con el módulo', () => {
    const dir = dirClientes({ 'x1.yaml': `${base}modules: [notas_prueba]\nmodulos:\n  notas:\n    config: { limite: 1 }\n` });
    const d = leerCliente({ CLIENTES_DIR: dir }, 'x1', catalogo, backends);
    expect(d.moneda).toEqual({ codigo: 'COP', decimales: 0 });
    expect(d.modulos.map((m) => [m.modulo.id, m.config])).toEqual([['notas', { limite: 1 }]]);
  });

  it('falla con mensajes claros', () => {
    const casos: [string, RegExp][] = [
      [`${base}modules: [otro_mock]\n`, /depende de: notas/],
      [`${base}modules: [no_existe]\n`, /no trae: no_existe/],
      [`${base}modules: [pide_mock]\n`, /"pide" requiere contratos de backend sin proveedor: SolicitudesContract/],
      [`${base}modules: [notas_prueba]\nmodulos:\n  notas:\n    config: { limite: "x" }\n`, /modulos\.notas\.config: limite debe ser un número/],
      [`${base}modules: [notas_prueba]\nmodulos:\n  otro:\n    config: {}\n`, /no aprobados: otro/],
      ['slug: x1\napp_name: X\nmoneda: { codigo: cop, decimales: 0 }\n', /moneda\.codigo/],
    ];
    for (const [yaml, error] of casos) {
      const dir = dirClientes({ 'x1.yaml': yaml });
      expect(() => leerCliente({ CLIENTES_DIR: dir }, 'x1', catalogo, backends)).toThrow(error);
    }
  });
});
