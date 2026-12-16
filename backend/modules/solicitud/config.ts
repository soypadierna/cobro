import { z } from 'zod';
import { declararConfig, type MetaCampoConfig } from '../../core/src/sdk.js';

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

/** Tipo de cada campo de modulos.solicitud.config (los metadatos y defectos van en META). */
const forma = z.object({
  metodos: z.array(z.string().trim().min(1).max(40)).min(1),
  metodo_por_defecto: z.string().trim().min(1).max(40).optional(),
  identificaciones: z.partialRecord(tipoIdentificacion, z.array(tipoDocumento).min(1)),
  documentos_opcionales: z.array(tipoDocumento),
  monto_minimo: z.number().int().positive(),
  monto_maximo: z.number().int().positive(),
  pais_documento: z.enum(['CO', 'CR']),
  pais_telefono: z.enum(['CO', 'CR']),
  max_fiadores: z.number().int().min(0).max(5),
  notas_rapidas: z.array(z.string().trim().min(1).max(60)).max(12),
  consentimiento_version: z.string().regex(/^[\w.\-]{1,40}$/),
  consentimiento_texto: z.string().trim().min(20).max(1000),
});

/** Metadatos de UI de cada campo (ADR-022). `superadmin`: solo la plataforma (yaml del cliente). */
const META = {
  metodos: {
    etiqueta: 'Métodos de desembolso',
    descripcion: 'Formas en que se entrega el dinero; el analista elige una en cada solicitud.',
    control: 'lista',
    editor: 'jefe',
  },
  metodo_por_defecto: {
    etiqueta: 'Método por defecto',
    descripcion: 'Viene elegido en cada solicitud nueva. Debe ser uno de los métodos.',
    control: 'seleccion',
    editor: 'jefe',
    opciones: { campo: 'metodos' },
  },
  identificaciones: {
    etiqueta: 'Documentos de identidad',
    descripcion: 'Tipos de identificación admitidos y las imágenes que pide cada uno.',
    control: 'lista',
    editor: 'superadmin',
  },
  documentos_opcionales: {
    etiqueta: 'Documentos opcionales',
    descripcion: 'Otras imágenes que se pueden adjuntar a una solicitud.',
    control: 'lista',
    editor: 'superadmin',
    defecto: [],
  },
  monto_minimo: {
    etiqueta: 'Monto mínimo',
    descripcion: 'Monto más bajo que se puede solicitar, en la moneda del cliente.',
    control: 'moneda',
    editor: 'jefe',
  },
  monto_maximo: {
    etiqueta: 'Monto máximo',
    descripcion: 'Monto más alto que se puede solicitar, en la moneda del cliente.',
    control: 'moneda',
    editor: 'jefe',
  },
  pais_documento: {
    etiqueta: 'País del documento',
    descripcion: 'Define cómo se leen y validan los documentos de identidad.',
    control: 'seleccion',
    editor: 'superadmin',
    opciones: ['CO', 'CR'],
  },
  pais_telefono: {
    etiqueta: 'País del teléfono',
    descripcion: 'Prefijo y formato por defecto del teléfono del solicitante.',
    control: 'seleccion',
    editor: 'jefe',
    opciones: ['CO', 'CR'],
  },
  max_fiadores: {
    etiqueta: 'Máximo de fiadores',
    descripcion: 'Cuántos fiadores se pueden añadir a una solicitud (0: sin fiadores).',
    control: 'numero',
    editor: 'jefe',
    defecto: 2,
  },
  notas_rapidas: {
    etiqueta: 'Frases rápidas de la nota',
    descripcion: 'Frases que el analista agrega a la nota con un toque.',
    control: 'lista',
    editor: 'jefe',
    defecto: ['Negocio propio', 'Referido', 'Cliente de la ruta'],
  },
  consentimiento_version: {
    etiqueta: 'Versión del consentimiento',
    descripcion: 'Se guarda con cada solicitud. Cámbiala siempre que cambie el texto.',
    control: 'texto',
    editor: 'superadmin',
    defecto: '2026-12',
  },
  consentimiento_texto: {
    etiqueta: 'Texto del consentimiento',
    descripcion: 'Se muestra antes de enviar; enviar equivale a aceptarlo.',
    control: 'texto',
    editor: 'superadmin',
    defecto:
      'Al enviar, el solicitante autoriza el tratamiento de sus datos personales y la consulta de su información para estudiar esta solicitud de crédito.',
  },
} as const satisfies Record<keyof typeof forma.shape, MetaCampoConfig>;

/** clients/<slug>.yaml → modulos.solicitud.config, editable después con PUT /config/modulos/solicitud. */
export const configDeclarada = declararConfig(forma, META, [
  (c) => (c.monto_minimo <= c.monto_maximo ? null : { campo: 'monto_minimo', mensaje: 'no puede superar monto_maximo' }),
  (c) =>
    Object.keys(c.identificaciones).length > 0
      ? null
      : { campo: 'identificaciones', mensaje: 'debe admitir al menos un tipo de identificación' },
  (c) =>
    Object.keys(c.identificaciones).every((t) => IDENTIFICACIONES_PAIS[c.pais_documento].includes(t as TipoIdentificacion))
      ? null
      : { campo: 'identificaciones', mensaje: 'tipo de identificación no admitido para pais_documento' },
  (c) =>
    c.documentos_opcionales.some((d) => documentosIdentificacion(c).includes(d))
      ? { campo: 'documentos_opcionales', mensaje: 'un tipo no puede ser de identificación y opcional a la vez' }
      : null,
]);

/** Todas las imágenes de identificación de la config (de cualquier tipo). */
export function documentosIdentificacion(c: { identificaciones: Partial<Record<TipoIdentificacion, string[]>> }): string[] {
  return [...new Set(Object.values(c.identificaciones).flatMap((v) => v ?? []))];
}

/** Formato del número por país y tipo (sin espacios ni signos). */
export function formatoIdentificacion(pais: 'CO' | 'CR', tipo: TipoIdentificacion): RegExp {
  if (pais === 'CR') return tipo === 'dimex' ? /^1\d{10,11}$/ : /^[1-9]\d{8}$/;
  return /^\d{6,10}$/;
}

export type ConfigSolicitud = ReturnType<typeof configDeclarada.validar>;

export function validarConfig(config: unknown): ConfigSolicitud {
  return configDeclarada.validar(config);
}
