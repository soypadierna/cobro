import { randomUUID } from 'node:crypto';
import {
  DecisionInvalida,
  errorDecision,
  SolicitudNoEncontrada,
  TransicionInvalida,
  transicionPermitida,
  type DetalleSolicitud,
  type Estado,
  type SolicitudesContract,
} from '../../src/contracts/index.js';

/**
 * SolicitudesContract en memoria: referencia para la batería y proveedor de prueba para el mock
 * de revisión mientras no exista el módulo solicitud. No es parte del producto.
 */
export function solicitudesEnMemoria(): SolicitudesContract & { crearEnviada(monto: bigint): string } {
  const datos = new Map<string, DetalleSolicitud>();
  const buscar = (id: string) => {
    const s = datos.get(id);
    if (!s) throw new SolicitudNoEncontrada();
    return s;
  };
  const mover = (s: DetalleSolicitud, a: Estado, extra: { motivo?: string; monto?: bigint } = {}) => {
    if (!transicionPermitida(s.estado, a)) throw new TransicionInvalida(s.estado, a);
    const at = new Date().toISOString();
    s.eventos.push({ deEstado: s.estado, aEstado: a, actor: 'prueba', motivo: extra.motivo ?? null, monto: extra.monto ?? null, at });
    s.estado = a;
    s.version += 1;
    s.actualizadoAt = at;
  };
  return {
    crearEnviada(monto) {
      const id = randomUUID();
      const at = new Date().toISOString();
      datos.set(id, {
        id, estado: 'enviada', nombres: 'N', apellidos: 'A', montoSolicitado: monto, montoAprobado: null,
        creadoPor: 'prueba', creadoAt: at, actualizadoAt: at, clienteId: null, cedula: '0', fechaNacimiento: '2000-01-01', telefono: null, telefonos: [], tipoIdentificacion: 'cedula',
        metodo: 'Efectivo', fiadores: [], nota: null, motivo: null, version: 1, documentos: [],
        eventos: [{ deEstado: null, aEstado: 'enviada', actor: 'prueba', motivo: null, monto, at }],
      });
      return id;
    },
    async listar(_tx, f) {
      return [...datos.values()]
        .filter((s) => f.estados.includes(s.estado) && (!f.desde || s.actualizadoAt >= f.desde))
        .slice(0, f.limite)
        .map((s) => ({ ...s }));
    },
    async obtener(_tx, id) {
      const s = buscar(id);
      return { ...s, eventos: [...s.eventos], documentos: [...s.documentos] };
    },
    async tomarParaRevision(_tx, id) {
      const s = buscar(id);
      if (s.estado !== 'en_revision') mover(s, 'en_revision');
    },
    async registrarDecision(_tx, id, d) {
      const s = buscar(id);
      if (!transicionPermitida(s.estado, d.tipo)) throw new TransicionInvalida(s.estado, d.tipo);
      const error = errorDecision(d, s.montoSolicitado);
      if (error) throw new DecisionInvalida(error);
      if (d.tipo === 'aprobada') {
        mover(s, 'aprobada', { monto: d.montoAprobado });
        s.montoAprobado = d.montoAprobado;
      } else {
        mover(s, d.tipo, { motivo: d.motivo });
        s.motivo = d.motivo;
      }
    },
  };
}
