import type { FastifyInstance } from 'fastify';
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { resolverModulos } from '../src/cli/crear-cliente.js';
import { nombreBdTenant, poolAdmin } from '../src/db/tenants.js';
import type { ModuloCatalogo } from '../src/modules/tipos.js';
import { listarVencidos } from '../src/retencion/listar.js';
import { appPrueba, auth, cfg, crearTenantPrueba, login, type TenantPrueba } from './ayudas.js';
import * as notas from './fixtures/modulo_prueba/index.js';

const soloOnline: ModuloCatalogo = { ...notas.catalogo, id: 'online', paquete: 'online', offline: false, permisos: [] };

describe('módulos de backend, sync y retención', () => {
  let conModulo: TenantPrueba;
  let sinModulo: TenantPrueba;
  let app: FastifyInstance;

  beforeAll(async () => {
    conModulo = await crearTenantPrueba(undefined, [notas.catalogo, soloOnline], { fuentesExtra: [notas.migraciones] });
    sinModulo = await crearTenantPrueba();
    app = await appPrueba({ modulos: { notas: notas.modulo } });
  });
  afterAll(async () => {
    await app.close();
    await conModulo.eliminar();
    await sinModulo.eliminar();
  });

  it('el módulo registra sus rutas, permisos y tablas auditadas', async () => {
    const s = await login(app, conModulo.slug);
    const me = await app.inject({ method: 'GET', url: '/me', headers: auth(s) });
    expect(me.json<{ permisos: string[]; modulos: string[] }>().permisos).toContain('notas.crear');
    expect(me.json<{ modulos: string[] }>().modulos).toEqual(['notas', 'online']);

    const crear = await app.inject({ method: 'POST', url: '/m/notas/notas', headers: auth(s), payload: { texto: 'hola' } });
    expect(crear.statusCode).toBe(201);
    const id = crear.json<{ id: string }>().id;

    const pool = poolAdmin(cfg(), nombreBdTenant(conModulo.slug), 1);
    const a = await pool.query("SELECT 1 FROM auditoria WHERE entidad = 'prueba_notas' AND accion = 'insert' AND entidad_id = $1", [id]);
    await pool.end();
    expect(a.rowCount).toBe(1);
  });

  it('un cliente sin el módulo no puede usar sus rutas', async () => {
    const s = await login(app, sinModulo.slug);
    const r = await app.inject({ method: 'GET', url: '/m/notas/notas', headers: auth(s) });
    expect(r.statusCode).toBe(404);
  });

  it('sync push: aplica, es idempotente y el servidor gana en conflictos', async () => {
    const s = await login(app, conModulo.slug);
    const push = (ops: unknown[]) => app.inject({ method: 'POST', url: '/sync/push', headers: auth(s), payload: { ops } });

    const op1 = { id: uuidv7(), modulo: 'notas', entidad: 'nota', entidad_id: 'n1', operacion: 'upsert', version_base: null, datos: { t: 'a' } };
    const r1 = await push([op1]);
    expect(r1.json<{ resultados: unknown[] }>().resultados).toEqual([{ id: op1.id, estado: 'aplicada', version: 1 }]);

    // Reenviar la misma operación (mismo UUIDv7) no la aplica dos veces.
    const r1b = await push([op1]);
    expect(r1b.json<{ resultados: unknown[] }>().resultados).toEqual([{ id: op1.id, estado: 'aplicada', version: 1 }]);

    const op2 = { ...op1, id: uuidv7(), version_base: 1, datos: { t: 'b' } };
    expect((await push([op2])).json<{ resultados: { version: number }[] }>().resultados[0]!.version).toBe(2);

    // Un cliente desactualizado (base 1) recibe la versión del servidor.
    const viejo = { ...op1, id: uuidv7(), version_base: 1, datos: { t: 'c' } };
    const conflicto = (await push([viejo])).json<{ resultados: unknown[] }>().resultados[0];
    expect(conflicto).toEqual({ id: viejo.id, estado: 'conflicto', servidor: { version: 2, datos: { t: 'b' }, eliminado: false } });

    const online = { ...op1, id: uuidv7(), modulo: 'online' };
    expect((await push([online])).json<{ resultados: unknown[] }>().resultados[0]).toEqual({
      id: online.id,
      estado: 'rechazada',
      motivo: 'modulo_no_sincroniza',
    });

    const noV7 = { ...op1, id: '9b2f7c8e-1d2a-4c3b-8e4f-5a6b7c8d9e0f' };
    expect((await push([noV7])).statusCode).toBe(400);
  });

  it('sync pull entrega cambios desde el cursor', async () => {
    const s = await login(app, conModulo.slug);
    const todo = await app.inject({ method: 'GET', url: '/sync/pull?cursor=0', headers: auth(s) });
    const b = todo.json<{ cambios: { version: number; modulo: string }[]; cursor: number; hay_mas: boolean }>();
    expect(b.cambios.map((c) => c.version)).toEqual([1, 2]);
    expect(b.hay_mas).toBe(false);
    const despues = await app.inject({ method: 'GET', url: `/sync/pull?cursor=${b.cursor}`, headers: auth(s) });
    expect(despues.json<{ cambios: unknown[] }>().cambios).toHaveLength(0);
  });

  it('la tarea de retención lista (sin borrar) registros con más de 5 años sin interacción', async () => {
    const pool = poolAdmin(cfg(), nombreBdTenant(conModulo.slug), 1);
    await pool.query(
      "INSERT INTO prueba_notas (texto, creado_por, ultima_interaccion) VALUES ('vieja', $1, now() - interval '6 years')",
      [conModulo.jefeId],
    );
    const r = await listarVencidos(cfg());
    expect(r).toContainEqual({ tenant: conModulo.slug, tabla: 'prueba_notas', registros: 1 });
    const sigue = await pool.query("SELECT 1 FROM prueba_notas WHERE texto = 'vieja'");
    await pool.end();
    expect(sigue.rowCount).toBe(1);
  });

  it('crear-cliente valida módulos desconocidos y dependencias', () => {
    const revision: ModuloCatalogo = { ...notas.catalogo, id: 'revision', dependsOn: ['notas'] };
    expect(() => resolverModulos('x', ['revision'], [notas.catalogo, revision], {})).toThrow(/depende de: notas/);
    expect(() => resolverModulos('x', ['nada'], [notas.catalogo], {})).toThrow(/desconocidos/);
    expect(resolverModulos('x', undefined, [notas.catalogo], { x: ['notas'] }).map((m) => m.id)).toEqual(['notas']);
  });
});
