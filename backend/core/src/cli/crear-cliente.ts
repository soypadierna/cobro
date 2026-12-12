/**
 * crear-cliente <slug> [--nombre "Nombre"] [--modulos a,b] [--jefe usuario] [--jefe-nombre "Nombre"]
 *
 * Crea la base del cliente, corre las migraciones del core y de sus módulos habilitados y
 * crea el primer usuario "jefe". La contraseña del jefe se lee de la variable
 * COBRO_JEFE_PASSWORD; si no existe, se genera una aleatoria y se muestra UNA vez.
 * Los módulos por defecto son los de clients/<slug>.yaml (embebidos en modules.generated.ts).
 */
import { randomBytes } from 'node:crypto';
import { parseArgs } from 'node:util';
import { catalogoModulos, modulosPorTenant } from '../../modules.generated.js';
import { hashPassword, validarFortaleza } from '../auth/passwords.js';
import { cargarConfig } from '../config.js';
import { asegurarControl, crearTenant, insertarUsuario } from '../db/provision.js';
import { validarSlug } from '../db/tenants.js';
import type { ModuloCatalogo } from '../modules/tipos.js';

export function resolverModulos(
  slug: string,
  explicitos: string[] | undefined,
  catalogo: ModuloCatalogo[] = catalogoModulos,
  porTenant: Record<string, string[]> = modulosPorTenant,
): ModuloCatalogo[] {
  const ids = explicitos ?? porTenant[slug] ?? [];
  const porId = new Map(catalogo.map((m) => [m.id, m]));
  const faltan = ids.filter((id) => !porId.has(id));
  if (faltan.length) {
    throw new Error(`Módulos desconocidos en este servidor: ${faltan.join(', ')}. Regenera con tools/build_client.`);
  }
  const elegidos = ids.map((id) => porId.get(id)!);
  for (const m of elegidos) {
    const sinDep = m.dependsOn.filter((d) => !ids.includes(d));
    if (sinDep.length) throw new Error(`El módulo "${m.id}" depende de: ${sinDep.join(', ')}`);
  }
  return elegidos;
}

async function main(): Promise<void> {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      nombre: { type: 'string' },
      modulos: { type: 'string' },
      jefe: { type: 'string', default: 'jefe' },
      'jefe-nombre': { type: 'string', default: 'Jefe' },
    },
  });
  const slug = positionals[0];
  if (!slug) throw new Error('Uso: crear-cliente <slug> [--nombre ...] [--modulos a,b] [--jefe usuario]');
  validarSlug(slug);

  const cfg = cargarConfig();
  const explicitos = values.modulos !== undefined ? values.modulos.split(',').map((s) => s.trim()).filter(Boolean) : undefined;
  const modulos = resolverModulos(slug, explicitos);

  let password = process.env.COBRO_JEFE_PASSWORD;
  let generada = false;
  if (!password) {
    password = randomBytes(18).toString('base64url');
    generada = true;
  }
  const debil = validarFortaleza(password);
  if (debil) throw new Error(debil);

  await asegurarControl(cfg);
  const aplicadas = await crearTenant(cfg, { slug, nombre: values.nombre ?? slug, modulos });
  await insertarUsuario(cfg, slug, {
    usuario: values.jefe!,
    nombre: values['jefe-nombre']!,
    rol: 'jefe',
    passwordHash: await hashPassword(password),
  });

  console.log(`Cliente "${slug}" creado.`);
  console.log(`Módulos: ${modulos.map((m) => m.id).join(', ') || '(ninguno)'}`);
  console.log(`Migraciones aplicadas: ${aplicadas.length}`);
  console.log(`Usuario jefe: ${values.jefe}`);
  if (generada) {
    console.log('Contraseña inicial (se muestra solo esta vez, cámbiala):');
    console.log(password);
  }
}

if (import.meta.url === `file://${process.argv[1]}` || process.argv[1]?.endsWith('crear-cliente.js')) {
  main().catch((e: Error) => {
    console.error(`Error: ${e.message}`);
    process.exit(1);
  });
}
