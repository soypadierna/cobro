/**
 * Contratos de backend (ADR-015). Un módulo de backend nunca importa a otro módulo: provee y
 * consume estos contratos a través del ModuleContext (`ctx.proveer` / `ctx.contrato`).
 * El build tool valida que cada contrato requerido (`requires.backend`) tenga proveedor.
 */
import type { ClientesBackendContract } from './clientes.js';
import type { SolicitudesContract } from './solicitudes.js';

export * from './clientes.js';
export * from './errores.js';
export * from './solicitudes.js';
export type { Tx } from './tx.js';

/** Nombre del contrato → su interfaz. Agregar un contrato = agregar una línea aquí. */
export interface ContratosBackend {
  ClientesBackendContract: ClientesBackendContract;
  SolicitudesContract: SolicitudesContract;
}

export type NombreContrato = keyof ContratosBackend;
