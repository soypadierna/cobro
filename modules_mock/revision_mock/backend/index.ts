import {
  DecisionInvalida,
  z,
  type Decision,
  type FastifyInstance,
  type ModuleContext,
  type ModuloBackend,
} from '../../../backend/core/src/sdk.js';

const cuerpo = z.discriminatedUnion('decision', [
  z.object({
    solicitud_id: z.uuid(),
    decision: z.literal('aprobada'),
    // Entero en la unidad mínima de la moneda; como texto para no perder precisión.
    monto_aprobado: z.string().regex(/^\d{1,18}$/),
  }),
  z.object({ solicitud_id: z.uuid(), decision: z.literal('rechazada'), motivo: z.string().min(1).max(500) }),
  z.object({ solicitud_id: z.uuid(), decision: z.literal('devuelta'), motivo: z.string().min(1).max(500) }),
]);

/**
 * Mock de "revision": simula la decisión de un revisor a través de SolicitudesContract.
 * Solo existe fuera de producción (COBRO_ENTORNO != produccion).
 */
export const modulo: ModuloBackend = {
  registerModule(app: FastifyInstance, ctx: ModuleContext) {
    if (ctx.config.COBRO_ENTORNO === 'produccion') return;

    app.post('/simular', { preHandler: ctx.requierePermiso('revision.decidir') }, async (req, reply) => {
      const p = cuerpo.safeParse(req.body);
      if (!p.success) throw new DecisionInvalida('Cuerpo inválido');
      const b = p.data;
      const d: Decision =
        b.decision === 'aprobada'
          ? { tipo: 'aprobada', montoAprobado: BigInt(b.monto_aprobado) }
          : { tipo: b.decision, motivo: b.motivo };
      const solicitudes = ctx.contrato('SolicitudesContract');
      const estado = await ctx.conTransaccion(req, async (tx) => {
        await solicitudes.tomarParaRevision(tx, b.solicitud_id);
        await solicitudes.registrarDecision(tx, b.solicitud_id, d);
        return (await solicitudes.obtener(tx, b.solicitud_id)).estado;
      });
      return reply.send({ estado });
    });
  },
};

export const registerModule = modulo.registerModule;
