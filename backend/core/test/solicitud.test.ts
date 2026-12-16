import { createHash, randomUUID } from 'node:crypto';
import { createServer, type Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import type { FastifyInstance } from 'fastify';
import { v7 as uuidv7 } from 'uuid';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { hashPassword } from '../src/auth/passwords.js';
import { bateriaSolicitudes } from '../src/contracts/testing/bateria_solicitudes.js';
import { crearCifradorCampos } from '../src/cripto/campos.js';
import { fijarActor } from '../src/db/tx.js';
import { insertarUsuario } from '../src/db/provision.js';
import { Tenants } from '../src/db/tenants.js';
import type { ModuleContext, ModuloCatalogo } from '../src/modules/tipos.js';
import { publicarCambio } from '../src/sync/tipos.js';
import * as clientesMock from '../../../modules_mock/clientes_mock/backend/index.js';
import * as revisionMock from '../../../modules_mock/revision_mock/backend/index.js';
import * as solicitud from '../../modules/solicitud/index.js';
import { crearServicio } from '../../modules/solicitud/servicio.js';
import type { Envio } from '../../modules/solicitud/datos.js';
import { validarConfig } from '../../modules/solicitud/config.js';
import { tieneMetadatos } from '../../modules/solicitud/imagen.js';
import { appPrueba, auth, cfg, cfgM, crearTenantPrueba, login, PASSWORD, poolTenant, type TenantPrueba } from './ayudas.js';

const CONFIG = {
  metodos: ['Efectivo', 'Transferencia'],
  metodo_por_defecto: 'Efectivo',
  identificaciones: { cedula: ['cedula_frente', 'cedula_reverso'] },
  documentos_opcionales: ['comprobante_ingresos', 'recibo_servicio', 'foto_negocio', 'otro'],
  monto_minimo: 50_000,
  monto_maximo: 2_000_000,
  pais_documento: 'CO',
  pais_telefono: 'CO',
};
/** Costa Rica: cédula (frente y reverso) o DIMEX (solo el frente). */
const CONFIG_CR = {
  ...CONFIG,
  identificaciones: { cedula: ['cedula_frente', 'cedula_reverso'], dimex: ['cedula_frente'] },
  documentos_opcionales: [],
  pais_documento: 'CR',
  pais_telefono: 'CR',
};

const base = { version: '0.1.0', dependsOn: [] as string[] };
const catClientes: ModuloCatalogo = { ...base, id: 'clientes', paquete: 'clientes_mock', offline: true, permisos: ['clientes.ver'], backend: false, proveeBackend: ['ClientesBackendContract'], requiereBackend: [] };
const catRevision: ModuloCatalogo = { ...base, id: 'revision', paquete: 'revision_mock', offline: false, dependsOn: ['clientes'], permisos: ['revision.ver', 'revision.decidir'], backend: false, proveeBackend: [], requiereBackend: ['SolicitudesContract'] };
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
  rolesPorDefecto: {
    analista: ['solicitud.crear', 'solicitud.ver_propias', 'solicitud.corregir'],
    cobrador: ['solicitud.crear', 'solicitud.ver_propias', 'solicitud.corregir'],
    supervisor: ['solicitud.ver_todas'],
  },
};
const catalogo = [catClientes, catRevision, catSolicitud];
const modulos = { clientes: clientesMock, revision: revisionMock, solicitud };

/** JPEG mínimo (solo firma y segmentos; el servidor no decodifica). */
function jpeg(semilla: string, exif = false): Buffer {
  const app0 = Buffer.from([0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01, 0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00]);
  const datosExif = Buffer.concat([Buffer.from('Exif\0\0', 'latin1'), Buffer.alloc(20, 1)]);
  const app1 = Buffer.concat([Buffer.from([0xff, 0xe1]), Buffer.from([0, datosExif.length + 2]), datosExif]);
  const com = Buffer.from(semilla, 'latin1');
  const seg = Buffer.concat([Buffer.from([0xff, 0xfe, 0, com.length + 2]), com]);
  return Buffer.concat([Buffer.from([0xff, 0xd8]), app0, exif ? app1 : Buffer.alloc(0), seg, Buffer.from([0xff, 0xda, 0, 2, 0xff, 0xd9])]);
}
const sha = (b: Buffer) => createHash('sha256').update(b).digest('hex');

function multipart(contenido: Buffer): { payload: Buffer; headers: Record<string, string> } {
  const limite = `----cobro${randomUUID()}`;
  const payload = Buffer.concat([
    Buffer.from(`--${limite}\r\nContent-Disposition: form-data; name="archivo"; filename="doc.jpg"\r\nContent-Type: image/jpeg\r\n\r\n`),
    contenido,
    Buffer.from(`\r\n--${limite}--\r\n`),
  ]);
  return { payload, headers: { 'content-type': `multipart/form-data; boundary=${limite}` } };
}

