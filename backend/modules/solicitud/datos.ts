import { isValidPhoneNumber } from 'libphonenumber-js/max';
import { z } from 'zod';
import { tipoDocumento, tipoIdentificacion } from './config.js';

/** Documento de una solicitud: el archivo (id) se subió antes con PUT /documentos/:id. */
export const esquemaDocumento = z.object({
  id: z.uuid(),
  tipo: tipoDocumento,
  origen: z.enum(['camara', 'galeria']),
  capturado_at: z.iso.datetime({ offset: true }).nullable(),
  sha256: z.string().regex(/^[0-9a-f]{64}$/),
  ocr_confianza: z.number().min(0).max(1).nullable(),
  gps: z
    .object({
      lat: z.number().min(-90).max(90),
      lon: z.number().min(-180).max(180),
      precision_m: z.number().nonnegative().nullable(),
    })
    .nullable(),
});

/** Número de identificación tal como llega (se normaliza al validar el formato del país). */
export const esquemaCedula = z.string().trim().regex(/^[0-9A-Za-z.\- ]{4,24}$/);

/** Id de un cliente existente (lo define el módulo de clientes). */
const idCliente = z.string().min(1).max(100);

/**
 * Las apps anteriores a ADR-024 mandaban un solo `fiador_cliente_id`; lo que siga en su outbox se
 * lee como `fiadores` de uno (o ninguno).
 */
function fiadoresDeEnvioAnterior(v: unknown): unknown {
  if (typeof v !== 'object' || v === null || 'fiadores' in v || !('fiador_cliente_id' in v)) return v;
  const { fiador_cliente_id: id, ...resto } = v as Record<string, unknown>;
  return { ...resto, fiadores: id === null || id === undefined ? [] : [id] };
}

/** Tipos de teléfono (ADR-027). */
export const tipoTelefono = z.enum(['movil', 'casa', 'trabajo', 'referencia', 'otro']);

/** E.164 (p. ej. +50660000000), válido según los metadatos de libphonenumber para su país. */
const numeroTelefono = z
  .string()
  .regex(/^\+[1-9]\d{6,14}$/)
  .refine((t) => isValidPhoneNumber(t), 'teléfono inválido');

/**
 * Las apps anteriores a ADR-027 mandaban un solo `telefono`; lo que siga en su outbox se lee como
 * `telefonos` de uno (móvil).
 */
function telefonosDeEnvioAnterior(v: unknown): unknown {
  if (typeof v !== 'object' || v === null || 'telefonos' in v || !('telefono' in v)) return v;
  const { telefono, ...resto } = v as Record<string, unknown>;
  return { ...resto, telefonos: [{ tipo: 'movil', numero: telefono }] };
}

/** Lo que la app envía al crear (o corregir) una solicitud, en línea o por /sync/push. */
export const esquemaEnvio = z.preprocess((v) => telefonosDeEnvioAnterior(fiadoresDeEnvioAnterior(v)), z.object({
  id: z.uuid({ version: 'v7' }),
  /** Tipo de identificación del solicitante (ADR-019): define las imágenes requeridas. */
  tipo_identificacion: tipoIdentificacion,
  // Solo clientes nuevos (ADR-018): no hay cliente_id; si la cédula ya es cliente se rechaza.
  cedula: esquemaCedula,
  /** Al menos uno; el primero es el principal (ADR-027). */
  telefonos: z.array(z.object({ tipo: tipoTelefono, numero: numeroTelefono })).min(1).max(10),
  nombres: z.string().trim().min(1).max(80),
  apellidos: z.string().trim().min(1).max(80),
  fecha_nacimiento: z.iso.date(),
  /** Entero en la unidad mínima de la moneda, como texto (sin pérdida de precisión). */
  monto_solicitado: z.string().regex(/^[1-9]\d{0,17}$/),
  metodo: z.string().trim().min(1).max(40),
  /** Clientes fiadores en orden (ADR-024). El máximo lo pone la config (max_fiadores). */
  fiadores: z.array(idCliente).max(10),
  nota: z.string().max(500).nullable(),
  /** Sin casilla (ADR-024): al enviar se acepta el texto mostrado; `version` es la de la config. */
  consentimiento: z.object({
    aceptado: z.literal(true),
    at: z.iso.datetime({ offset: true }),
    version: z.string().regex(/^[\w.\-]{1,40}$/),
  }),
  documentos: z.array(esquemaDocumento).min(1).max(20),
}));

export type Envio = z.infer<typeof esquemaEnvio>;
export type DocumentoEnvio = z.infer<typeof esquemaDocumento>;
