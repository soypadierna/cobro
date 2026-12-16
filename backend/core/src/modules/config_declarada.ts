import { z } from 'zod';

/**
 * Configuración por módulo con esquema declarativo (ADR-022). Cada módulo declara sus campos
 * con un tipo zod y metadatos de UI; el core valida, completa los valores por defecto, la
 * describe para un editor (GET /config/modulos) y decide quién puede editar cada campo.
 */

/** Control con el que se edita el campo. */
export type ControlConfig = 'lista' | 'numero' | 'moneda' | 'seleccion' | 'interruptor' | 'texto';

/** Quién puede cambiar el campo: el jefe del cliente (PUT /config/modulos/:id) o solo la plataforma. */
export type EditorConfig = 'jefe' | 'superadmin';

export interface MetaCampoConfig {
  etiqueta: string;
  descripcion: string;
  control: ControlConfig;
  editor: EditorConfig;
  /** Valor si el cliente no lo define. Sin él, el campo es obligatorio (o opcional si su tipo lo es). */
  defecto?: unknown;
  /** Para "seleccion": opciones fijas, o el campo (una lista) cuyo valor las da. */
  opciones?: readonly string[] | { campo: string };
}

export interface CampoDescrito extends MetaCampoConfig {
  clave: string;
  valor: unknown;
  /** Opciones ya resueltas (para "seleccion"). */
  opciones?: readonly string[];
  /** true si quien pregunta puede cambiarlo. */
  editable: boolean;
}

/** Una regla entre campos: devuelve null si se cumple, o el campo y el mensaje (sin valores). */
export type ReglaConfig<T> = (c: T) => { campo: string; mensaje: string } | null;

export interface ConfigDeclarada<T extends Record<string, unknown> = Record<string, unknown>> {
  readonly campos: Readonly<Record<string, MetaCampoConfig>>;
  /** Valida (estricto: sin claves desconocidas), completa los defectos y aplica las reglas. */
  validar(config: unknown): T;
  /** Campos con su valor actual, en el orden declarado. */
  describir(config: Record<string, unknown>, puedeEditar: (editor: EditorConfig) => boolean): CampoDescrito[];
}

/** Error de validación: lista campos y motivos, nunca los valores recibidos. */
export class ConfigInvalida extends Error {
  constructor(readonly campos: string[], mensaje: string) {
    super(mensaje);
  }
}

/**
 * Declara la config de un módulo. [forma]: un z.object (sin defectos ni refinamientos); [meta]:
 * los metadatos de cada clave (los mismos que la forma, ni una más ni una menos). [retirados]: claves
 * que el módulo ya no usa; una config guardada que todavía las traiga se valida sin ellas.
 */
export function declararConfig<S extends z.ZodRawShape>(
  forma: z.ZodObject<S>,
  meta: { [K in keyof S]: MetaCampoConfig },
  reglas: ReglaConfig<z.infer<z.ZodObject<S>>>[] = [],
  retirados: readonly string[] = [],
): ConfigDeclarada<z.infer<z.ZodObject<S>>> {
  const claves = Object.keys(forma.shape);
  const sobran = Object.keys(meta).filter((k) => !claves.includes(k));
  const faltan = claves.filter((k) => !(k in meta));
  if (sobran.length || faltan.length) {
    throw new Error(`Config declarada inconsistente: sin metadatos [${faltan.join(', ')}], sin tipo [${sobran.join(', ')}]`);
  }
  const conDefectos: Record<string, z.ZodType> = {};
  for (const k of claves) {
    const tipo = forma.shape[k] as z.ZodType;
    const m = meta[k as keyof S];
    conDefectos[k] = m.defecto === undefined ? tipo : tipo.default(m.defecto as never);
    if (m.control === 'seleccion' && !m.opciones) throw new Error(`Config declarada: "${k}" es selección sin opciones`);
  }
  const esquema = z.object(conDefectos).strict();

  return {
    campos: meta,
    validar(config) {
      const sinRetirados =
        retirados.length && typeof config === 'object' && config !== null && !Array.isArray(config)
          ? Object.fromEntries(Object.entries(config).filter(([k]) => !retirados.includes(k)))
          : config;
      const r = esquema.safeParse(sinRetirados);
      if (!r.success) {
        const campos = [...new Set(r.error.issues.map((i) => i.path.join('.') || '(config)'))];
        throw new ConfigInvalida(campos, r.error.issues.map((i) => `${i.path.join('.') || '(config)'} ${i.message}`).join('; '));
      }
      const c = r.data as z.infer<z.ZodObject<S>>;
      for (const regla of reglas) {
        const f = regla(c);
        if (f) throw new ConfigInvalida([f.campo], `${f.campo} ${f.mensaje}`);
      }
      // Una selección con opciones de otro campo debe ser una de ellas.
      for (const k of claves) {
        const m = meta[k as keyof S];
        const v = (c as Record<string, unknown>)[k];
        if (m.control !== 'seleccion' || v === undefined || v === null) continue;
        const opciones = resolverOpciones(m, c as Record<string, unknown>);
        if (!opciones.includes(v as string)) throw new ConfigInvalida([k], `${k} debe ser una de las opciones`);
      }
      return c;
    },
    describir(config, puedeEditar) {
      return claves.map((k) => {
        const m = meta[k as keyof S];
        return {
          ...m,
          clave: k,
          valor: config[k] ?? m.defecto ?? null,
          ...(m.opciones ? { opciones: resolverOpciones(m, config) } : {}),
          editable: puedeEditar(m.editor),
        };
      });
    },
  };
}

function resolverOpciones(m: MetaCampoConfig, config: Record<string, unknown>): readonly string[] {
  if (!m.opciones) return [];
  if (Array.isArray(m.opciones)) return m.opciones;
  const v = config[(m.opciones as { campo: string }).campo];
  return Array.isArray(v) ? v.map(String) : [];
}
