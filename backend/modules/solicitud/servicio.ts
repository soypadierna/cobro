import {
  ClienteNoEncontrado,
  DecisionInvalida,
  ErrorContrato,
  errorDecision,
  SolicitudNoEncontrada,
  TransicionInvalida,
  transicionPermitida,
  type ClientesBackendContract,
  type DetalleSolicitud,
  type Estado,
  type ModuleContext,
  type ResumenSolicitud,
  type SolicitudesContract,
  type Tx,
} from '../../core/src/sdk.js';
import {
  documentosIdentificacion,
  formatoIdentificacion,
  validarConfig,
  type ConfigSolicitud,
  type TipoIdentificacion,
} from './config.js';
import type { DocumentoEnvio, Envio } from './datos.js';
import { verificarLados, type VerificadorDocumentos } from './verificacion.js';

/** Falla de una regla de negocio al enviar. El mensaje nunca incluye datos personales. */
export class ErrorValidacion extends ErrorContrato {
  constructor(codigo: string, mensaje: string) {
    super(codigo, mensaje, 422);
  }
}

/** Frente y reverso de documentos distintos (la ruta lo audita fuera de la transacción deshecha). */
export class ErrorDocumentoNoCoincide extends ErrorValidacion {
  constructor(readonly solicitudId: string) {
    super('documento_no_coincide', 'Las imágenes no son del mismo documento');
  }
}

export class SinPermisoSolicitud extends ErrorContrato {
  constructor() {
    super('sin_permiso', 'No puedes modificar esta solicitud', 403);
  }
}

export interface Actor {
  usuarioId: string;
  dispositivoId: string | null;
}

/** online: los errores de validación se devuelven al instante. offline: queda "devuelta" con el motivo. */
export type Origen = 'online' | 'offline';

export interface ResultadoEnvio {
  id: string;
  estado: Estado;
  version: number;
  motivo: string | null;
}

const ACTIVOS: Estado[] = ['enviada', 'en_revision'];

interface FilaSolicitud {
  id: string;
  estado: Estado;
  cliente_id: string | null;
  cedula_cifrada: Buffer;
  nombres: string;
  apellidos: string;
  fecha_nacimiento_cifrada: Buffer;
  tipo_identificacion: TipoIdentificacion;
  monto_solicitado: string;
  monto_aprobado: string | null;
  metodo: string;
  nota: string | null;
  motivo: string | null;
  creado_por: string;
  version: number;
  creado: Date;
  actualizado: Date;
}

const COLUMNAS = `id, estado, cliente_id, cedula_cifrada, nombres, apellidos, fecha_nacimiento_cifrada,
  tipo_identificacion, monto_solicitado, monto_aprobado, metodo, nota, motivo, creado_por, version, creado, actualizado`;

function resumen(f: FilaSolicitud): ResumenSolicitud {
  return {
    id: f.id,
    estado: f.estado,
    nombres: f.nombres,
    apellidos: f.apellidos,
    montoSolicitado: BigInt(f.monto_solicitado),
    montoAprobado: f.monto_aprobado === null ? null : BigInt(f.monto_aprobado),
    creadoPor: f.creado_por,
    creadoAt: f.creado.toISOString(),
    actualizadoAt: f.actualizado.toISOString(),
  };
}

/** Lo que recibe el creador por /sync/pull: estado y decisión, sin datos sensibles. */
function datosCambio(f: Pick<FilaSolicitud, 'estado' | 'version' | 'monto_solicitado' | 'monto_aprobado' | 'motivo'>) {
  return {
    estado: f.estado,
    version: f.version,
    monto_solicitado: String(f.monto_solicitado),
    monto_aprobado: f.monto_aprobado === null ? null : String(f.monto_aprobado),
    motivo: f.motivo,
  };
}

export interface ServicioSolicitudes {
  config(db: Tx): Promise<ConfigSolicitud>;
  enviar(db: Tx, actor: Actor, d: Envio, origen: Origen): Promise<ResultadoEnvio>;
  reenviar(db: Tx, actor: Actor, id: string, d: Envio, origen: Origen): Promise<ResultadoEnvio>;
  /**
   * ¿Hay otra solicitud activa con esta cédula? (paso 1 de "Nueva solicitud"). [excluir]: la
   * propia, al corregirla. Solo dice sí o no: nunca de quién es ni en qué estado.
   */
  cedulaActiva(db: Tx, cedula: string, excluir: string | null): Promise<boolean>;
  /** Inserta una solicitud "enviada" sin validar documentos ni reglas. Solo para pruebas. */
  insertarSinValidar(db: Tx, actor: Actor, d: Envio): Promise<string>;
  contrato: SolicitudesContract;
}

