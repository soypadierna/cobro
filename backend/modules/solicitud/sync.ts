import { ErrorContrato, z, type ActorSync, type ManejadorSync, type ResultadoOp } from '../../core/src/sdk.js';
import { esquemaEnvio } from './datos.js';
import type { ServicioSolicitudes } from './servicio.js';

const esquemaOp = z.object({ accion: z.enum(['enviar', 'reenviar']), solicitud: esquemaEnvio });

/**
 * Sync propio del módulo (tablas tipadas; nada sensible en el jsonb genérico). Una solicitud
 * creada sin conexión llega aquí; si no pasa las reglas del servidor queda "devuelta" con el
 * motivo, y el creador lo ve por /sync/pull.
 */
export function crearManejadorSync(servicio: ServicioSolicitudes): ManejadorSync {
  return {
    async aplicar(db, op, actor: ActorSync): Promise<ResultadoOp> {
      const rechazar = (motivo: string): ResultadoOp => ({ id: op.id, estado: 'rechazada', motivo });
      if (op.entidad !== 'solicitud' || op.operacion !== 'upsert') return rechazar('operacion_no_soportada');
      const p = esquemaOp.safeParse(op.datos);
      if (!p.success || p.data.solicitud.id !== op.entidad_id) return rechazar('datos_invalidos');
      const { accion, solicitud } = p.data;
      const permiso = accion === 'enviar' ? 'solicitud.crear' : 'solicitud.corregir';
      if (!actor.permisos.has(permiso)) return rechazar('sin_permiso');

      // Punto de guardado: si algo falla, la transacción de /sync/push sigue usable.
      await db.query('SAVEPOINT solicitud_op');
      try {
        const a = { usuarioId: actor.usuarioId, dispositivoId: actor.dispositivoId };
        const r =
          accion === 'enviar'
            ? await servicio.enviar(db, a, solicitud, 'offline')
            : await servicio.reenviar(db, a, solicitud.id, solicitud, 'offline');
        await db.query('RELEASE SAVEPOINT solicitud_op');
        return { id: op.id, estado: 'aplicada', version: r.version };
      } catch (e) {
        await db.query('ROLLBACK TO SAVEPOINT solicitud_op');
        if (e instanceof ErrorContrato) return rechazar(e.codigo);
        throw e;
      }
    },
  };
}
