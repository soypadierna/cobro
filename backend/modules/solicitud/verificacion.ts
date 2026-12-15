import type { ModuleContext, Tx } from '../../core/src/sdk.js';
import type { ConfigSolicitud } from './config.js';
import type { DocumentoEnvio } from './datos.js';

/** true: mismo documento; false: no coinciden (número o tipo); null: no se pudo saber. */
export type Coincidencia = boolean | null;

/** Compara las dos imágenes guardadas (frente y reverso). Nunca devuelve los valores leídos. */
export type VerificadorDocumentos = (imagenes: [Buffer, Buffer]) => Promise<Coincidencia>;

/**
 * Verificador del servicio interno `ocr` (POST /comparar, extractor de Costa Rica). Si el servicio
 * no responde no bloquea el envío: la app ya hizo la misma validación y el analista revisa las
 * imágenes (queda auditado como documento_no_verificado).
 */
export function verificadorOcr(ctx: ModuleContext): VerificadorDocumentos {
  return async (imagenes) => {
    try {
      const r = await fetch(new URL('/comparar', ctx.config.OCR_URL), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ imagenes: imagenes.map((b) => b.toString('base64')) }),
        signal: AbortSignal.timeout(90_000),
      });
      if (!r.ok) return null;
      const j = (await r.json()) as { coincide?: unknown };
      return typeof j.coincide === 'boolean' ? j.coincide : null;
    } catch {
      return null;
    }
  };
}

/**
 * Repite en el servidor la validación de la app (ADR-021, P8): el frente y el reverso de la cédula
 * de Costa Rica deben ser del mismo documento. Solo aplica con los dos lados; DIMEX es un solo lado.
 * Devuelve 'no_coincide', 'no_verificado' o null (coinciden, o no aplica).
 */
export async function verificarLados(
  db: Tx,
  ctx: ModuleContext,
  verificar: VerificadorDocumentos,
  cfg: ConfigSolicitud,
  docs: DocumentoEnvio[],
): Promise<'no_coincide' | 'no_verificado' | null> {
  if (cfg.pais_documento !== 'CR') return null;
  const frente = docs.find((d) => d.tipo === 'cedula_frente');
  const reverso = docs.find((d) => d.tipo === 'cedula_reverso');
  if (!frente || !reverso) return null;
  const [a, b] = await Promise.all([ctx.archivos.leer(db, frente.id), ctx.archivos.leer(db, reverso.id)]);
  if (!a || !b) return null;
  const r = await verificar([a.contenido, b.contenido]);
  return r === false ? 'no_coincide' : r === null ? 'no_verificado' : null;
}
