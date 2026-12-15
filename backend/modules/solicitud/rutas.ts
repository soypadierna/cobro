import { z } from 'zod';
import { ESTADOS, ErrorContrato, SolicitudNoEncontrada, type FastifyInstance, type ModuleContext } from '../../core/src/sdk.js';
import { esquemaCedula, esquemaEnvio } from './datos.js';
import { tieneMetadatos, tipoImagen } from './imagen.js';
import { ErrorDocumentoNoCoincide, type Actor, type ServicioSolicitudes } from './servicio.js';

const CREAR = 'solicitud.crear';
const CORREGIR = 'solicitud.corregir';
const VER_PROPIAS = 'solicitud.ver_propias';
const VER_TODAS = 'solicitud.ver_todas';

const esquemaId = z.object({ id: z.uuid() });
const esquemaCedulaActiva = z.object({
  cedula: esquemaCedula,
  excluir: z.uuid().nullable().default(null),
});
const esquemaLista = z.object({
  estado: z.enum(ESTADOS as [string, ...string[]]).optional(),
  limite: z.coerce.number().int().min(1).max(200).default(50),
});

class Invalida extends ErrorContrato {
  constructor(mensaje: string) {
    super('solicitud_invalida', mensaje, 400);
  }
}

/** Valida con zod; el mensaje lista campos, nunca los valores recibidos. */
function parsear<T extends z.ZodType>(esquema: T, datos: unknown): z.infer<T> {
  const r = esquema.safeParse(datos);
  if (!r.success) {
    throw new Invalida(`Campos inválidos: ${[...new Set(r.error.issues.map((i) => i.path.join('.') || '(cuerpo)'))].join(', ')}`);
  }
  return r.data;
}

const bigintAJson = (v: bigint | null) => (v === null ? null : v.toString());

