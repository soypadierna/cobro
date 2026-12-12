import type pg from 'pg';
import { z } from 'zod';
import { hashParaUsuarioInexistente, verificarPassword } from './passwords.js';

/**
 * Método de autenticación intercambiable (ADR-005). La emisión de tokens, los dispositivos y
 * los permisos no dependen del método: cambiarlo no toca los módulos.
 */
export interface AuthProvider {
  readonly metodo: string;
  readonly credenciales: z.ZodType;
  /** Devuelve el id del usuario autenticado, o null. Nunca revela por qué falló. */
  autenticar(db: pg.ClientBase, credenciales: unknown): Promise<string | null>;
}

const credencialesPassword = z.object({
  usuario: z.string().min(1).max(100),
  contrasena: z.string().min(1).max(256),
});

/** Provisional: usuario + contraseña con argon2id. */
export class PasswordAuthProvider implements AuthProvider {
  readonly metodo = 'password';
  readonly credenciales = credencialesPassword;

  async autenticar(db: pg.ClientBase, credenciales: unknown): Promise<string | null> {
    const { usuario, contrasena } = credencialesPassword.parse(credenciales);
    const r = await db.query<{ id: string; password_hash: string; activo: boolean }>(
      'SELECT id, password_hash, activo FROM usuarios WHERE usuario = $1',
      [usuario.toLowerCase()],
    );
    const fila = r.rows[0];
    const ok = await verificarPassword(fila?.password_hash ?? (await hashParaUsuarioInexistente()), contrasena);
    if (!fila || !ok || !fila.activo) return null;
    return fila.id;
  }
}
