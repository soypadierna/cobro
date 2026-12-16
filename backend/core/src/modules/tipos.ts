import type { FastifyInstance, preHandlerHookHandler } from 'fastify';
import type pg from 'pg';
import type { Config } from '../config.js';
import type { CifradorCampos } from '../cripto/campos.js';
import type { ServicioArchivos } from '../archivos/servicio.js';
import type { CambioSync, ManejadorSync } from '../sync/tipos.js';
import type { RegistroLectura } from '../auditoria/lecturas.js';
import type { ContratosBackend, NombreContrato } from '../contracts/index.js';
import type { ConfigDeclarada } from './config_declarada.js';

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
  /** Contratos de backend que provee / requiere (module.yaml: provides.backend / requires.backend). */
  proveeBackend?: string[];
  requiereBackend?: string[];
}

/** Lo que exporta backend/modules/<id>/index.ts. */
export interface ModuloBackend {
  registerModule(app: FastifyInstance, ctx: ModuleContext): void | Promise<void>;
  /**
   * Valida modulos.<id>.config del yaml del cliente (crear-cliente / actualizar-cliente).
   * Devuelve la config normalizada o lanza un Error con un mensaje claro.
   */
  validarConfig?(config: unknown): Record<string, unknown>;
  /**
   * Config declarativa (ADR-022): tipos, defectos y metadatos de UI. Si está, el core la usa para
   * validar, para GET /config/modulos y para PUT /config/modulos/:id.
   */
  config?: ConfigDeclarada;
}

/** Acceso a la base del cliente dentro de una petición autenticada. */
export type ConTransaccion = <T>(
  req: import('fastify').FastifyRequest,
  fn: (db: pg.PoolClient) => Promise<T>,
) => Promise<T>;

/** Servicios del core que reciben los módulos de backend. */
export interface ModuleContext {
  config: Config;
  /**
   * preHandler que exige sesión válida, el módulo habilitado y el permiso (se verifica en la API,
   * siempre). Con una lista, basta cualquiera de ellos.
   */
  requierePermiso(permiso: string | readonly string[]): preHandlerHookHandler[];
  /** Transacción en la base del cliente del token, con usuario/dispositivo para la auditoría. */
  conTransaccion: ConTransaccion;
  /** Registra una lectura sensible en la auditoría (ej. ver una imagen). */
  auditarLectura(db: pg.ClientBase, registro: RegistroLectura): Promise<void>;
  /** Manejadores propios de sync (si no hay, se usa el almacén genérico). */
  registrarManejadorSync(moduloId: string, manejador: ManejadorSync): void;
  /**
   * Registra la implementación de un contrato de backend que este módulo provee
   * (debe estar en su provides.backend).
   */
  proveer<K extends NombreContrato>(nombre: K, impl: ContratosBackend[K]): void;
  /**
   * Implementación de un contrato de backend que este módulo requiere (debe estar en su
   * requires.backend). Se resuelve al usarla, así el orden de registro no importa.
   */
  contrato<K extends NombreContrato>(nombre: K): ContratosBackend[K];
  /**
   * Config de este módulo para el cliente de la transacción (clients/<slug>.yaml →
   * modulos.<id>.config, ya validada por validarConfig) y su moneda.
   */
  configCliente(db: pg.ClientBase): Promise<{ config: Record<string, unknown>; moneda: { codigo: string; decimales: number } }>;
  /** Cifrador de campos del cliente de la transacción (ADR-016). */
  campos(db: pg.ClientBase): Promise<CifradorCampos>;
  /** Archivos del cliente (id del cliente, idempotente). Lectura: el módulo verifica permisos y audita. */
  archivos: ServicioArchivos;
  /** Publica un cambio para /sync/pull (con destinatario: solo a ese usuario). */
  publicarCambio(db: pg.ClientBase, cambio: CambioSync): Promise<void>;
}