export function rutasSolicitud(app: FastifyInstance, ctx: ModuleContext, servicio: ServicioSolicitudes): void {
  const actor = (req: { sesion?: { usuarioId: string; dispositivoId: string } }): Actor => ({
    usuarioId: req.sesion!.usuarioId,
    dispositivoId: req.sesion!.dispositivoId,
  });
  const veTodas = (req: { sesion?: { permisos: Set<string> } }) => req.sesion!.permisos.has(VER_TODAS);

  /** Config que la app necesita para armar el formulario (sin datos personales). */
  app.get('/config', { preHandler: ctx.requierePermiso([CREAR, CORREGIR]) }, async (req) =>
    ctx.conTransaccion(req, async (db) => {
      const { moneda } = await ctx.configCliente(db);
      return { ...(await servicio.config(db)), moneda };
    }),
  );

  /**
   * Frente y reverso de documentos distintos: el envío se deshizo, pero el intento queda en la
   * auditoría (en su propia transacción, sin valores).
   */
  async function auditandoNoCoincide<T>(req: Parameters<typeof ctx.conTransaccion>[0], fn: () => Promise<T>): Promise<T> {
    try {
      return await fn();
    } catch (e) {
      if (e instanceof ErrorDocumentoNoCoincide) {
        await ctx.conTransaccion(req, (db) =>
          ctx.auditarLectura(db, { entidad: 'solicitudes', entidadId: e.solicitudId, accion: 'documento_no_coincide' }),
        );
      }
      throw e;
    }
  }

  /**
   * Paso 1 de "Nueva solicitud": ¿la cédula ya tiene una solicitud activa? La cédula va en el
   * cuerpo (nunca en la URL). Responde solo sí o no, como el rechazo `solicitud_duplicada`.
   */
  app.post('/cedula-activa', { preHandler: ctx.requierePermiso([CREAR, CORREGIR]) }, async (req) => {
    const { cedula, excluir } = parsear(esquemaCedulaActiva, req.body);
    return ctx.conTransaccion(req, async (db) => ({ activa: await servicio.cedulaActiva(db, cedula, excluir) }));
  });

  app.post('/solicitudes', { preHandler: ctx.requierePermiso(CREAR) }, async (req, reply) => {
    const d = parsear(esquemaEnvio, req.body);
    const r = await auditandoNoCoincide(req, () =>
      ctx.conTransaccion(req, (db) => servicio.enviar(db, actor(req), d, 'online')),
    );
    return reply.code(201).send(r);
  });

  app.post('/solicitudes/:id/reenviar', { preHandler: ctx.requierePermiso(CORREGIR) }, async (req) => {
    const { id } = parsear(esquemaId, req.params);
    const d = parsear(esquemaEnvio, req.body);
    return auditandoNoCoincide(req, () => ctx.conTransaccion(req, (db) => servicio.reenviar(db, actor(req), id, d, 'online')));
  });

  app.get('/solicitudes', { preHandler: ctx.requierePermiso([VER_PROPIAS, VER_TODAS]) }, async (req) => {
    const q = parsear(esquemaLista, req.query);
    return ctx.conTransaccion(req, async (db) => {
      const r = await db.query<{
        id: string;
        estado: string;
        nombres: string;
        apellidos: string;
        monto_solicitado: string;
        monto_aprobado: string | null;
        motivo: string | null;
        version: number;
        creado: Date;
        actualizado: Date;
      }>(
        `SELECT id, estado, nombres, apellidos, monto_solicitado, monto_aprobado, motivo, version, creado, actualizado
           FROM solicitudes
          WHERE ($1::text IS NULL OR estado = $1) AND ($2 OR creado_por = $3)
          ORDER BY actualizado DESC, id DESC LIMIT $4`,
        [q.estado ?? null, veTodas(req), req.sesion!.usuarioId, q.limite],
      );
      return { solicitudes: r.rows };
    });
  });

  app.get('/solicitudes/:id', { preHandler: ctx.requierePermiso([VER_PROPIAS, VER_TODAS]) }, async (req) => {
    const { id } = parsear(esquemaId, req.params);
    return ctx.conTransaccion(req, async (db) => {
      const d = await servicio.contrato.obtener(db, id);
      // Sin ver_todas, una solicitud ajena "no existe" (no se revela que existe).
      if (!veTodas(req) && d.creadoPor !== req.sesion!.usuarioId) throw new SolicitudNoEncontrada();
      await ctx.auditarLectura(db, { entidad: 'solicitudes', entidadId: id, accion: 'lectura.solicitud' });
      return {
        ...d,
        montoSolicitado: bigintAJson(d.montoSolicitado),
        montoAprobado: bigintAJson(d.montoAprobado),
        eventos: d.eventos.map((e) => ({ ...e, monto: bigintAJson(e.monto) })),
      };
    });
  });

  // Sube un documento con el id generado en la app (UUIDv7): repetir la subida es idempotente.
  app.put('/documentos/:id', { preHandler: ctx.requierePermiso([CREAR, CORREGIR]) }, async (req, reply) => {
    const { id } = parsear(esquemaId, req.params);
    const parte = await req.file({ limits: { fileSize: ctx.config.MAX_UPLOAD_BYTES, files: 1 } });
    if (!parte) throw new Invalida('Falta el archivo');
    const contenido = await parte.toBuffer();
    if (parte.file.truncated) throw new ErrorContrato('archivo_muy_grande', 'El archivo es muy grande', 413);
    const mime = tipoImagen(contenido);
    if (!mime) throw new ErrorContrato('tipo_no_permitido', 'Solo se aceptan imágenes JPEG, PNG o WebP', 415);
    if (tieneMetadatos(contenido, mime)) {
      throw new ErrorContrato('imagen_con_metadatos', 'La imagen trae metadatos (EXIF/XMP); vuelve a capturarla', 422);
    }
    const r = await ctx.conTransaccion(req, (db) =>
      ctx.archivos.guardar(db, { id, mime, contenido, creadoPor: req.sesion!.usuarioId }),
    );
    return reply.code(r.nuevo ? 201 : 200).send({ id: r.id, sha256: r.sha256, tamano: r.tamano });
  });

  // Imagen de un documento: solo con permiso sobre la solicitud, y la lectura queda auditada.
  app.get('/documentos/:id/contenido', { preHandler: ctx.requierePermiso([VER_PROPIAS, VER_TODAS]) }, async (req, reply) => {
    const { id } = parsear(esquemaId, req.params);
    const archivo = await ctx.conTransaccion(req, async (db) => {
      const r = await db.query<{ creado_por: string }>(
        `SELECT s.creado_por FROM solicitud_documentos d JOIN solicitudes s ON s.id = d.solicitud_id WHERE d.id = $1`,
        [id],
      );
      const f = r.rows[0];
      if (!f || (!veTodas(req) && f.creado_por !== req.sesion!.usuarioId)) throw new SolicitudNoEncontrada();
      const a = await ctx.archivos.leer(db, id);
      if (!a) throw new SolicitudNoEncontrada();
      await ctx.auditarLectura(db, { entidad: 'solicitud_documentos', entidadId: id, accion: 'lectura.imagen' });
      return a;
    });
    return reply
      .header('Content-Type', archivo.mime)
      .header('Cache-Control', 'no-store')
      .header('Content-Disposition', 'attachment')
      .header('X-Content-SHA256', archivo.sha256)
      .send(archivo.contenido);
  });

  // Reenvía una imagen al servicio interno de OCR. No se guarda ni se registra nada del contenido.
  async function reenviarOcr(req: { file: (o: object) => Promise<{ toBuffer: () => Promise<Buffer> } | undefined> }, ruta: string) {
    const parte = await req.file({ limits: { fileSize: ctx.config.MAX_UPLOAD_BYTES, files: 1 } });
    if (!parte) throw new Invalida('Falta el archivo');
    const contenido = await parte.toBuffer();
    const mime = tipoImagen(contenido);
    if (!mime) throw new ErrorContrato('tipo_no_permitido', 'Solo se aceptan imágenes JPEG, PNG o WebP', 415);
    try {
      return await fetch(new URL(ruta, ctx.config.OCR_URL), {
        method: 'POST',
        headers: { 'Content-Type': mime },
        body: contenido,
        signal: AbortSignal.timeout(45_000),
      });
    } catch {
      throw new ErrorContrato('ocr_no_disponible', 'El servicio de OCR no está disponible', 502);
    }
  }

  // OCR y códigos de barras en el servidor (Windows).
  app.post('/ocr', { preHandler: ctx.requierePermiso([CREAR, CORREGIR]) }, async (req) => {
    const r = await reenviarOcr(req, '/procesar');
    if (!r.ok) throw new ErrorContrato('ocr_no_disponible', 'El servicio de OCR no pudo procesar la imagen', 502);
    return r.json();
  });

  // Preparación del documento en el servidor (Windows): recorte, perspectiva y orientación (ADR-021).
  app.post('/preparar', { preHandler: ctx.requierePermiso([CREAR, CORREGIR]) }, async (req) => {
    const r = await reenviarOcr(req, '/preparar');
    if (r.status === 422) throw new ErrorContrato('documento_no_detectado', 'No se detectó un documento en la imagen', 422);
    if (!r.ok) throw new ErrorContrato('ocr_no_disponible', 'El servicio de OCR no pudo preparar la imagen', 502);
    return r.json();
  });
}
