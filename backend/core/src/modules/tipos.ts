import type { FastifyInstance, preHandlerHookHandler } from 'fastify';
import type pg from 'pg';
import type { Config } from '../config.js';
import type { ManejadorSync } from '../sync/tipos.js';
import type { RegistroLectura } from '../auditoria/lecturas.js';

/** Metadatos de un módulo (de su module.yaml), embebidos por el build tool. */
export interface ModuloCatalogo {
  id: string;
  paquete: string;
  version: string;
  offline: boolean;
  dependsOn: string[];
  permisos: string[];
  /** true si el módulo trae backend (index.ts con registerModule). */
  backend: boolean;
  /** Carpeta del backend del módulo, relativa a la raíz del repo (p. ej. backend/modules/solicitud). */
  rutaBackend?: string;
  /** Permisos que reciben por defecto otros roles además de jefe (module.yaml: default_roles). */
  rolesPorDefecto?: Record<string, string[]>;
}

/** Lo que exporta backend/modules/<id>/index.ts. */
export interface ModuloBackend {
  registerModule(app: FastifyInstance, ctx: ModuleContext): void | Promise<void>;
  /**
   * Valida modulos.<id>.config del yaml del cliente (crear-cliente / actualizar-cliente).
   * Devuelve la config normalizada o lanza un Error con un mensaje claro.
   */
  validarConfig?(config: unknown): Record<string, unknown>;
}

/** Acceso a la base del cliente dentro de una petición autenticada. */
export type ConTransaccion = <T>(
  req: import('fastify').FastifyRequest,
  fn: (db: pg.PoolClient) => Promise<T>,
) => Promise<T>;

/** Servicios del core que reciben los módulos de backend. */
export interface ModuleContext {
  config: Config;
  /** preHandler que exige sesión válida y el permiso dado (se verifica en la API, siempre). */
  requierePermiso(permiso: string): preHandlerHookHandler[];
  /** Transacción en la base del cliente del token, con usuario/dispositivo para la auditoría. */
  conTransaccion: ConTransaccion;
  /** Registra una lectura sensible en la auditoría (ej. ver una imagen). */
  auditarLectura(db: pg.ClientBase, registro: RegistroLectura): Promise<void>;
  /** Manejadores propios de sync (si no hay, se usa el almacén genérico). */
  registrarManejadorSync(moduloId: string, manejador: ManejadorSync): void;
}
