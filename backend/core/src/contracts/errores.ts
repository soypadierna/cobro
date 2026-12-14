/**
 * Errores de los contratos de backend. Llevan un `codigo` estable que la API puede devolver
 * tal cual. Nunca incluyen datos sensibles (ni cédulas ni montos) en el mensaje.
 */
export class ErrorContrato extends Error {
  constructor(
    readonly codigo: string,
    mensaje: string,
    /** Status HTTP sugerido si el error llega a una ruta. */
    readonly status = 409,
  ) {
    super(mensaje);
    this.name = new.target.name;
  }
}

export class ClienteNoEncontrado extends ErrorContrato {
  constructor() {
    super('cliente_no_encontrado', 'El cliente no existe', 404);
  }
}

export class SolicitudNoEncontrada extends ErrorContrato {
  constructor() {
    super('solicitud_no_encontrada', 'La solicitud no existe', 404);
  }
}

export class TransicionInvalida extends ErrorContrato {
  constructor(
    readonly de: string,
    readonly a: string,
  ) {
    super('transicion_invalida', `No se puede pasar de "${de}" a "${a}"`);
  }
}

export class DecisionInvalida extends ErrorContrato {
  constructor(motivo: string) {
    super('decision_invalida', motivo, 400);
  }
}

/** Un módulo pidió un contrato que no declaró en requires.backend o que nadie provee. */
export class ContratoNoDisponible extends ErrorContrato {
  constructor(nombre: string, detalle: string) {
    super('contrato_no_disponible', `${nombre}: ${detalle}`, 500);
  }
}
