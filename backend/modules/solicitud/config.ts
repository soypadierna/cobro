import { z } from 'zod';

export const tipoDocumento = z.string().regex(/^[a-z][a-z0-9_]{1,40}$/, 'tipo de documento inválido');

/** clients/<slug>.yaml → modulos.solicitud.config. */
export const esquemaConfig = z
  .object({
    metodos: z.array(z.string().trim().min(1).max(40)).min(1),
    documentos_requeridos: z.array(tipoDocumento).min(1),
    documentos_opcionales: z.array(tipoDocumento).default([]),
    /** Enteros en la unidad mínima de la moneda del cliente. */
    monto_minimo: z.number().int().positive(),
    monto_maximo: z.number().int().positive(),
    /** País del documento de identidad: elige el extractor (ExtractorDocumento) en la app. */
    pais_documento: z.enum(['CO', 'CR']),
    /** País por defecto del teléfono del solicitante (prefijo y validación). */
    pais_telefono: z.enum(['CO', 'CR']),
  })
  .strict()
  .refine((c) => c.monto_minimo <= c.monto_maximo, { message: 'no puede superar monto_maximo', path: ['monto_minimo'] })
  .refine((c) => !c.documentos_opcionales.some((d) => c.documentos_requeridos.includes(d)), {
    message: 'un tipo no puede ser requerido y opcional a la vez',
    path: ['documentos_opcionales'],
  });

export type ConfigSolicitud = z.infer<typeof esquemaConfig>;

export function validarConfig(config: unknown): ConfigSolicitud {
  const r = esquemaConfig.safeParse(config);
  if (!r.success) {
    throw new Error(r.error.issues.map((i) => `${i.path.join('.') || '(config)'} ${i.message}`).join('; '));
  }
  return r.data;
}
