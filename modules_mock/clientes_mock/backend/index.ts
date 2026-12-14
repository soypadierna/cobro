import {
  ClienteNoEncontrado,
  type ClientesBackendContract,
  type EstadoFiador,
  type FastifyInstance,
  type ModuleContext,
  type ModuloBackend,
} from '../../../backend/core/src/sdk.js';
import { CLIENTES, MAXIMO_FIADURIAS } from './datos.js';

/** Implementación de prueba: datos fijos en memoria, no toca la base (ignora la transacción). */
export const clientesMock: ClientesBackendContract = {
  async buscarPorCedula(_tx, cedula) {
    const c = CLIENTES.find((x) => x.cedula === cedula.trim());
    return c ? { id: c.id, cedula: c.cedula, nombre: c.nombre } : null;
  },
  async evaluarFiador(_tx, clienteId) {
    const c = CLIENTES.find((x) => x.id === clienteId);
    if (!c) throw new ClienteNoEncontrado();
    const motivo = c.enMora
      ? 'El fiador está en mora'
      : c.fiaduriasActivas >= MAXIMO_FIADURIAS
        ? `El fiador ya tiene ${MAXIMO_FIADURIAS} fiadurías activas`
        : null;
    const e: EstadoFiador = {
      enMora: c.enMora,
      fiaduriasActivas: c.fiaduriasActivas,
      maximoFiadurias: MAXIMO_FIADURIAS,
      apto: motivo === null,
      motivo,
    };
    return e;
  },
};

export const modulo: ModuloBackend = {
  registerModule(_app: FastifyInstance, ctx: ModuleContext) {
    ctx.proveer('ClientesBackendContract', clientesMock);
  },
};

export const registerModule = modulo.registerModule;
