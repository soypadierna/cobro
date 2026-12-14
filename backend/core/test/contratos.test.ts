import type { FastifyInstance } from 'fastify';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import type { Tx } from '../src/contracts/index.js';
import { bateriaClientesBackend } from '../src/contracts/testing/bateria_clientes.js';
import { bateriaSolicitudes } from '../src/contracts/testing/bateria_solicitudes.js';
import type { ModuloBackend, ModuloCatalogo } from '../src/modules/tipos.js';
import * as clientesMock from '../../../modules_mock/clientes_mock/backend/index.js';
import * as revisionMock from '../../../modules_mock/revision_mock/backend/index.js';
import { appPrueba, auth, cfg, crearTenantPrueba, login, type TenantPrueba } from './ayudas.js';
import { solicitudesEnMemoria } from './fixtures/solicitudes_memoria.js';

const sinTx = <T>(fn: (tx: Tx) => Promise<T>) => fn({} as Tx);

bateriaClientesBackend('clientes_mock', () => ({ impl: clientesMock.clientesMock, conTx: sinTx }), {
  cedulaNormal: '1000000001',
  cedulaEnMora: '1000000002',
  cedulaMaxFiadurias: '1000000003',
  cedulaInexistente: '9999999999',
  idInexistente: 'cli-999',
  maximoFiadurias: 3,
});

bateriaSolicitudes('referencia en memoria', async () => {
  const impl = solicitudesEnMemoria();
  return { impl, conTx: sinTx, crearEnviada: async (m) => impl.crearEnviada(m), idInexistente: '00000000-0000-7000-8000-000000000000' };
});

const base = { version: '0.1.0', offline: false, backend: true, permisos: [] as string[] };
const catClientes: ModuloCatalogo = { ...base, id: 'clientes', paquete: 'clientes_mock', dependsOn: [], permisos: ['clientes.ver'], proveeBackend: ['ClientesBackendContract'], requiereBackend: [] };
const catRevision: ModuloCatalogo = { ...base, id: 'revision', paquete: 'revision_mock', dependsOn: ['clientes'], permisos: ['revision.ver', 'revision.decidir'], proveeBackend: [], requiereBackend: ['SolicitudesContract'] };
const catSolicitud: ModuloCatalogo = { ...base, id: 'solicitud', paquete: 'solicitud_prueba', dependsOn: [], proveeBackend: ['SolicitudesContract'], requiereBackend: [] };

describe('registro de contratos de backend (ModuleContext)', () => {
  it('falla al arrancar si un contrato requerido no tiene proveedor', async () => {
    await expect(
      appPrueba({ modulos: { revision: revisionMock }, catalogo: [catRevision] }),
    ).rejects.toThrow(/sin proveedor: "revision" requiere SolicitudesContract/);
  });

  it('falla al arrancar si un módulo declara que provee y no registra', async () => {
    const vacio: ModuloBackend = { registerModule() {} };
    await expect(appPrueba({ modulos: { solicitud: vacio }, catalogo: [catSolicitud] })).rejects.toThrow(
      /declara que provee SolicitudesContract pero no lo registró/,
    );
  });

  it('un módulo no puede proveer ni consumir contratos que no declaró', async () => {
    const intruso: ModuloBackend = { registerModule: (_a, ctx) => ctx.proveer('SolicitudesContract', solicitudesEnMemoria()) };
    await expect(appPrueba({ modulos: { clientes: intruso }, catalogo: [catClientes] })).rejects.toThrow(
      /provee SolicitudesContract sin declararlo/,
    );
    let error: unknown;
    const curioso: ModuloBackend = {
      registerModule: (_a, ctx) => {
        try {
          ctx.contrato('ClientesBackendContract');
        } catch (e) {
          error = e;
        }
      },
    };
    const app = await appPrueba({ modulos: { solicitud: curioso }, catalogo: [{ ...catSolicitud, proveeBackend: [] }] });
    await app.close();
    expect(String(error)).toMatch(/no lo declara en requires.backend/);
  });
});

describe('revision_mock: POST /m/revision/simular', () => {
  let t: TenantPrueba;
  let app: FastifyInstance;
  const memoria = solicitudesEnMemoria();
  const solicitud: ModuloBackend = { registerModule: (_a, ctx) => ctx.proveer('SolicitudesContract', memoria) };
  const modulos = { clientes: clientesMock, revision: revisionMock, solicitud };
  const catalogo = [catClientes, catRevision, catSolicitud];

  beforeAll(async () => {
    t = await crearTenantPrueba(undefined, [
      { ...catClientes, backend: false },
      { ...catRevision, backend: false },
    ]);
    app = await appPrueba({ cfg: { ...cfg(), COBRO_ENTORNO: 'desarrollo' }, modulos, catalogo });
  });
  afterAll(async () => {
    await app.close();
    await t.eliminar();
  });

  const simular = async (payload: Record<string, unknown>) => {
    const s = await login(app, t.slug);
    return app.inject({ method: 'POST', url: '/m/revision/simular', headers: auth(s), payload });
  };

  it('aprueba un monto menor al solicitado', async () => {
    const id = memoria.crearEnviada(500_000n);
    const r = await simular({ solicitud_id: id, decision: 'aprobada', monto_aprobado: '300000' });
    expect(r.statusCode).toBe(200);
    expect(r.json()).toEqual({ estado: 'aprobada' });
    expect((await memoria.obtener({} as Tx, id)).montoAprobado).toBe(300_000n);
  });

  it('rechaza un monto mayor al solicitado (400) y una solicitud inexistente (404)', async () => {
    const id = memoria.crearEnviada(100_000n);
    const r = await simular({ solicitud_id: id, decision: 'aprobada', monto_aprobado: '100001' });
    expect(r.statusCode).toBe(400);
    expect(r.json()).toMatchObject({ codigo: 'decision_invalida' });
    const r2 = await simular({ solicitud_id: '00000000-0000-7000-8000-000000000000', decision: 'rechazada', motivo: 'x' });
    expect(r2.statusCode).toBe(404);
  });

  it('devuelve con motivo; una segunda decisión es transición inválida (409)', async () => {
    const id = memoria.crearEnviada(100_000n);
    expect((await simular({ solicitud_id: id, decision: 'devuelta', motivo: 'Foto borrosa' })).json()).toEqual({ estado: 'devuelta' });
    const r = await simular({ solicitud_id: id, decision: 'rechazada', motivo: 'x' });
    expect(r.statusCode).toBe(409);
  });

  it('en producción la ruta no existe', async () => {
    const prod = await appPrueba({ cfg: { ...cfg(), COBRO_ENTORNO: 'produccion' }, modulos, catalogo });
    const s = await login(prod, t.slug);
    const r = await prod.inject({ method: 'POST', url: '/m/revision/simular', headers: auth(s), payload: {} });
    await prod.close();
    expect(r.statusCode).toBe(404);
  });
});
