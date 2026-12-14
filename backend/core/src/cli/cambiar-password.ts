/**
 * cambiar-password <slug> <usuario> — cambia la contraseña de un usuario. La nueva contraseña
 * se lee de COBRO_PASSWORD (nunca de los argumentos: quedarían en el historial y en ps).
 * Corre con el rol migrador. No revoca sesiones; para eso, revoca los dispositivos.
 */
import { hashPassword, validarFortaleza } from '../auth/passwords.js';
import { cargarConfigMigrador } from '../config.js';
import { cambiarPasswordUsuario } from '../db/provision.js';

async function main(): Promise<void> {
  const [slug, usuario] = process.argv.slice(2);
  if (!slug || !usuario) throw new Error('Uso: COBRO_PASSWORD=... cambiar-password <slug> <usuario>');
  const password = process.env.COBRO_PASSWORD;
  if (!password) throw new Error('Falta la variable COBRO_PASSWORD');
  const debil = validarFortaleza(password);
  if (debil) throw new Error(debil);
  const ok = await cambiarPasswordUsuario(cargarConfigMigrador(), slug, usuario, await hashPassword(password));
  if (!ok) throw new Error(`El usuario "${usuario}" no existe en "${slug}"`);
  console.log(`Contraseña de "${usuario}" en "${slug}" actualizada.`);
}

main().catch((e: Error) => {
  console.error(`Error: ${e.message}`);
  process.exit(1);
});
