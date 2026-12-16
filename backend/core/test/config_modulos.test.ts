import type { FastifyInstance } from 'fastify';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { hashPassword } from '../src/auth/passwords.js';
import { actualizarTenant, insertarUsuario } from '../src/db/provision.js';
import { declararConfig } from '../src/modules/config_declarada.js';
import type { ModuloCatalogo } from '../src/modules/tipos.js';
import { z } from 'zod';
import * as clientesMock from '../../../modules_mock/clientes_mock/backend/index.js';
import * as solicitud from '../../modules/solicitud/index.js';
import { appPrueba, auth, cfg, cfgM, crearTenantPrueba, login, PASSWORD, poolTenant, type TenantPrueba } from './ayudas.js';

const CONFIG = {
  metodos: ['Efectivo', 'Transferencia'],
  metodo_por_defecto: 'Efectivo',
  identificaciones: { cedula: ['cedula_frente', 'cedula_reverso'], dimex: ['cedula_frente'] },
  documentos_opcionales: [],
  monto_minimo: 50_000,
  monto_maximo: 2_000_000,
  pais_documento: 'CR',
  pais_telefono: 'CR',
};

const base = { version: '0.1.0', dependsOn: [] as string[] };
const catClientes: ModuloCatalogo = { ...base, id: 'clientes', paquete: 'clientes_mock', offline: true, permisos: ['clientes.ver'], backend: false, proveeBackend: ['ClientesBackendContract'], requiereBackend: [] };
const catSolicitud: ModuloCatalogo = {
  ...base,
  id: 'solicitud',
  paquete: 'solicitud',
  offline: true,
  dependsOn: ['clientes'],
  permisos: ['solicitud.crear', 'solicitud.ver_propias', 'solicitud.ver_todas', 'solicitud.corregir'],
  backend: true,
  rutaBackend: 'backend/modules/solicitud',
  proveeBackend: ['SolicitudesContract'],
  requiereBackend: ['ClientesBackendContract'],
  rolesPorDefecto: { analista: ['solicitud.crear'] },
};
const catalogo = [catClientes, catSolicitud];
const modulos = { clientes: clientesMock, solicitud };

interface Campo {
  clave: string;
  control: string;
  editor: string;
  editable: boolean;
  valor: unknown;
  opciones?: string[];
}

