/**
 * crear-cliente <slug> [--modulos a,b] [--jefe usuario] [--jefe-nombre "Nombre"]
 *
 * Lee clients/<slug>.yaml (CLIENTES_DIR): nombre, moneda, módulos y su config. Crea la base
 * del cliente y su rol, migra el core y los módulos, y crea el primer usuario "jefe".
 * Corre con el rol migrador (ADR-014). La contraseña del jefe se lee de COBRO_JEFE_PASSWORD;
 * si no existe, se genera una aleatoria y se muestra UNA vez.
 */
import { randomBytes } from 'node:crypto';
import { parseArgs } from 'node:util';
import { catalogoModulos, modulosBackend } from '../../modules.generated.js';
import { hashPassword, validarFortaleza } from '../auth/passwords.js';
import { cargarConfigMigrador } from '../config.js';
import { asegurarControl, crearTenant, insertarUsuario } from '../db/provision.js';
import { leerCliente } from './cliente_yaml.js';

async function main(): Promise<void> {
  const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      modulos: { type: 'string' },
      jefe: { type: 'string', default: 'jefe' },
      'jefe-nombre': { type: 'string', default: 'Jefe' },
    },
  });
  const slug = positionals[0];
  if (!slug) throw new Error('Uso: crear-cliente <slug> [--modulos a,b] [--jefe usuario]');

  const cfg = cargarConfigMigrador();
  const explicitos = values.modulos?.split(',').map((s) => s.trim()).filter(Boolean);
  const datos = leerCliente(cfg, slug, catalogoModulos, modulosBackend, explicitos);

  let password = process.env.COBRO_JEFE_PASSWORD;
  let generada = false;
  if (!password) {
    password = randomBytes(18).toString('base64url');
    generada = true;
  }
  const debil = validarFortaleza(password);
  if (debil) throw new Error(debil);

  await asegurarControl(cfg);
  const aplicadas = await crearTenant(cfg, datos);
  await insertarUsuario(cfg, slug, {
    usuario: values.jefe!,
    nombre: values['jefe-nombre']!,
    rol: 'jefe',
    passwordHash: await hashPassword(password),
  });

  console.log(`Cliente "${slug}" creado (${datos.nombre}, ${datos.moneda.codigo}).`);
  console.log(`Módulos: ${datos.modulos.map((m) => m.modulo.id).join(', ') || '(ninguno)'}`);
  console.log(`Migraciones aplicadas: ${aplicadas.length}`);
  console.log(`Usuario jefe: ${values.jefe}`);
  if (generada) {
    console.log('Contraseña inicial (se muestra solo esta vez, cámbiala):');
    console.log(password);
  }
}

main().catch((e: Error) => {
  console.error(`Error: ${e.message}`);
  process.exit(1);
});