export function crearServicio(
  ctx: ModuleContext,
  clientes: () => ClientesBackendContract,
  verificar: VerificadorDocumentos,
): ServicioSolicitudes {
  async function config(db: Tx): Promise<ConfigSolicitud> {
    return validarConfig((await ctx.configCliente(db)).config);
  }

  async function publicar(db: Tx, f: FilaSolicitud): Promise<void> {
    await ctx.publicarCambio(db, {
      modulo: 'solicitud',
      entidad: 'solicitud',
      entidadId: f.id,
      operacion: 'upsert',
      version: f.version,
      datos: datosCambio(f),
      destinatario: f.creado_por,
    });
  }

  async function evento(
    db: Tx,
    id: string,
    de: Estado | null,
    a: Estado,
    extra: { motivo?: string | null; monto?: bigint | string | null } = {},
  ): Promise<void> {
    await db.query(
      `INSERT INTO solicitud_eventos (solicitud_id, de_estado, a_estado, actor, motivo, monto)
       VALUES ($1, $2, $3, NULLIF(current_setting('cobro.usuario_id', true), '')::uuid, $4, $5)`,
      [id, de, a, extra.motivo ?? null, extra.monto === undefined || extra.monto === null ? null : String(extra.monto)],
    );
  }

  async function bloquear(db: Tx, id: string): Promise<FilaSolicitud> {
    const r = await db.query<FilaSolicitud>(`SELECT ${COLUMNAS} FROM solicitudes WHERE id = $1 FOR UPDATE`, [id]);
    if (!r.rows[0]) throw new SolicitudNoEncontrada();
    return r.rows[0];
  }

  /** Documentos válidos (subidos por el actor, hash correcto, sin usar en otra solicitud). */
  async function revisarDocumentos(
    db: Tx,
    actor: Actor,
    solicitudId: string,
    docs: DocumentoEnvio[],
  ): Promise<{ validos: DocumentoEnvio[]; error: ErrorValidacion | null }> {
    const validos: DocumentoEnvio[] = [];
    let error: ErrorValidacion | null = null;
    for (const d of docs) {
      const a = await db.query<{ sha256: string; creado_por: string }>(
        'SELECT sha256, creado_por FROM archivos WHERE id = $1',
        [d.id],
      );
      const usado = await db.query('SELECT 1 FROM solicitud_documentos WHERE archivo_id = $1 AND solicitud_id <> $2', [
        d.id,
        solicitudId,
      ]);
      const f = a.rows[0];
      if (!f || f.creado_por !== actor.usuarioId) {
        error ??= new ErrorValidacion('documento_no_subido', `Falta subir un documento (${d.tipo})`);
      } else if (f.sha256 !== d.sha256) {
        error ??= new ErrorValidacion('documento_alterado', `El documento ${d.tipo} no coincide con el capturado`);
      } else if (usado.rowCount) {
        error ??= new ErrorValidacion('documento_en_uso', `El documento ${d.tipo} ya pertenece a otra solicitud`);
      } else {
        validos.push(d);
      }
    }
    return { validos, error };
  }

  /** Reglas del servidor (nunca se confía en la app). Devuelve la primera falla o null. */
  async function validar(
    db: Tx,
    cfg: ConfigSolicitud,
    d: Envio,
    docsValidos: DocumentoEnvio[],
    errorDocs: ErrorValidacion | null,
  ): Promise<ErrorValidacion | null> {
    const requeridos = cfg.identificaciones[d.tipo_identificacion];
    if (!requeridos) {
      return new ErrorValidacion('identificacion_no_admitida', 'Este tipo de identificación no se admite');
    }
    if (!formatoIdentificacion(cfg.pais_documento, d.tipo_identificacion).test(d.cedula.replace(/[^0-9A-Za-z]/g, ''))) {
      return new ErrorValidacion('cedula_invalida', 'El número no tiene el formato del documento');
    }
    const permitidos = new Set([...documentosIdentificacion(cfg), ...cfg.documentos_opcionales]);
    if (d.documentos.some((x) => !permitidos.has(x.tipo))) {
      return new ErrorValidacion('tipo_documento_invalido', 'Hay un documento de un tipo no permitido');
    }
    if (errorDocs) return errorDocs;
    const faltan = requeridos.filter((t) => !docsValidos.some((x) => x.tipo === t));
    if (faltan.length) return new ErrorValidacion('documentos_faltantes', `Faltan documentos: ${faltan.join(', ')}`);

    const monto = BigInt(d.monto_solicitado);
    if (monto < BigInt(cfg.monto_minimo) || monto > BigInt(cfg.monto_maximo)) {
      return new ErrorValidacion('monto_fuera_de_rango', 'El monto está fuera del rango permitido');
    }
    if (!cfg.metodos.includes(d.metodo)) return new ErrorValidacion('metodo_invalido', 'El método no está permitido');
    if (d.fecha_nacimiento > new Date().toISOString().slice(0, 10)) {
      return new ErrorValidacion('fecha_nacimiento_invalida', 'La fecha de nacimiento no puede ser futura');
    }

    const c = clientes();
    // Una solicitud solo se crea para un cliente nuevo (ADR-018).
    if (await c.buscarPorCedula(db, d.cedula)) {
      return new ErrorValidacion('cedula_ya_cliente', 'Esta cédula ya está registrada como cliente');
    }
    // Fiadores (ADR-024). El solicitante no puede ser su propio fiador: no es cliente (regla de arriba)
    // y un fiador siempre lo es.
    if (d.fiadores.length > cfg.max_fiadores) {
      return new ErrorValidacion('demasiados_fiadores', `Se admiten como máximo ${cfg.max_fiadores} fiadores`);
    }
    if (new Set(d.telefonos.map((t) => t.numero)).size !== d.telefonos.length) {
      return new ErrorValidacion('telefono_repetido', 'Un teléfono está repetido');
    }
    if (new Set(d.fiadores).size !== d.fiadores.length) {
      return new ErrorValidacion('fiador_repetido', 'Un fiador está repetido');
    }
    for (const id of d.fiadores) {
      try {
        const e = await c.evaluarFiador(db, id);
        if (!e.apto) return new ErrorValidacion('fiador_no_apto', e.motivo ?? 'El fiador no es apto');
      } catch (err) {
        if (err instanceof ClienteNoEncontrado) return new ErrorValidacion('fiador_no_encontrado', 'El fiador no existe');
        throw err;
      }
    }
    return null;
  }

  /**
   * Frente y reverso del mismo documento, verificado en el servidor. La auditoría no guarda valores.
   * En línea el error deshace la transacción: la ruta registra el intento aparte (ErrorDocumentoNoCoincide).
   */
  async function lados(
    db: Tx,
    cfg: ConfigSolicitud,
    solicitudId: string,
    docs: DocumentoEnvio[],
    origen: Origen,
  ): Promise<ErrorValidacion | null> {
    const r = await verificarLados(db, ctx, verificar, cfg, docs);
    if (r === 'no_verificado') {
      await ctx.auditarLectura(db, { entidad: 'solicitudes', entidadId: solicitudId, accion: 'documento_no_verificado' });
      return null;
    }
    if (r !== 'no_coincide') return null;
    if (origen === 'offline') {
      await ctx.auditarLectura(db, { entidad: 'solicitudes', entidadId: solicitudId, accion: 'documento_no_coincide' });
    }
    return new ErrorDocumentoNoCoincide(solicitudId);
  }

  async function duplicada(db: Tx, hmac: Buffer, excluir: string): Promise<ErrorValidacion | null> {
    const r = await db.query('SELECT 1 FROM solicitudes WHERE cedula_hmac = $1 AND estado = ANY($2) AND id <> $3', [
      hmac,
      ACTIVOS,
      excluir,
    ]);
    return r.rowCount ? new ErrorValidacion('solicitud_duplicada', 'Ya hay una solicitud activa con esta cédula') : null;
  }

  async function insertarDocumentos(db: Tx, solicitudId: string, docs: DocumentoEnvio[]): Promise<void> {
    const campos = await ctx.campos(db);
    for (const d of docs) {
      await db.query(
        `INSERT INTO solicitud_documentos
           (id, solicitud_id, tipo, archivo_id, origen, gps_cifrado, capturado_at, sha256, ocr_confianza)
         VALUES ($1, $2, $3, $1, $4, $5, $6, $7, $8)`,
        [
          d.id,
          solicitudId,
          d.tipo,
          d.origen,
          d.gps ? campos.cifrar('solicitud_documentos.gps', JSON.stringify(d.gps)) : null,
          d.capturado_at,
          d.sha256,
          d.ocr_confianza,
        ],
      );
    }
  }

  /** Mapea la violación del índice único (carrera entre dos envíos) a solicitud_duplicada. */
  async function conUnico<T>(fn: () => Promise<T>): Promise<T> {
    try {
      return await fn();
    } catch (e) {
      if ((e as { code?: string; constraint?: string }).constraint === 'solicitudes_cedula_activa') {
        throw new ErrorValidacion('solicitud_duplicada', 'Ya hay una solicitud activa con esta cédula');
      }
      throw e;
    }
  }

  async function insertar(db: Tx, actor: Actor, d: Envio, estado: Estado, motivo: string | null): Promise<FilaSolicitud> {
    const campos = await ctx.campos(db);
    const r = await conUnico(() =>
      db.query<FilaSolicitud>(
        `INSERT INTO solicitudes (id, estado, cliente_id, cedula_cifrada, cedula_hmac, nombres, apellidos,
           fecha_nacimiento_cifrada, tipo_identificacion, monto_solicitado, metodo,
           nota, motivo, consentimiento_at, consentimiento_version, creado_por, dispositivo_id)
         VALUES ($1, $2, NULL, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16)
         RETURNING ${COLUMNAS}`,
        [
          d.id,
          estado,
          campos.cifrar('solicitudes.cedula', d.cedula),
          campos.indice('cedula', d.cedula),
          d.nombres,
          d.apellidos,
          campos.cifrar('solicitudes.fecha_nacimiento', d.fecha_nacimiento),
          d.tipo_identificacion,
          d.monto_solicitado,
          d.metodo,
          d.nota,
          motivo,
          d.consentimiento.at,
          d.consentimiento.version,
          actor.usuarioId,
          actor.dispositivoId,
        ],
      ),
    );
    await guardarFiadores(db, d.id, d.fiadores);
    await guardarTelefonos(db, campos, d.id, d.telefonos);
    return r.rows[0]!;
  }

  /** Teléfonos en orden (ADR-027), cifrados con el contexto de la columna que reemplazan. */
  async function guardarTelefonos(
    db: Tx,
    campos: Awaited<ReturnType<ModuleContext['campos']>>,
    solicitudId: string,
    telefonos: Envio['telefonos'],
  ): Promise<void> {
    await db.query('DELETE FROM solicitud_telefonos WHERE solicitud_id = $1', [solicitudId]);
    await db.query(
      `INSERT INTO solicitud_telefonos (solicitud_id, tipo, numero_cifrado, orden)
       SELECT $1, t.tipo, t.numero, t.orden FROM unnest($2::text[], $3::bytea[]) WITH ORDINALITY AS t(tipo, numero, orden)`,
      [solicitudId, telefonos.map((t) => t.tipo), telefonos.map((t) => campos.cifrar('solicitudes.telefono', t.numero))],
    );
  }

  async function guardarFiadores(db: Tx, solicitudId: string, fiadores: string[]): Promise<void> {
    await db.query('DELETE FROM solicitud_fiadores WHERE solicitud_id = $1', [solicitudId]);
    if (!fiadores.length) return;
    await db.query(
      `INSERT INTO solicitud_fiadores (solicitud_id, cliente_id, orden)
       SELECT $1, f.id, f.orden FROM unnest($2::text[]) WITH ORDINALITY AS f(id, orden)`,
      [solicitudId, fiadores],
    );
  }

  const resultado = (f: FilaSolicitud): ResultadoEnvio => ({ id: f.id, estado: f.estado, version: f.version, motivo: f.motivo });

  const contrato: SolicitudesContract = {
    async listar(tx, filtro) {
      const r = await tx.query<FilaSolicitud>(
        `SELECT ${COLUMNAS} FROM solicitudes
          WHERE estado = ANY($1) AND ($2::timestamptz IS NULL OR actualizado >= $2)
          ORDER BY actualizado, id LIMIT $3`,
        [filtro.estados, filtro.desde ?? null, filtro.limite],
      );
      return r.rows.map(resumen);
    },

    async obtener(tx, id) {
      const r = await tx.query<FilaSolicitud>(`SELECT ${COLUMNAS} FROM solicitudes WHERE id = $1`, [id]);
      const f = r.rows[0];
      if (!f) throw new SolicitudNoEncontrada();
      const campos = await ctx.campos(tx);
      const docs = await tx.query<{
        id: string;
        tipo: string;
        archivo_id: string;
        origen: 'camara' | 'galeria';
        sha256: string;
        capturado_at: Date | null;
        ocr_confianza: number | null;
      }>(
        `SELECT id, tipo, archivo_id, origen, sha256, capturado_at, ocr_confianza
           FROM solicitud_documentos WHERE solicitud_id = $1 ORDER BY tipo, id`,
        [id],
      );
      const ev = await tx.query<{
        de_estado: Estado | null;
        a_estado: Estado;
        actor: string | null;
        motivo: string | null;
        monto: string | null;
        at: Date;
      }>('SELECT de_estado, a_estado, actor, motivo, monto, at FROM solicitud_eventos WHERE solicitud_id = $1 ORDER BY id', [id]);
      const fiadores = await tx.query<{ cliente_id: string }>(
        'SELECT cliente_id FROM solicitud_fiadores WHERE solicitud_id = $1 ORDER BY orden',
        [id],
      );
      const tels = await tx.query<{ tipo: string; numero_cifrado: Buffer }>(
        'SELECT tipo, numero_cifrado FROM solicitud_telefonos WHERE solicitud_id = $1 ORDER BY orden',
        [id],
      );
      const telefonos = tels.rows.map((t) => ({ tipo: t.tipo, numero: campos.descifrar('solicitudes.telefono', t.numero_cifrado) }));
      const detalle: DetalleSolicitud = {
        ...resumen(f),
        clienteId: f.cliente_id,
        cedula: campos.descifrar('solicitudes.cedula', f.cedula_cifrada),
        fechaNacimiento: campos.descifrar('solicitudes.fecha_nacimiento', f.fecha_nacimiento_cifrada),
        telefono: telefonos[0]?.numero ?? null,
        telefonos,
        tipoIdentificacion: f.tipo_identificacion,
        metodo: f.metodo,
        fiadores: fiadores.rows.map((x) => x.cliente_id),
        nota: f.nota,
        motivo: f.motivo,
        version: f.version,
        documentos: docs.rows.map((d) => ({
          id: d.id,
          tipo: d.tipo,
          archivoId: d.archivo_id,
          origen: d.origen,
          sha256: d.sha256,
          capturadoAt: d.capturado_at?.toISOString() ?? null,
          ocrConfianza: d.ocr_confianza,
        })),
        eventos: ev.rows.map((e) => ({
          deEstado: e.de_estado,
          aEstado: e.a_estado,
          actor: e.actor ?? '',
          motivo: e.motivo,
          monto: e.monto === null ? null : BigInt(e.monto),
          at: e.at.toISOString(),
        })),
      };
      return detalle;
    },

    async tomarParaRevision(tx, id) {
      const f = await bloquear(tx, id);
      if (f.estado === 'en_revision') return;
      if (!transicionPermitida(f.estado, 'en_revision')) throw new TransicionInvalida(f.estado, 'en_revision');
      const r = await tx.query<FilaSolicitud>(
        `UPDATE solicitudes SET estado = 'en_revision', version = version + 1, actualizado = now()
          WHERE id = $1 RETURNING ${COLUMNAS}`,
        [id],
      );
      await evento(tx, id, f.estado, 'en_revision');
      await publicar(tx, r.rows[0]!);
    },

    async registrarDecision(tx, id, d) {
      const f = await bloquear(tx, id);
      if (!transicionPermitida(f.estado, d.tipo)) throw new TransicionInvalida(f.estado, d.tipo);
      const error = errorDecision(d, BigInt(f.monto_solicitado));
      if (error) throw new DecisionInvalida(error);
      const aprobado = d.tipo === 'aprobada' ? d.montoAprobado : null;
      const motivo = d.tipo === 'aprobada' ? null : d.motivo.trim();
      const r = await tx.query<FilaSolicitud>(
        `UPDATE solicitudes SET estado = $2, monto_aprobado = $3, motivo = $4, version = version + 1, actualizado = now()
          WHERE id = $1 RETURNING ${COLUMNAS}`,
        [id, d.tipo, aprobado === null ? null : String(aprobado), motivo],
      );
      await evento(tx, id, f.estado, d.tipo, { motivo, monto: aprobado });
      await publicar(tx, r.rows[0]!);
    },
  };

  return {
    config,
    contrato,

    async cedulaActiva(db, cedula, excluir) {
      const campos = await ctx.campos(db);
      // Mismo criterio que el envío (solicitud_duplicada); sin id propio, ninguno se excluye.
      return (await duplicada(db, campos.indice('cedula', cedula), excluir ?? '00000000-0000-0000-0000-000000000000')) !== null;
    },

    async enviar(db, actor, d, origen) {
      const previa = await db.query<FilaSolicitud>(`SELECT ${COLUMNAS} FROM solicitudes WHERE id = $1`, [d.id]);
      if (previa.rows[0]) {
        // Reintento del mismo envío (p. ej. se cortó la conexión): idempotente.
        if (previa.rows[0].creado_por !== actor.usuarioId) throw new SinPermisoSolicitud();
        return resultado(previa.rows[0]);
      }
      const cfg = await config(db);
      const { validos, error: errorDocs } = await revisarDocumentos(db, actor, d.id, d.documentos);
      const campos = await ctx.campos(db);
      const error =
        (await validar(db, cfg, d, validos, errorDocs)) ??
        (await duplicada(db, campos.indice('cedula', d.cedula), d.id)) ??
        (await lados(db, cfg, d.id, validos, origen));
      if (error && origen === 'online') throw error;
      const estado: Estado = error ? 'devuelta' : 'enviada';
      const f = await insertar(db, actor, d, estado, error?.message ?? null);
      await insertarDocumentos(db, d.id, validos);
      await evento(db, d.id, null, estado, { motivo: f.motivo, monto: d.monto_solicitado });
      await publicar(db, f);
      return resultado(f);
    },

    async reenviar(db, actor, id, d, origen) {
      if (d.id !== id) throw new ErrorValidacion('id_no_coincide', 'El id del cuerpo no coincide con la ruta');
      const f = await bloquear(db, id);
      if (f.creado_por !== actor.usuarioId) throw new SinPermisoSolicitud();
      if (f.estado === 'enviada' && origen === 'offline') return resultado(f); // reintento ya aplicado
      if (!transicionPermitida(f.estado, 'enviada')) throw new TransicionInvalida(f.estado, 'enviada');
      const cfg = await config(db);
      const { validos, error: errorDocs } = await revisarDocumentos(db, actor, id, d.documentos);
      const campos = await ctx.campos(db);
      const error =
        (await validar(db, cfg, d, validos, errorDocs)) ??
        (await duplicada(db, campos.indice('cedula', d.cedula), id)) ??
        (await lados(db, cfg, id, validos, origen));
      if (error) {
        if (origen === 'online') throw error;
        const r = await db.query<FilaSolicitud>(
          `UPDATE solicitudes SET motivo = $2, version = version + 1, actualizado = now() WHERE id = $1 RETURNING ${COLUMNAS}`,
          [id, error.message],
        );
        await publicar(db, r.rows[0]!);
        return resultado(r.rows[0]!);
      }
      const r = await conUnico(() =>
        db.query<FilaSolicitud>(
          `UPDATE solicitudes SET estado = 'enviada', cliente_id = NULL, cedula_cifrada = $2, cedula_hmac = $3,
             nombres = $4, apellidos = $5, fecha_nacimiento_cifrada = $6, monto_solicitado = $7,
             metodo = $8, nota = $9, motivo = NULL, consentimiento_at = $10,
             consentimiento_version = $11, dispositivo_id = $12, tipo_identificacion = $13, version = version + 1,
             actualizado = now()
           WHERE id = $1 RETURNING ${COLUMNAS}`,
          [
            id,
            campos.cifrar('solicitudes.cedula', d.cedula),
            campos.indice('cedula', d.cedula),
            d.nombres,
            d.apellidos,
            campos.cifrar('solicitudes.fecha_nacimiento', d.fecha_nacimiento),
            d.monto_solicitado,
            d.metodo,
            d.nota,
            d.consentimiento.at,
            d.consentimiento.version,
            actor.dispositivoId,
            d.tipo_identificacion,
          ],
        ),
      );
      await guardarFiadores(db, id, d.fiadores);
      await guardarTelefonos(db, campos, id, d.telefonos);
      await db.query('DELETE FROM solicitud_documentos WHERE solicitud_id = $1', [id]);
      await insertarDocumentos(db, id, validos);
      await evento(db, id, f.estado, 'enviada', { monto: d.monto_solicitado });
      await publicar(db, r.rows[0]!);
      return resultado(r.rows[0]!);
    },

    async insertarSinValidar(db, actor, d) {
      const f = await insertar(db, actor, d, 'enviada', null);
      await evento(db, d.id, null, 'enviada', { monto: d.monto_solicitado });
      await publicar(db, f);
      return f.id;
    },
  };
}