describe('módulo solicitud', () => {
  let t: TenantPrueba;
  let otro: TenantPrueba;
  let cr: TenantPrueba;
  let app: FastifyInstance;
  let analista: string;
  let analista2: string;
  let supervisor: string;
  // Servicio `ocr` falso: POST /comparar responde lo que diga la prueba (null: no se pudo leer).
  let ocr: Server;
  let coincide: boolean | null = null;
  let comparaciones = 0;

  beforeAll(async () => {
    ocr = createServer((req, res) => {
      req.resume();
      req.on('end', () => {
        if (req.url !== '/comparar') return res.writeHead(404).end();
        comparaciones++;
        res.writeHead(200, { 'content-type': 'application/json' }).end(JSON.stringify({ coincide, motivo: null }));
      });
    });
    await new Promise<void>((ok) => ocr.listen(0, '127.0.0.1', ok));
    const ocrUrl = `http://127.0.0.1:${(ocr.address() as AddressInfo).port}`;
    t = await crearTenantPrueba(undefined, catalogo, undefined, { solicitud: CONFIG });
    otro = await crearTenantPrueba(undefined, catalogo, undefined, { solicitud: CONFIG });
    cr = await crearTenantPrueba(undefined, catalogo, undefined, { solicitud: CONFIG_CR });
    const c = cfgM();
    const hash = await hashPassword(PASSWORD);
    for (const [usuario, rol] of [['ana', 'analista'], ['beto', 'analista'], ['sara', 'supervisor']] as const) {
      await insertarUsuario(c, t.slug, { usuario, nombre: usuario, rol, passwordHash: hash });
    }
    await insertarUsuario(c, otro.slug, { usuario: 'ana', nombre: 'ana', rol: 'analista', passwordHash: hash });
    await insertarUsuario(c, cr.slug, { usuario: 'ana', nombre: 'ana', rol: 'analista', passwordHash: hash });
    app = await appPrueba({ cfg: { ...cfg(), COBRO_ENTORNO: 'desarrollo', OCR_URL: ocrUrl }, modulos, catalogo });
    analista = (await login(app, t.slug, 'ana')).access;
    analista2 = (await login(app, t.slug, 'beto')).access;
    supervisor = (await login(app, t.slug, 'sara')).access;
  });
  afterAll(async () => {
    await app.close();
    await new Promise((ok) => ocr.close(ok));
    await t.eliminar();
    await otro.eliminar();
    await cr.eliminar();
  });

  const subir = (token: string, id: string, contenido: Buffer) =>
    app.inject({ method: 'PUT', url: `/m/solicitud/documentos/${id}`, ...conAuth(token, multipart(contenido)) });
  const conAuth = (token: string, m: { payload: Buffer; headers: Record<string, string> }) => ({
    payload: m.payload,
    headers: { ...m.headers, ...auth(token) },
  });

  /** Sube los documentos requeridos y arma un envío válido. */
  async function envioValido(
    token: string,
    cedula: string,
    extra: Partial<Envio> = {},
    tipos = ['cedula_frente', 'cedula_reverso'],
  ): Promise<Envio> {
    const docs = [];
    for (const tipo of tipos) {
      const img = jpeg(`${tipo}-${randomUUID()}`);
      const id = uuidv7();
      expect((await subir(token, id, img)).statusCode).toBe(201);
      docs.push({ id, tipo, origen: 'camara' as const, capturado_at: new Date().toISOString(), sha256: sha(img), ocr_confianza: 0.9, gps: { lat: 4.6097, lon: -74.0817, precision_m: 12 } });
    }
    return {
      id: uuidv7(),
      tipo_identificacion: 'cedula',
      cedula,
      telefonos: [{ tipo: 'movil', numero: '+573001234567' }],
      nombres: 'Ana María',
      apellidos: 'Pérez Gómez',
      fecha_nacimiento: '1990-05-17',
      monto_solicitado: '500000',
      metodo: 'Efectivo',
      fiadores: [],
      nota: null,
      consentimiento: { aceptado: true, at: new Date().toISOString(), version: 'co-2026-12' },
      documentos: docs,
      ...extra,
    };
  }
  const enviar = (token: string, d: unknown) =>
    app.inject({ method: 'POST', url: '/m/solicitud/solicitudes', headers: auth(token), payload: d as object });
  const CEDULA_CLIENTE = '1000000001'; // cli-001 en clientes_mock
  const cedulaNueva = () => String(3_000_000_000 + Math.floor(Math.random() * 999_999_999));

  it('subir un documento es idempotente por id; otro contenido con el mismo id es 409', async () => {
    const id = uuidv7();
    const img = jpeg('idem');
    expect((await subir(analista, id, img)).statusCode).toBe(201);
    const r = await subir(analista, id, img);
    expect(r.statusCode).toBe(200);
    expect(r.json()).toMatchObject({ sha256: sha(img) });
    expect((await subir(analista, id, jpeg('otro'))).statusCode).toBe(409);
  });

  it('rechaza imágenes con EXIF y archivos que no son imágenes', async () => {
    expect(tieneMetadatos(jpeg('x', true), 'image/jpeg')).toBe(true);
    expect(tieneMetadatos(jpeg('x'), 'image/jpeg')).toBe(false);
    const r = await subir(analista, uuidv7(), jpeg('con-exif', true));
    expect(r.statusCode).toBe(422);
    expect(r.json()).toMatchObject({ codigo: 'imagen_con_metadatos' });
    expect((await subir(analista, uuidv7(), Buffer.from('%PDF-1.4 no es imagen'))).statusCode).toBe(415);
  });

  it('flujo completo: enviar, revisión aprueba un monto menor y el creador lo recibe por /sync/pull', async () => {
    const d = await envioValido(analista, cedulaNueva());
    const r = await enviar(analista, d);
    expect(r.statusCode).toBe(201);
    expect(r.json()).toMatchObject({ estado: 'enviada', version: 1 });
    // Reintento del mismo envío: idempotente.
    expect((await enviar(analista, d)).json()).toMatchObject({ estado: 'enviada', version: 1 });

    const jefe = (await login(app, t.slug)).access;
    const s = await app.inject({
      method: 'POST',
      url: '/m/revision/simular',
      headers: auth(jefe),
      payload: { solicitud_id: d.id, decision: 'aprobada', monto_aprobado: '300000' },
    });
    expect(s.json()).toEqual({ estado: 'aprobada' });

    const pull = await app.inject({ method: 'GET', url: '/sync/pull?cursor=0', headers: auth(analista) });
    const mios = pull.json<{ cambios: { entidad_id: string; datos: Record<string, unknown> }[] }>().cambios.filter((c) => c.entidad_id === d.id);
    expect(mios.at(-1)!.datos).toMatchObject({ estado: 'aprobada', monto_aprobado: '300000', monto_solicitado: '500000' });
    // Nada sensible en lo que viaja por sync.
    expect(JSON.stringify(mios)).not.toContain(d.cedula);
    // Otro usuario no recibe los cambios de solicitudes ajenas.
    const pull2 = await app.inject({ method: 'GET', url: '/sync/pull?cursor=0', headers: auth(analista2) });
    expect(pull2.json<{ cambios: { entidad_id: string }[] }>().cambios.some((c) => c.entidad_id === d.id)).toBe(false);

    const det = await app.inject({ method: 'GET', url: `/m/solicitud/solicitudes/${d.id}`, headers: auth(analista) });
    expect(det.json()).toMatchObject({ estado: 'aprobada', montoAprobado: '300000', cedula: d.cedula, fechaNacimiento: '1990-05-17' });
    expect(det.json<{ eventos: { aEstado: string; monto: string | null }[] }>().eventos.map((e) => [e.aEstado, e.monto])).toEqual([
      ['enviada', '500000'],
      ['en_revision', null],
      ['aprobada', '300000'],
    ]);
  });

  it('monto aprobado mayor que el solicitado: lo rechaza la API y el CHECK de la base', async () => {
    const d = await envioValido(analista, cedulaNueva());
    expect((await enviar(analista, d)).statusCode).toBe(201);
    const jefe = (await login(app, t.slug)).access;
    const r = await app.inject({
      method: 'POST',
      url: '/m/revision/simular',
      headers: auth(jefe),
      payload: { solicitud_id: d.id, decision: 'aprobada', monto_aprobado: '500001' },
    });
    expect(r.statusCode).toBe(400);
    const pool = poolTenant(t.slug);
    await expect(
      pool.query("UPDATE solicitudes SET estado = 'aprobada', monto_aprobado = monto_solicitado + 1 WHERE id = $1", [d.id]),
    ).rejects.toThrow(/check/i);
    await pool.end();
  });

  it('fiador en mora o con el máximo de fiadurías: rechazado por la API', async () => {
    for (const fiador of ['cli-002', 'cli-003']) {
      const r = await enviar(analista, await envioValido(analista, cedulaNueva(), { fiadores: [fiador] }));
      expect(r.statusCode).toBe(422);
      expect(r.json()).toMatchObject({ codigo: 'fiador_no_apto' });
    }
    const ok = await enviar(analista, await envioValido(analista, cedulaNueva(), { fiadores: ['cli-001'] }));
    expect(ok.statusCode).toBe(201);
  });

  it('varios fiadores (ADR-024): en orden, sin repetir y hasta max_fiadores', async () => {
    const d = await envioValido(analista, cedulaNueva(), { fiadores: ['cli-004', 'cli-001'] });
    expect((await enviar(analista, d)).statusCode).toBe(201);
    const det = await app.inject({ method: 'GET', url: `/m/solicitud/solicitudes/${d.id}`, headers: auth(analista) });
    expect(det.json()).toMatchObject({ fiadores: ['cli-004', 'cli-001'] });

    const casos: [string[], string][] = [
      [['cli-001', 'cli-001'], 'fiador_repetido'],
      [['cli-001', 'cli-004', 'cli-001'], 'demasiados_fiadores'], // máximo por defecto: 2
      [['cli-001', 'cli-002'], 'fiador_no_apto'],
      [['cli-999'], 'fiador_no_encontrado'],
    ];
    for (const [fiadores, codigo] of casos) {
      const r = await enviar(analista, await envioValido(analista, cedulaNueva(), { fiadores }));
      expect(r.statusCode, codigo).toBe(422);
      expect(r.json()).toMatchObject({ codigo });
    }
    // El solicitante no puede ser fiador de sí mismo: su cédula ya sería de un cliente.
    const propia = await enviar(analista, await envioValido(analista, CEDULA_CLIENTE, { fiadores: ['cli-001'] }));
    expect(propia.json()).toMatchObject({ codigo: 'cedula_ya_cliente' });

    // Una app anterior (outbox con fiador_cliente_id) sigue funcionando.
    const { fiadores: _, ...sinFiadores } = await envioValido(analista, cedulaNueva());
    const vieja = await enviar(analista, { ...sinFiadores, fiador_cliente_id: 'cli-004' });
    expect(vieja.statusCode).toBe(201);
    const detVieja = await app.inject({ method: 'GET', url: `/m/solicitud/solicitudes/${sinFiadores.id}`, headers: auth(analista) });
    expect(detVieja.json()).toMatchObject({ fiadores: ['cli-004'] });

    // Consentimiento sin casilla: se guarda la versión del texto mostrado.
    const pool = poolTenant(t.slug);
    const fila = await pool.query('SELECT consentimiento_version, consentimiento_at FROM solicitudes WHERE id = $1', [d.id]);
    expect(fila.rows[0]).toMatchObject({ consentimiento_version: d.consentimiento.version });
    expect(fila.rows[0].consentimiento_at).toBeInstanceOf(Date);
    await pool.end();
  });

  it('una segunda solicitud activa con la misma cédula (aunque cambie el formato) se rechaza', async () => {
    const cedula = cedulaNueva();
    expect((await enviar(analista, await envioValido(analista, cedula))).statusCode).toBe(201);
    const conPuntos = cedula.replace(/(\d)(?=(\d{3})+$)/g, '$1.');
    const r = await enviar(analista2, await envioValido(analista2, conPuntos));
    expect(r.statusCode).toBe(422);
    expect(r.json()).toMatchObject({ codigo: 'solicitud_duplicada' });
  });

  it('paso 1: /cedula-activa dice si la cédula tiene otra solicitud activa (sin datos de ella)', async () => {
    const cedula = cedulaNueva();
    const activa = (payload: object, token = analista2) =>
      app.inject({ method: 'POST', url: '/m/solicitud/cedula-activa', headers: auth(token), payload });
    expect((await activa({ cedula })).json()).toEqual({ activa: false });
    const d = await envioValido(analista, cedula);
    expect((await enviar(analista, d)).statusCode).toBe(201);
    // Otro analista, con otro formato: sí; la propia solicitud al corregirla: no.
    const conPuntos = cedula.replace(/(\d)(?=(\d{3})+$)/g, '$1.');
    expect((await activa({ cedula: conPuntos })).json()).toEqual({ activa: true });
    expect((await activa({ cedula, excluir: d.id })).json()).toEqual({ activa: false });
    // Sin cédula válida: 400 sin eco del valor.
    const mala = await activa({ cedula: '<script>' });
    expect(mala.statusCode).toBe(400);
    expect(mala.body).not.toContain('script');
  });

  it('Costa Rica: el DIMEX pide solo el frente; la cédula, frente y reverso; formato por tipo', async () => {
    const anaCr = (await login(app, cr.slug, 'ana')).access;
    const dimex = () => `1${String(Math.floor(Math.random() * 1e11)).padStart(11, '0')}`;
    const cedulaCr = () => String(100_000_000 + Math.floor(Math.random() * 8e8));
    const cr1 = (d: Envio) => ({ ...d, telefonos: [{ tipo: 'movil' as const, numero: '+50688887777' }] });

    const okDimex = await enviar(anaCr, cr1(await envioValido(anaCr, dimex(), { tipo_identificacion: 'dimex' }, ['cedula_frente'])));
    expect(okDimex.statusCode).toBe(201);
    const det = await app.inject({ method: 'GET', url: `/m/solicitud/solicitudes/${okDimex.json<{ id: string }>().id}`, headers: auth(anaCr) });
    expect(det.json()).toMatchObject({ tipoIdentificacion: 'dimex' });

    const sinReverso = await enviar(anaCr, cr1(await envioValido(anaCr, cedulaCr(), {}, ['cedula_frente'])));
    expect(sinReverso.json()).toMatchObject({ codigo: 'documentos_faltantes' });
    expect((await enviar(anaCr, cr1(await envioValido(anaCr, cedulaCr())))).statusCode).toBe(201);

    for (const [tipo, cedula] of [['cedula', '12345678'], ['cedula', '0123456789'], ['dimex', '123456789'], ['dimex', '255821601236']] as const) {
      const r = await enviar(anaCr, cr1(await envioValido(anaCr, cedula, { tipo_identificacion: tipo }, ['cedula_frente'])));
      expect(r.json<{ codigo: string }>().codigo, `${tipo} ${cedula}`).toBe('cedula_invalida');
    }
  });

  it('Costa Rica: frente y reverso de documentos distintos se rechazan y se auditan sin valores', async () => {
    const anaCr = (await login(app, cr.slug, 'ana')).access;
    const cedulaCr = () => String(100_000_000 + Math.floor(Math.random() * 8e8));
    const cr1 = (d: Envio) => ({ ...d, telefonos: [{ tipo: 'movil' as const, numero: '+50688887777' }] });
    const pool = poolTenant(cr.slug);
    try {
      coincide = false;
      const antes = comparaciones;
      const malo = cr1(await envioValido(anaCr, cedulaCr()));
      const r = await enviar(anaCr, malo);
      expect(r.statusCode).toBe(422);
      expect(r.json()).toMatchObject({ codigo: 'documento_no_coincide' });
      expect(comparaciones).toBe(antes + 1);
      const a = await pool.query<{ accion: string; entidad_id: string }>(
        `SELECT accion, entidad_id::text FROM auditoria WHERE accion = 'documento_no_coincide' AND entidad_id = $1`,
        [malo.id],
      );
      expect(a.rowCount).toBe(1);
      // No quedó la solicitud (en línea se rechaza).
      expect((await pool.query('SELECT 1 FROM solicitudes WHERE id = $1', [malo.id])).rowCount).toBe(0);

      coincide = true;
      expect((await enviar(anaCr, cr1(await envioValido(anaCr, cedulaCr())))).statusCode).toBe(201);
      // Sin respuesta del servicio no se bloquea; queda auditado como no verificado.
      coincide = null;
      const sinLeer = cr1(await envioValido(anaCr, cedulaCr()));
      expect((await enviar(anaCr, sinLeer)).statusCode).toBe(201);
      const nv = await pool.query(`SELECT 1 FROM auditoria WHERE accion = 'documento_no_verificado' AND entidad_id = $1`, [sinLeer.id]);
      expect(nv.rowCount).toBe(1);
      // DIMEX (un solo lado) no se compara.
      const n = comparaciones;
      const dimex = `1${String(Math.floor(Math.random() * 1e11)).padStart(11, '0')}`;
      expect((await enviar(anaCr, cr1(await envioValido(anaCr, dimex, { tipo_identificacion: 'dimex' }, ['cedula_frente'])))).statusCode).toBe(201);
      expect(comparaciones).toBe(n);
    } finally {
      coincide = null;
      await pool.end();
    }
  });

  it('config: identificaciones por país', () => {
    expect(() => validarConfig({ ...CONFIG, identificaciones: { dimex: ['cedula_frente'] } })).toThrow(/identificaciones/);
    expect(() => validarConfig({ ...CONFIG, identificaciones: {} })).toThrow(/identificaciones/);
    expect(() => validarConfig({ ...CONFIG, documentos_opcionales: ['cedula_reverso'] })).toThrow(/documentos_opcionales/);
    expect(() => validarConfig(CONFIG_CR)).not.toThrow();
    // El método por defecto tiene que ser uno de la lista; sin él también es válida.
    expect(() => validarConfig({ ...CONFIG, metodo_por_defecto: 'Cheque' })).toThrow(/metodo_por_defecto/);
    const { metodo_por_defecto: _, ...sinDefecto } = CONFIG;
    expect(() => validarConfig(sinDefecto)).not.toThrow();
  });

  it('solo cliente nuevo: una cédula que ya es cliente se rechaza', async () => {
    const r = await enviar(analista, await envioValido(analista, CEDULA_CLIENTE));
    expect(r.statusCode).toBe(422);
    expect(r.json()).toMatchObject({ codigo: 'cedula_ya_cliente' });
  });

  it('valida documentos, monto, método y consentimiento en el servidor', async () => {
    const casos: [Partial<Envio> | ((d: Envio) => unknown), string | number][] = [
      [{ monto_solicitado: '49999' }, 'monto_fuera_de_rango'],
      [{ monto_solicitado: '2000001' }, 'monto_fuera_de_rango'],
      [{ metodo: 'Cheque' }, 'metodo_invalido'],
      [(d) => ({ ...d, documentos: d.documentos.slice(0, 1) }), 'documentos_faltantes'],
      [(d) => ({ ...d, documentos: [{ ...d.documentos[0]!, sha256: 'f'.repeat(64) }, d.documentos[1]] }), 'documento_alterado'],
      [(d) => ({ ...d, consentimiento: { ...d.consentimiento, aceptado: false } }), 400],
      [(d) => ({ ...d, consentimiento: undefined }), 400],
      [{ telefonos: [{ tipo: 'movil', numero: '+5730012' }] }, 400],
      [{ telefonos: [{ tipo: 'movil', numero: '3001234567' }] }, 400],
      [{ telefonos: [{ tipo: 'movil', numero: '+50612345678' }] }, 400], // CR: 8 dígitos, pero 1xxx no es una numeración válida
      [{ telefonos: [] }, 400],
      [{ telefonos: [{ tipo: 'fax' as never, numero: '+573001234567' }] }, 400],
      [(d) => ({ ...d, telefonos: undefined }), 400],
      [{ telefonos: [{ tipo: 'movil', numero: '+573001234567' }, { tipo: 'casa', numero: '+573001234567' }] }, 'telefono_repetido'],
      [{ cedula: '12345' }, 'cedula_invalida'],
      [{ tipo_identificacion: 'dimex' }, 'identificacion_no_admitida'], // CO no admite DIMEX
      [{ tipo_identificacion: 'pasaporte' as never }, 400],
    ];
    for (const [cambio, esperado] of casos) {
      const d = await envioValido(analista, cedulaNueva());
      const r = await enviar(analista, typeof cambio === 'function' ? cambio(d) : { ...d, ...cambio });
      if (typeof esperado === 'number') expect(r.statusCode).toBe(esperado);
      else expect(r.json<{ codigo: string }>().codigo, String(esperado)).toBe(esperado);
    }
    // No se puede adjuntar un documento que subió otro usuario.
    const ajeno = await envioValido(analista2, cedulaNueva());
    const r = await enviar(analista, { ...(await envioValido(analista, cedulaNueva())), documentos: ajeno.documentos });
    expect(r.json()).toMatchObject({ codigo: 'documento_no_subido' });
  });

  it('cédula, fecha de nacimiento y GPS se guardan cifrados; el índice ciego no es la cédula', async () => {
    const cedula = cedulaNueva();
    const d = await envioValido(analista, cedula);
    await enviar(analista, d);
    const pool = poolTenant(t.slug);
    const s = await pool.query('SELECT * FROM solicitudes WHERE id = $1', [d.id]);
    const docs = await pool.query('SELECT gps_cifrado FROM solicitud_documentos WHERE solicitud_id = $1', [d.id]);
    await pool.end();
    const crudo = JSON.stringify(s.rows[0], (_k, v) => (v?.type === 'Buffer' ? Buffer.from(v.data).toString('latin1') : v));
    expect(crudo).not.toContain(cedula);
    expect(crudo).not.toContain('1990-05-17');
    expect(crudo).not.toContain('3001234567');
    for (const f of docs.rows) expect(Buffer.from(f.gps_cifrado).toString('latin1')).not.toContain('4.6097');
    const c = crearCifradorCampos(cfg().CAMPOS_SECRET, t.slug);
    expect(c.descifrar('solicitudes.cedula', s.rows[0].cedula_cifrada)).toBe(cedula);
    const pool2 = poolTenant(t.slug);
    const tels = await pool2.query('SELECT tipo, numero_cifrado FROM solicitud_telefonos WHERE solicitud_id = $1', [d.id]);
    await pool2.end();
    expect(tels.rows).toHaveLength(1);
    expect(Buffer.from(tels.rows[0].numero_cifrado).toString('latin1')).not.toContain('3001234567');
    expect(c.descifrar('solicitudes.telefono', tels.rows[0].numero_cifrado)).toBe('+573001234567');
    // Con la llave de otro cliente no se descifra.
    expect(() => crearCifradorCampos(cfg().CAMPOS_SECRET, otro.slug).descifrar('solicitudes.cedula', s.rows[0].cedula_cifrada)).toThrow();
  });

  it('varios teléfonos con tipo, en orden; un envío anterior con un solo teléfono se lee como móvil (ADR-027)', async () => {
    const d = await envioValido(analista, cedulaNueva());
    const telefonos = [
      { tipo: 'casa' as const, numero: '+576012345678' },
      { tipo: 'movil' as const, numero: '+573001234567' },
      { tipo: 'referencia' as const, numero: '+573109876543' },
    ];
    const r = await enviar(analista, { ...d, telefonos });
    expect(r.statusCode).toBe(201);
    const det = await app.inject({ method: 'GET', url: `/m/solicitud/solicitudes/${d.id}`, headers: auth(analista) });
    expect(det.json()).toMatchObject({ telefono: '+576012345678', telefonos });

    const { telefonos: _t, ...sinLista } = await envioValido(analista, cedulaNueva());
    const anterior = await enviar(analista, { ...sinLista, telefono: '+573001234567' } as never);
    expect(anterior.statusCode).toBe(201);
    const det2 = await app.inject({ method: 'GET', url: `/m/solicitud/solicitudes/${sinLista.id}`, headers: auth(analista) });
    expect(det2.json()).toMatchObject({ telefonos: [{ tipo: 'movil', numero: '+573001234567' }] });
  });

  it('ver_propias solo ve las suyas; ver_todas ve todas y la descarga de imágenes queda auditada', async () => {
    const d = await envioValido(analista, cedulaNueva());
    await enviar(analista, d);
    const docId = d.documentos[0]!.id;
    const ver = (token: string, url: string) => app.inject({ method: 'GET', url, headers: auth(token) });

    expect((await ver(analista2, `/m/solicitud/solicitudes/${d.id}`)).statusCode).toBe(404);
    expect((await ver(analista2, `/m/solicitud/documentos/${docId}/contenido`)).statusCode).toBe(404);
    const lista2 = (await ver(analista2, '/m/solicitud/solicitudes')).json<{ solicitudes: { id: string }[] }>();
    expect(lista2.solicitudes.some((s) => s.id === d.id)).toBe(false);

    const img = await ver(supervisor, `/m/solicitud/documentos/${docId}/contenido`);
    expect(img.statusCode).toBe(200);
    expect(img.headers['cache-control']).toBe('no-store');
    expect(sha(img.rawPayload)).toBe(d.documentos[0]!.sha256);
    expect((await ver(supervisor, '/m/solicitud/solicitudes')).json<{ solicitudes: { id: string }[] }>().solicitudes.some((s) => s.id === d.id)).toBe(true);

    const pool = poolTenant(t.slug);
    const a = await pool.query("SELECT 1 FROM auditoria WHERE accion = 'lectura.imagen' AND entidad_id = $1", [docId]);
    await pool.end();
    expect(a.rowCount).toBe(1);
  });

  it('otro cliente (demo2) no puede ver ni descargar los documentos de este', async () => {
    const d = await envioValido(analista, cedulaNueva());
    await enviar(analista, d);
    const ajeno = (await login(app, otro.slug, 'ana')).access;
    const jefeAjeno = (await login(app, otro.slug)).access;
    for (const token of [ajeno, jefeAjeno]) {
      expect((await app.inject({ method: 'GET', url: `/m/solicitud/solicitudes/${d.id}`, headers: auth(token) })).statusCode).toBe(404);
      const r = await app.inject({ method: 'GET', url: `/m/solicitud/documentos/${d.documentos[0]!.id}/contenido`, headers: auth(token) });
      expect(r.statusCode).toBe(404);
      expect(r.rawPayload.length).toBeLessThan(200);
    }
  });

  it('sin conexión: /sync/push crea la solicitud; si falla una regla queda devuelta con el motivo; se corrige y reenvía', async () => {
    const push = (token: string, ops: unknown[]) => app.inject({ method: 'POST', url: '/sync/push', headers: auth(token), payload: { ops } });
    const op = (accion: string, s: Envio, versionBase: number | null = null) => ({
      id: uuidv7(),
      modulo: 'solicitud',
      entidad: 'solicitud',
      entidad_id: s.id,
      operacion: 'upsert',
      version_base: versionBase,
      datos: { accion, solicitud: s },
    });

    const buena = await envioValido(analista, cedulaNueva());
    const o1 = op('enviar', buena);
    expect((await push(analista, [o1])).json()).toEqual({ resultados: [{ id: o1.id, estado: 'aplicada', version: 1 }] });
    expect((await push(analista, [o1])).json()).toEqual({ resultados: [{ id: o1.id, estado: 'aplicada', version: 1 }] });

    const mala = await envioValido(analista, cedulaNueva(), { fiadores: ['cli-002'] });
    expect((await push(analista, [op('enviar', mala)])).json<{ resultados: { estado: string }[] }>().resultados[0]!.estado).toBe('aplicada');
    const pull = await app.inject({ method: 'GET', url: '/sync/pull?cursor=0', headers: auth(analista) });
    const cambio = pull.json<{ cambios: { entidad_id: string; datos: Record<string, unknown> }[] }>().cambios.filter((c) => c.entidad_id === mala.id).at(-1)!;
    expect(cambio.datos).toMatchObject({ estado: 'devuelta' });
    expect(String(cambio.datos.motivo)).toMatch(/mora/i);

    // Otro usuario no puede corregirla; el creador sí, y vuelve a "enviada".
    const corregida = { ...mala, fiadores: ['cli-001'] };
    const ajena = await app.inject({ method: 'POST', url: `/m/solicitud/solicitudes/${mala.id}/reenviar`, headers: auth(analista2), payload: corregida });
    expect(ajena.statusCode).toBe(403);
    const r = await app.inject({ method: 'POST', url: `/m/solicitud/solicitudes/${mala.id}/reenviar`, headers: auth(analista), payload: corregida });
    expect(r.json()).toMatchObject({ estado: 'enviada' });
    // Reenviar algo que ya está enviada: transición inválida.
    const otra = await app.inject({ method: 'POST', url: `/m/solicitud/solicitudes/${mala.id}/reenviar`, headers: auth(analista), payload: corregida });
    expect(otra.statusCode).toBe(409);

    // Sin permiso de crear (supervisor) la operación se rechaza.
    const sup = await envioValido(analista, cedulaNueva());
    expect((await push(supervisor, [op('enviar', sup)])).json<{ resultados: { motivo: string }[] }>().resultados[0]!.motivo).toBe('sin_permiso');
  });
});

