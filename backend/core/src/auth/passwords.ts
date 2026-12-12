import { hash, verify } from '@node-rs/argon2';

// Argon2id (algoritmo por defecto de @node-rs/argon2). Parámetros OWASP 2024: m=19 MiB, t=2, p=1.
const OPCIONES = { memoryCost: 19_456, timeCost: 2, parallelism: 1 } as const;

export function hashPassword(password: string): Promise<string> {
  return hash(password, OPCIONES);
}

export async function verificarPassword(hashGuardado: string, password: string): Promise<boolean> {
  try {
    return await verify(hashGuardado, password);
  } catch {
    return false;
  }
}

let hashFicticio: Promise<string> | undefined;
/** Hash para verificar cuando el usuario no existe: iguala el tiempo de respuesta. */
export function hashParaUsuarioInexistente(): Promise<string> {
  hashFicticio ??= hashPassword('usuario-inexistente-tiempo-constante');
  return hashFicticio;
}

export function validarFortaleza(password: string): string | null {
  if (password.length < 12) return 'La contraseña debe tener al menos 12 caracteres';
  if (password.length > 256) return 'La contraseña es demasiado larga';
  return null;
}
