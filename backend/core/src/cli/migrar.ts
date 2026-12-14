/**
 * migrar — migra la base de control y la de cada cliente (core + módulos habilitados) y
 * re-deriva las contraseñas de los roles. Corre con el rol migrador, nunca dentro de la API
 * (ADR-014). En docker: infra/scripts/migrar.sh
 */
import { catalogoModulos } from '../../modules.generated.js';
import { cargarConfigMigrador } from '../config.js';
import { migrarTodo } from '../db/provision.js';

try {
  const aplicadas = await migrarTodo(cargarConfigMigrador(), catalogoModulos);
  console.log(aplicadas.length ? aplicadas.join('\n') : 'Sin migraciones pendientes.');
} catch (e) {
  console.error(`Error: ${(e as Error).message}`);
  process.exit(1);
}