describe('config declarativa por módulo (ADR-022)', () => {
  let t: TenantPrueba;
  let app: FastifyInstance;
  let jefe: string;
  let analista: string;

  beforeAll(async () => {
    t = await crearTenantPrueba(undefined, catalogo, undefined, { solicitud: CONFIG });
    await insertarUsuario(cfgM(), t.slug, { usuario: 'ana', nombre: 'ana', rol: 'analista', passwordHash: await hashPassword(PASSWORD) });
    app = await appPrueba({ modulos, catalogo });
    jefe = (await login(app, t.slug)).access;
    analista = (await login(app, t.slug, 'ana')).access;
  });
  afterAll(async () => {
    await app.close();
    await t.eliminar();
  });

  const leer = async (token: string, a = app) => {
    const r = await a.inject({ method: 'GET', url: '/config/modulos', headers: auth(token) });
    expect(r.statusCode).toBe(200);
    const m = r.json<{ modulos: { id: string; version: number; campos: Campo[] }[] }>().modulos.find((x) => x.id === 'solicitud')!;
    return { version: m.version, campo: (k: string) => m.campos.find((c) => c.clave === k)! };
  };
  const cambiar = (token: string, payload: object) =>
    app.inject({ method: 'PUT', url: '/config/modulos/solicitud', headers: auth(token), payload });
  const auditoria = async (accion: string) => {
    const pool = poolTenant(t.slug);
    const r = await pool.query<{ diff: { campos?: string[] }; usuario_id: string | null }>(
      "SELECT diff, usuario_id FROM auditoria WHERE accion = $1 AND entidad = 'config_modulos' ORDER BY id",
      [accion],
    );
    await pool.end();
    return r.rows;
  };

  it('declaración: cada campo con su tipo y sus metadatos, o no arranca', () => {
    const forma = z.object({ a: z.number(), b: z.string() });
    expect(() =>
      declararConfig(forma, { a: { etiqueta: 'A', descripcion: '', control: 'numero', editor: 'jefe' } } as never),
    ).toThrow(/sin metadatos \[b\]/);
    const d = declararConfig(z.object({ a: z.number() }), {
      a: { etiqueta: 'A', descripcion: '', control: 'numero', editor: 'jefe', defecto: 3 },
    });
    expect(d.validar({})).toEqual({ a: 3 });
    expect(() => d.validar({ a: 1, x: 1 })).toThrow();
    // Una clave retirada se ignora en lo guardado; las demás desconocidas siguen fallando.
    const r = declararConfig(z.object({ a: z.number() }), { a: { etiqueta: 'A', descripcion: '', control: 'numero', editor: 'jefe' } }, [], ['viejo']);
    expect(r.validar({ a: 1, viejo: ['x'] })).toEqual({ a: 1 });
    expect(() => r.validar({ a: 1, x: 1 })).toThrow();
  });

  it('GET /config/modulos: valores, metadatos y qué puede editar cada uno', async () => {
    const j = await leer(jefe);
    expect(j.version).toBe(0); // todavía la semilla del yaml
    const metodo = j.campo('metodo_por_defecto');
    expect(metodo).toMatchObject({ control: 'seleccion', editor: 'jefe', editable: true, valor: 'Efectivo' });
    expect(metodo.opciones).toEqual(['Efectivo', 'Transferencia']);
    expect(j.campo('monto_minimo')).toMatchObject({ control: 'moneda', editable: true });
    expect(j.campo('pais_documento')).toMatchObject({ editor: 'superadmin', editable: false });
    // Sin config.editar: lo ve (la app lo usa), pero nada es editable.
    const a = await leer(analista);
    expect(a.campo('metodo_por_defecto')).toMatchObject({ editable: false, valor: 'Efectivo' });
  });

  it('PUT: exige config.editar', async () => {
    const r = await cambiar(analista, { valores: { metodo_por_defecto: 'Transferencia' } });
    expect(r.statusCode).toBe(403);
  });

  it('PUT: cambia, sube la versión, se audita sin valores y la ven /me y el módulo', async () => {
    const r = await cambiar(jefe, { valores: { metodo_por_defecto: 'Transferencia', monto_maximo: 3_000_000 }, version: 0 });
    expect(r.statusCode).toBe(200);
    expect(r.json()).toMatchObject({ version: 1, config: { metodo_por_defecto: 'Transferencia', monto_maximo: 3_000_000 } });
    const filas = await auditoria('config.editar');
    expect(filas).toHaveLength(1);
    expect(filas[0]!.diff).toEqual({ campos: ['metodo_por_defecto', 'monto_maximo'] });
    expect(JSON.stringify(filas[0])).not.toContain('Transferencia');
    expect(filas[0]!.usuario_id).toBe(t.jefeId);

    const me = await app.inject({ method: 'GET', url: '/me', headers: auth(analista) });
    expect(me.json<{ config_modulos: { solicitud: typeof CONFIG } }>().config_modulos.solicitud.metodo_por_defecto).toBe('Transferencia');
    const modulo = await app.inject({ method: 'GET', url: '/m/solicitud/config', headers: auth(analista) });
    expect(modulo.json()).toMatchObject({ monto_maximo: 3_000_000, metodo_por_defecto: 'Transferencia' });
    expect((await leer(jefe)).version).toBe(1);
  });

  it('PUT: versión vieja → 409; campos de la plataforma → 403; sin cambios → nada', async () => {
    const viejo = await cambiar(jefe, { valores: { metodo_por_defecto: 'Efectivo' }, version: 0 });
    expect(viejo.statusCode).toBe(409);
    expect(viejo.json()).toMatchObject({ codigo: 'config_desactualizada' });

    const ajeno = await cambiar(jefe, { valores: { pais_documento: 'CO' } });
    expect(ajeno.statusCode).toBe(403);
    expect(ajeno.json()).toMatchObject({ codigo: 'campo_solo_superadmin' });

    // El mismo valor (con otro orden de claves) no es un cambio, aunque el campo sea de la plataforma.
    const igual = await cambiar(jefe, {
      valores: { identificaciones: { dimex: ['cedula_frente'], cedula: ['cedula_frente', 'cedula_reverso'] } },
    });
    expect(igual.statusCode).toBe(200);
    expect(igual.json()).toMatchObject({ version: 1 });
  });

  it('PUT: valida con el esquema del módulo; los errores no repiten valores', async () => {
    const fuera = await cambiar(jefe, { valores: { metodo_por_defecto: 'Cheque' } });
    expect(fuera.statusCode).toBe(400);
    expect(fuera.json()).toMatchObject({ codigo: 'config_invalida' });
    expect(fuera.body).not.toContain('Cheque');
    const rango = await cambiar(jefe, { valores: { monto_minimo: 9_000_000 } });
    expect(rango.statusCode).toBe(400);
    expect(rango.json<{ mensaje: string }>().mensaje).toMatch(/monto_minimo/);
    const tipo = await cambiar(jefe, { valores: { monto_minimo: 'mucho' } });
    expect(tipo.statusCode).toBe(400);
    expect(tipo.body).not.toContain('mucho');
    const desconocido = await cambiar(jefe, { valores: { tasa: 3 } });
    expect(desconocido.statusCode).toBe(400);
    expect(desconocido.json()).toMatchObject({ codigo: 'campo_desconocido' });
    // Quitar un método que es el por defecto: inválido; quitar el por defecto (opcional) primero, sí.
    expect((await cambiar(jefe, { valores: { metodos: ['Efectivo'] } })).statusCode).toBe(400);
    const sinDefecto = await cambiar(jefe, { valores: { metodo_por_defecto: null, metodos: ['Efectivo'] } });
    expect(sinDefecto.statusCode).toBe(200);
    expect(sinDefecto.json<{ config: Record<string, unknown> }>().config).not.toHaveProperty('metodo_por_defecto');
  });

  it('actualizar-cliente no pisa lo editado; --forzar-config vuelve al yaml y queda auditado', async () => {
    const datos = {
      slug: t.slug,
      nombre: `Prueba ${t.slug}`,
      moneda: { codigo: 'COP', decimales: 0 },
      modulos: catalogo.map((m) => ({ modulo: m, config: m.id === 'solicitud' ? { ...CONFIG, monto_maximo: 5_000_000 } : {} })),
    };
    await actualizarTenant(cfgM(), datos);
    const sin = await leer(jefe);
    expect(sin.campo('metodos').valor).toEqual(['Efectivo']);
    expect(sin.campo('monto_maximo').valor).toBe(3_000_000);

    await actualizarTenant(cfgM(), datos, { forzarConfig: true });
    expect(await auditoria('config.forzada')).toHaveLength(1);
    // Otra instancia (sin la caché de control de 30 s): vale el yaml.
    const nueva = await appPrueba({ cfg: cfg(), modulos, catalogo });
    try {
      const f = await leer(jefe, nueva);
      expect(f.version).toBe(0);
      expect(f.campo('monto_maximo').valor).toBe(5_000_000);
      expect(f.campo('metodo_por_defecto').valor).toBe('Efectivo');
    } finally {
      await nueva.close();
    }
  });
});
