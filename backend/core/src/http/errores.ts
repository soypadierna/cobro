/** Error HTTP con un código estable que la app interpreta (ej. 'dispositivo_revocado'). */
export class ErrorApi extends Error {
  constructor(
    readonly status: number,
    readonly codigo: string,
    mensaje?: string,
  ) {
    super(mensaje ?? codigo);
  }
}

export const noAutenticado = (codigo = 'no_autenticado'): ErrorApi => new ErrorApi(401, codigo);
export const sinPermiso = (): ErrorApi => new ErrorApi(403, 'sin_permiso');
export const noEncontrado = (): ErrorApi => new ErrorApi(404, 'no_encontrado');
export const solicitudInvalida = (mensaje: string): ErrorApi => new ErrorApi(400, 'solicitud_invalida', mensaje);
