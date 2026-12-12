import type { z } from 'zod';
import { solicitudInvalida } from './errores.js';

/** Valida con zod. El mensaje lista campos, nunca los valores recibidos. */
export function parsear<T extends z.ZodType>(esquema: T, datos: unknown): z.infer<T> {
  const r = esquema.safeParse(datos);
  if (!r.success) {
    const campos = [...new Set(r.error.issues.map((i) => i.path.join('.') || '(cuerpo)'))].join(', ');
    throw solicitudInvalida(`Campos inválidos: ${campos}`);
  }
  return r.data;
}
