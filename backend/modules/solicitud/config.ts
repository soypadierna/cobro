import { z } from 'zod';

export const tipoDocumento = z.string().regex(/^[a-z][a-z0-9_]{1,40}$/, 'tipo de documento inválido');

/** Tipos de identificación que reconoce la app (TiposIdentificacion en extractor.dart). */
export const tiposIdentificacion = ['cedula', 'dimex'] as const;
export const tipoIdentificacion = z.enum(tiposIdentificacion);
export type TipoIdentificacion = z.infer<typeof tipoIdentificacion>;

/** Identificaciones admitidas por país del documento (dimex: extranjeros en Costa Rica). */
const IDENTIFICACIONES_PAIS: Record<'CO' | 'CR', readonly TipoIdentificacion[]> = {
  CO: ['cedula'],
  CR: ['cedula', 'dimex'],
};

/** clients/<slug>.yaml → modulos.solicitud.config. */
export const esquemaConfig = z
  .object({
    metodos: z.array(z.string().trim().min(1).max(40)).min(1),
    /** Método preseleccionado en la solicitud; debe ser uno de `metodos`. Sin él, se elige a mano. */
    metodo_por_defecto: z.string().trim().min(1).max(40).optional(),
    /** Tipo de identificación -> imágenes requeridas (p. ej. dimex: solo el frente). */
    identificaciones: z.partialRecord(tipoIdentificacion, z.array(tipoDocumento).min(1)),
    /** Otros documentos que se pueden adjuntar (opcionales). */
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
  .refine((c) => c.metodo_por_defecto === undefined || c.metodos.includes(c.metodo_por_defecto), {
    message: 'debe ser uno de metodos',
    path: ['metodo_por_defecto'],
  })
  .refine((c) => c.monto_minimo <= c.monto_maximo, { message: 'no puede superar monto_maximo', path: ['monto_minimo'] })
  .refine((c) => Object.keys(c.identificaciones).length > 0, {
    message: 'debe admitir al menos un tipo de identificación',
    path: ['identificaciones'],
  })
  .refine(
    (c) => Object.keys(c.identificaciones).every((t) => IDENTIFICACIONES_PAIS[c.pais_documento].includes(t as TipoIdentificacion)),
    { message: 'tipo de identificación no admitido para pais_documento', path: ['identificaciones'] },
  )
  .refine((c) => !c.documentos_opcionales.some((d) => documentosIdentificacion(c).includes(d)), {
    message: 'un tipo no puede ser de identificación y opcional a la vez',
    path: ['documentos_opcionales'],
  });

/** Todas las imágenes de identificación de la config (de cualquier tipo). */
export function documentosIdentificacion(c: { identificaciones: Partial<Record<TipoIdentificacion, string[]>> }): string[] {
  return [...new Set(Object.values(c.identificaciones).flatMap((v) => v ?? []))];
}

/** Formato del número por país y tipo (sin espacios ni signos). */
export function formatoIdentificacion(pais: 'CO' | 'CR', tipo: TipoIdentificacion): RegExp {
  if (pais === 'CR') return tipo === 'dimex' ? /^1\d{10,11}$/ : /^[1-9]\d{8}$/;
  return /^\d{6,10}$/;
}

export type ConfigSolicitud = z.infer<typeof esquemaConfig>;

export function validarConfig(config: unknown): ConfigSolicitud {
  const r = esquemaConfig.safeParse(config);
  if (!r.success) {
    throw new Error(r.error.issues.map((i) => `${i.path.join('.') || '(config)'} ${i.message}`).join('; '));
  }
  return r.data;
}
