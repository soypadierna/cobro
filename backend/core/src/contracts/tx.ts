import type pg from 'pg';

/**
 * Transacción en la base del cliente del token, con el actor fijado para la auditoría.
 * Todo método de un contrato de backend la recibe: así quien llama decide el alcance
 * transaccional y el proveedor nunca abre conexiones por su cuenta.
 */
export type Tx = pg.ClientBase;
