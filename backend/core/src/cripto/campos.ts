import { createCipheriv, createDecipheriv, createHmac, hkdfSync, randomBytes } from 'node:crypto';

/**
 * Cifrado de campos sensibles (ADR-016): cédula, fecha de nacimiento, GPS.
 *
 * - AES-256-GCM con IV aleatorio de 12 bytes. Formato: [versión 0x01][iv 12][tag 16][texto cifrado].
 * - AAD = "<slug>:<campo>": un valor cifrado no se puede mover a otra columna ni a otro cliente.
 * - Llaves por cliente derivadas con HKDF-SHA256 de CAMPOS_SECRET (una para cifrar y otra para
 *   el índice ciego).
 * - Índice ciego: HMAC-SHA256 del valor normalizado, para buscar y detectar duplicados sin
 *   descifrar.
 *
 * Nunca registra ni incluye en errores los valores en claro.
 */
export interface CifradorCampos {
  cifrar(campo: string, valor: string): Buffer;
  descifrar(campo: string, cifrado: Buffer): string;
  /** HMAC del valor normalizado (sin espacios, puntos ni guiones; en mayúsculas). */
  indice(campo: string, valor: string): Buffer;
}

const VERSION = 0x01;
const SAL = Buffer.from('cobro-campos-v1');

function derivar(secreto: string, info: string): Buffer {
  return Buffer.from(hkdfSync('sha256', Buffer.from(secreto, 'utf8'), SAL, Buffer.from(info, 'utf8'), 32));
}

export function normalizarIdentificador(valor: string): string {
  return valor.replace(/[\s.\-]/g, '').toUpperCase();
}

export function crearCifradorCampos(secreto: string, slug: string): CifradorCampos {
  const llave = derivar(secreto, `aes:${slug}`);
  const llaveIndice = derivar(secreto, `hmac:${slug}`);
  const aad = (campo: string) => Buffer.from(`${slug}:${campo}`, 'utf8');
  return {
    cifrar(campo, valor) {
      const iv = randomBytes(12);
      const c = createCipheriv('aes-256-gcm', llave, iv);
      c.setAAD(aad(campo));
      const ct = Buffer.concat([c.update(valor, 'utf8'), c.final()]);
      return Buffer.concat([Buffer.from([VERSION]), iv, c.getAuthTag(), ct]);
    },
    descifrar(campo, cifrado) {
      if (cifrado.length < 29 || cifrado[0] !== VERSION) throw new Error('Campo cifrado con formato inválido');
      const d = createDecipheriv('aes-256-gcm', llave, cifrado.subarray(1, 13));
      d.setAAD(aad(campo));
      d.setAuthTag(cifrado.subarray(13, 29));
      try {
        return Buffer.concat([d.update(cifrado.subarray(29)), d.final()]).toString('utf8');
      } catch {
        throw new Error('No se pudo descifrar el campo');
      }
    },
    indice(campo, valor) {
      return createHmac('sha256', llaveIndice).update(`${campo}:${normalizarIdentificador(valor)}`).digest();
    },
  };
}
