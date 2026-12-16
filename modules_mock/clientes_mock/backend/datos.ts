import type { Cliente } from '../../../backend/core/src/sdk.js';

/** Mismos datos deterministas que el mock de la app (lib/src/datos_prueba.dart). */
export const MAXIMO_FIADURIAS = 3;

interface ClienteMock extends Cliente {
  enMora: boolean;
  fiaduriasActivas: number;
}

export const CLIENTES: readonly ClienteMock[] = [
  { id: 'cli-001', cedula: '1000000001', nombre: 'Cliente Normal Prueba', enMora: false, fiaduriasActivas: 1 },
  { id: 'cli-002', cedula: '1000000002', nombre: 'Cliente En Mora Prueba', enMora: true, fiaduriasActivas: 0 },
  { id: 'cli-003', cedula: '1000000003', nombre: 'Cliente Fiador Máximo Prueba', enMora: false, fiaduriasActivas: 3 },
  { id: 'cli-004', cedula: '1000000004', nombre: 'Cliente Segundo Fiador Prueba', enMora: false, fiaduriasActivas: 0 },
];
