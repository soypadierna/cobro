import type { Tx } from './tx.js';

/** Cliente (persona) tal como lo ven los demás módulos. */
export interface Cliente {
  id: string;
  cedula: string;
  nombre: string;
}

/** Si un cliente puede ser fiador: no está en mora y no llegó al máximo de fiadurías activas. */
export interface EstadoFiador {
  enMora: boolean;
  fiaduriasActivas: number;
  maximoFiadurias: number;
  apto: boolean;
  /** Si no es apto, por qué (texto para mostrar; sin datos sensibles). */
  motivo: string | null;
}

/** Provee: `clientes` (hoy clientes_mock). Consume: `solicitud`. */
export interface ClientesBackendContract {
  /** Devuelve el cliente o null si no existe (o si la cédula viene vacía). */
  buscarPorCedula(tx: Tx, cedula: string): Promise<Cliente | null>;
  /** Lanza ClienteNoEncontrado si el id no existe. */
  evaluarFiador(tx: Tx, clienteId: string): Promise<EstadoFiador>;
}
