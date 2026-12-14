/**
 * actualizar-cliente <slug> — aplica clients/<slug>.yaml a un cliente existente: nombre,
 * moneda, módulos (los nuevos se migran; los quitados quedan deshabilitados) y la config de
 * cada módulo (tenant_modules.config). Corre con el rol migrador (ADR-014).
 */
import { catalogoModulos, modulosBackend } from '../../modules.generated.js';
import { cargarConfigMigrador } from '../config.js';
import { actualizarTenant, asegurarControl } from '../db/provision.js';
import { leerCliente } from './cliente_yaml.js';

async function main(): Promise<void> {
  const slug = process.argv[2];
  if (!slug) throw new Error('Uso: actualizar-cliente <slug>');
  const cfg = cargarConfigMigrador();
  const datos = leerCliente(cfg, slug, catalogoModulos, modulosBackend);
  await asegurarControl(cfg);
  const aplicadas = await actualizarTenant(cfg, datos);
  console.log(`Cliente "${slug}" actualizado (${datos.nombre}, ${datos.moneda.codigo}).`);
  console.log(`Módulos habilitados: ${datos.modulos.map((m) => m.modulo.id).join(', ') || '(ninguno)'}`);
  console.log(`Migraciones aplicadas: ${aplicadas.length}`);
  console.log('La API toma los cambios en menos de 30 s (caché de control).');
}

main().catch((e: Error) => {
  console.error(`Error: ${e.message}`);
  process.exit(1);
});
