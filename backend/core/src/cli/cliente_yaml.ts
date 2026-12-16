import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { parse } from 'yaml';
import { z } from 'zod';
import type { ConfigMigrador } from '../config.js';
import type { DatosTenant, ModuloTenant } from '../db/provision.js';
import { validarSlug } from '../db/tenants.js';
import type { ModuloBackend, ModuloCatalogo } from '../modules/tipos.js';

/** Lo que el migrador necesita de clients/<slug>.yaml (el build tool valida el resto). */
const esquemaYaml = z.object({
  slug: z.string(),
  app_name: z.string().min(1),
  moneda: z.object({
    codigo: z.string().regex(/^[A-Z]{3}$/, 'código ISO 4217 en mayúsculas (p. ej. COP)'),
    decimales: z.number().int().min(0).max(4),
  }),
  modules: z.array(z.string()).default([]),
  modulos: z.record(z.string(), z.object({ config: z.record(z.string(), z.unknown()).default({}) })).default({}),
});

/**
 * Lee clients/<slug>.yaml y lo traduce a lo que se escribe en la base de control: nombre,
 * moneda y los módulos aprobados con su config validada por el propio módulo.
 * Falla con un mensaje claro (sin datos sensibles) si algo no cuadra.
 */
export function leerCliente(
  cfg: Pick<ConfigMigrador, 'CLIENTES_DIR'>,
  slug: string,
  catalogo: ModuloCatalogo[],
  backends: Record<string, ModuloBackend>,
  modulosExplicitos?: string[],
): DatosTenant {
  validarSlug(slug);
  const ruta = join(cfg.CLIENTES_DIR, `${slug}.yaml`);
  if (!existsSync(ruta)) throw new Error(`No existe clients/${slug}.yaml (CLIENTES_DIR=${cfg.CLIENTES_DIR})`);
  const r = esquemaYaml.safeParse(parse(readFileSync(ruta, 'utf8')));
  if (!r.success) {
    const campos = r.error.issues.map((i) => `${i.path.join('.')}: ${i.message}`).join('; ');
    throw new Error(`clients/${slug}.yaml inválido: ${campos}`);
  }
  const y = r.data;
  if (y.slug !== slug) throw new Error(`clients/${slug}.yaml declara slug "${y.slug}"`);

  const porPaquete = new Map(catalogo.map((m) => [m.paquete, m]));
  const porId = new Map(catalogo.map((m) => [m.id, m]));
  let elegidos: ModuloCatalogo[];
  if (modulosExplicitos) {
    const faltan = modulosExplicitos.filter((id) => !porId.has(id));
    if (faltan.length) throw new Error(`Módulos desconocidos en este servidor: ${faltan.join(', ')}`);
    elegidos = modulosExplicitos.map((id) => porId.get(id)!);
  } else {
    const faltan = y.modules.filter((p) => !porPaquete.has(p));
    if (faltan.length) {
      throw new Error(`Módulos de clients/${slug}.yaml que este build no trae: ${faltan.join(', ')}. Regenera con tools/build_client y reconstruye la imagen.`);
    }
    elegidos = y.modules.map((p) => porPaquete.get(p)!);
  }
  const ids = elegidos.map((m) => m.id);
  for (const m of elegidos) {
    const sinDep = m.dependsOn.filter((d) => !ids.includes(d));
    if (sinDep.length) throw new Error(`El módulo "${m.id}" depende de: ${sinDep.join(', ')}`);
  }
  const provistos = new Set(elegidos.flatMap((m) => m.proveeBackend ?? []));
  for (const m of elegidos) {
    const sinProveedor = (m.requiereBackend ?? []).filter((c) => !provistos.has(c));
    if (sinProveedor.length) throw new Error(`El módulo "${m.id}" requiere contratos de backend sin proveedor: ${sinProveedor.join(', ')}`);
  }
  const sobran = Object.keys(y.modulos).filter((id) => !ids.includes(id));
  if (sobran.length) throw new Error(`clients/${slug}.yaml trae config de módulos no aprobados: ${sobran.join(', ')}`);

  const modulos: ModuloTenant[] = elegidos.map((m) => {
    const cruda = y.modulos[m.id]?.config ?? {};
    const b = backends[m.id];
    const validar = b?.config ? (c: unknown) => b.config!.validar(c) : b?.validarConfig;
    let config: Record<string, unknown> = cruda;
    if (validar) {
      try {
        config = validar(cruda);
      } catch (e) {
        throw new Error(`clients/${slug}.yaml → modulos.${m.id}.config: ${(e as Error).message}`);
      }
    }
    return { modulo: m, config };
  });
  return { slug, nombre: y.app_name, moneda: y.moneda, modulos };
}