// Batería del contrato contra la implementación real (base de un cliente de prueba).
describe('SolicitudesContract (módulo solicitud, PostgreSQL)', () => {
  let t: TenantPrueba;
  let tenants: Tenants;
  beforeAll(async () => {
    t = await crearTenantPrueba(undefined, [catClientes, catSolicitud], undefined, { solicitud: CONFIG });
    tenants = new Tenants(cfg());
  });
  afterAll(async () => {
    await tenants.cerrar();
    await t.eliminar();
  });

  bateriaSolicitudes('solicitud (PostgreSQL)', async () => {
    const ctx = {
      configCliente: async () => ({ config: CONFIG, moneda: { codigo: 'COP', decimales: 0 } }),
      campos: async () => crearCifradorCampos(cfg().CAMPOS_SECRET, t.slug),
      publicarCambio,
    } as unknown as ModuleContext;
    const servicio = crearServicio(ctx, () => clientesMock.clientesMock, async () => null);
    const pool = (await tenants.pool(t.slug))!;
    const conTx = async <T>(fn: (tx: import('pg').ClientBase) => Promise<T>): Promise<T> => {
      const db = await pool.connect();
      try {
        await db.query('BEGIN');
        await fijarActor(db, t.jefeId, '');
        const r = await fn(db);
        await db.query('COMMIT');
        return r;
      } catch (e) {
        await db.query('ROLLBACK');
        throw e;
      } finally {
        db.release();
      }
    };
    return {
      impl: servicio.contrato,
      conTx,
      idInexistente: '00000000-0000-7000-8000-000000000000',
      crearEnviada: (monto) =>
        conTx((db) =>
          servicio.insertarSinValidar(db, { usuarioId: t.jefeId, dispositivoId: null }, {
            id: uuidv7(),
            tipo_identificacion: 'cedula',
            cedula: String(1_000_000_000 + Math.floor(Math.random() * 8e9)),
            telefonos: [{ tipo: 'movil', numero: '+573001234567' }],
            nombres: 'N',
            apellidos: 'A',
            fecha_nacimiento: '1990-01-01',
            monto_solicitado: monto.toString(),
            metodo: 'Efectivo',
            fiadores: [],
            nota: null,
            consentimiento: { aceptado: true, at: new Date().toISOString(), version: 'v1' },
            documentos: [],
          }),
        ),
    };
  });
});
