/**
 * actualizar-cliente <slug> [--forzar-config] — aplica clients/<slug>.yaml a un cliente
 * existente: nombre, moneda y módulos (los nuevos se migran con su config como semilla; los
 * quitados quedan deshabilitados). La config de los módulos que ya tenía la edita el cliente
 * (ADR-022): solo se reemplaza con --forzar-config. Corre con el rol migrador (ADR-014).
 */
import { catalogoModulos, modulosBackend } from '../../modules.generated.js';
import { cargarConfigMigrador } from '../config.js';
import { actualizarTenant, asegurarControl } from '../db/provision.js';
import { leerCliente } from './cliente_yaml.js';

async function main(): Promise<void> {
  const args = process.argv.slice(2);
  const forzarConfig = args.includes('--forzar-config');
  const slug = args.find((a) => !a.startsWith('--'));
  const desconocidas = args.filter((a) => a.startsWith('--') && a !== '--forzar-config');
  if (!slug || desconocidas.length) throw new Error('Uso: actualizar-cliente <slug> [--forzar-config]');
  const cfg = cargarConfigMigrador();
  const datos = leerCliente(cfg, slug, catalogoModulos, modulosBackend);
  await asegurarControl(cfg);
  const aplicadas = await actualizarTenant(cfg, datos, { forzarConfig });
  console.log(`Cliente "${slug}" actualizado (${datos.nombre}, ${datos.moneda.codigo}).`);
  console.log(`Módulos habilitados: ${datos.modulos.map((m) => m.modulo.id).join(', ') || '(ninguno)'}`);
  console.log(`Migraciones aplicadas: ${aplicadas.length}`);
  console.log(
    forzarConfig
      ? 'Config de módulos: reemplazada por la del yaml (se borró la editada desde la API).'
      : 'Config de módulos: sin cambios en los que ya estaban (usa --forzar-config para reemplazarla).',
  );
  console.log('La API toma los cambios en menos de 30 s (caché de control).');
}

main().catch((e: Error) => {
  console.error(`Error: ${e.message}`);
  process.exit(1);
});
