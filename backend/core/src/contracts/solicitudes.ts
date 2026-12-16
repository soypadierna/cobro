import type { Tx } from './tx.js';

/** Estados en el servidor. `pendiente_envio` existe solo en la app (outbox). */
export type Estado = 'enviada' | 'en_revision' | 'aprobada' | 'rechazada' | 'devuelta';
export const ESTADOS: readonly Estado[] = ['enviada', 'en_revision', 'aprobada', 'rechazada', 'devuelta'];

/** Transiciones permitidas. Cualquier otra se rechaza en la API y en el contrato. */
export const TRANSICIONES: Readonly<Record<Estado, readonly Estado[]>> = {
  enviada: ['en_revision'],
  en_revision: ['aprobada', 'rechazada', 'devuelta'],
  devuelta: ['enviada'],
  aprobada: [],
  rechazada: [],
};

export function transicionPermitida(de: Estado, a: Estado): boolean {
  return TRANSICIONES[de].includes(a);
}

export interface ResumenSolicitud {
  id: string;
  estado: Estado;
  nombres: string;
  apellidos: string;
  /** Enteros en la unidad mínima de la moneda del cliente. */
  montoSolicitado: bigint;
  montoAprobado: bigint | null;
  creadoPor: string;
  creadoAt: string;
  actualizadoAt: string;
}

export interface DocumentoSolicitud {
  id: string;
  tipo: string;
  archivoId: string;
  origen: 'camara' | 'galeria';
  sha256: string;
  capturadoAt: string | null;
  ocrConfianza: number | null;
}

export interface EventoSolicitud {
  deEstado: Estado | null;
  aEstado: Estado;
  actor: string;
  motivo: string | null;
  monto: bigint | null;
  at: string;
}

/**
 * Detalle completo. Incluye datos sensibles descifrados (cédula, fecha de nacimiento, teléfono): quien
 * los muestre por la API debe exigir permiso y auditar la lectura.
 */
export interface DetalleSolicitud extends ResumenSolicitud {
  clienteId: string | null;
  cedula: string;
  fechaNacimiento: string;
  /** El principal (el primero de `telefonos`), E.164. null solo en solicitudes anteriores al campo (ADR-018). */
  telefono: string | null;
  /** Todos, en orden, con su tipo: movil | casa | trabajo | referencia | otro (ADR-027). */
  telefonos: { tipo: string; numero: string }[];
  /** 'cedula' | 'dimex' (ADR-019). */
  tipoIdentificacion: string;
  metodo: string;
  /** Ids de los clientes fiadores, en orden (ADR-024). */
  fiadores: string[];
  nota: string | null;
  /** Motivo de la última devolución o rechazo, si aplica. */
  motivo: string | null;
  version: number;
  documentos: DocumentoSolicitud[];
  eventos: EventoSolicitud[];
}

export type Decision =
  | { tipo: 'aprobada'; montoAprobado: bigint } // 0 < montoAprobado ≤ montoSolicitado
  | { tipo: 'rechazada'; motivo: string } // motivo obligatorio
  | { tipo: 'devuelta'; motivo: string }; // motivo obligatorio

export interface FiltroSolicitudes {
  estados: Estado[];
  /** Solo las actualizadas desde este instante (ISO 8601). */
  desde?: string;
  limite: number;
}

/** Provee: `solicitud`. Consume: `revision`. El estado de la solicitud vive en `solicitud`. */
export interface SolicitudesContract {
  listar(tx: Tx, filtro: FiltroSolicitudes): Promise<ResumenSolicitud[]>;
  /** Lanza SolicitudNoEncontrada. */
  obtener(tx: Tx, id: string): Promise<DetalleSolicitud>;
  /** enviada → en_revision. Idempotente: si ya está en_revision no hace nada. */
  tomarParaRevision(tx: Tx, id: string): Promise<void>;
  /** Valida la transición (en_revision → decisión) y el monto/motivo. */
  registrarDecision(tx: Tx, id: string, d: Decision): Promise<void>;
}

/** Valida una decisión contra el monto solicitado. Devuelve el error o null. */
export function errorDecision(d: Decision, montoSolicitado: bigint): string | null {
  if (d.tipo === 'aprobada') {
    if (typeof d.montoAprobado !== 'bigint') return 'El monto aprobado debe ser un entero';
    if (d.montoAprobado <= 0n) return 'El monto aprobado debe ser mayor que cero';
    if (d.montoAprobado > montoSolicitado) return 'El monto aprobado no puede superar el solicitado';
    return null;
  }
  if (typeof d.motivo !== 'string' || d.motivo.trim().length === 0) return 'El motivo es obligatorio';
  if (d.motivo.length > 500) return 'El motivo no puede superar 500 caracteres';
  return null;
}
