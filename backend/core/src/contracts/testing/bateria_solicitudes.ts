import { describe, expect, it } from 'vitest';
import {
  DecisionInvalida,
  SolicitudNoEncontrada,
  TransicionInvalida,
  type SolicitudesContract,
  type Tx,
} from '../index.js';

export interface SujetoSolicitudes {
  impl: SolicitudesContract;
  conTx<T>(fn: (tx: Tx) => Promise<T>): Promise<T>;
  /** El arnés crea una solicitud en estado "enviada" (como lo haría el creador) y devuelve su id. */
  crearEnviada(montoSolicitado: bigint): Promise<string>;
  /** Un id con formato válido que no existe. */
  idInexistente: string;
}

/** Batería de SolicitudesContract (proveedor: módulo solicitud). */
export function bateriaSolicitudes(nombre: string, crear: () => Promise<SujetoSolicitudes>): void {
  describe(`SolicitudesContract: ${nombre}`, () => {
    it('obtener y operar sobre una solicitud inexistente lanza SolicitudNoEncontrada', async () => {
      const s = await crear();
      await expect(s.conTx((tx) => s.impl.obtener(tx, s.idInexistente))).rejects.toBeInstanceOf(SolicitudNoEncontrada);
      await expect(s.conTx((tx) => s.impl.tomarParaRevision(tx, s.idInexistente))).rejects.toBeInstanceOf(
        SolicitudNoEncontrada,
      );
      await expect(
        s.conTx((tx) => s.impl.registrarDecision(tx, s.idInexistente, { tipo: 'rechazada', motivo: 'x' })),
      ).rejects.toBeInstanceOf(SolicitudNoEncontrada);
    });

    it('listar filtra por estado y respeta el límite', async () => {
      const s = await crear();
      const a = await s.crearEnviada(100_000n);
      const b = await s.crearEnviada(200_000n);
      await s.conTx((tx) => s.impl.tomarParaRevision(tx, b));
      const enviadas = await s.conTx((tx) => s.impl.listar(tx, { estados: ['enviada'], limite: 100 }));
      expect(enviadas.map((x) => x.id)).toContain(a);
      expect(enviadas.map((x) => x.id)).not.toContain(b);
      expect(enviadas.every((x) => x.estado === 'enviada')).toBe(true);
      const enRevision = await s.conTx((tx) => s.impl.listar(tx, { estados: ['en_revision'], limite: 100 }));
      expect(enRevision.find((x) => x.id === b)).toMatchObject({ estado: 'en_revision', montoSolicitado: 200_000n });
      const uno = await s.conTx((tx) => s.impl.listar(tx, { estados: ['enviada', 'en_revision'], limite: 1 }));
      expect(uno).toHaveLength(1);
    });

    it('tomarParaRevision: enviada → en_revision, idempotente', async () => {
      const s = await crear();
      const id = await s.crearEnviada(150_000n);
      await s.conTx((tx) => s.impl.tomarParaRevision(tx, id));
      await s.conTx((tx) => s.impl.tomarParaRevision(tx, id));
      const d = await s.conTx((tx) => s.impl.obtener(tx, id));
      expect(d.estado).toBe('en_revision');
      expect(d.eventos.filter((e) => e.aEstado === 'en_revision')).toHaveLength(1);
    });

    it('aprobar con un monto menor guarda el monto y el evento con su valor', async () => {
      const s = await crear();
      const id = await s.crearEnviada(500_000n);
      await s.conTx((tx) => s.impl.tomarParaRevision(tx, id));
      await s.conTx((tx) => s.impl.registrarDecision(tx, id, { tipo: 'aprobada', montoAprobado: 300_000n }));
      const d = await s.conTx((tx) => s.impl.obtener(tx, id));
      expect(d).toMatchObject({ estado: 'aprobada', montoAprobado: 300_000n, montoSolicitado: 500_000n });
      expect(d.eventos.at(-1)).toMatchObject({ deEstado: 'en_revision', aEstado: 'aprobada', monto: 300_000n });
    });

    it('aprobar el monto completo es válido; más que el solicitado o cero no', async () => {
      const s = await crear();
      const id = await s.crearEnviada(400_000n);
      await s.conTx((tx) => s.impl.tomarParaRevision(tx, id));
      for (const monto of [400_001n, 0n, -1n]) {
        await expect(
          s.conTx((tx) => s.impl.registrarDecision(tx, id, { tipo: 'aprobada', montoAprobado: monto })),
        ).rejects.toBeInstanceOf(DecisionInvalida);
      }
      expect((await s.conTx((tx) => s.impl.obtener(tx, id))).estado).toBe('en_revision');
      await s.conTx((tx) => s.impl.registrarDecision(tx, id, { tipo: 'aprobada', montoAprobado: 400_000n }));
      expect((await s.conTx((tx) => s.impl.obtener(tx, id))).montoAprobado).toBe(400_000n);
    });

    it('rechazar y devolver exigen motivo y lo guardan', async () => {
      const s = await crear();
      for (const tipo of ['rechazada', 'devuelta'] as const) {
        const id = await s.crearEnviada(100_000n);
        await s.conTx((tx) => s.impl.tomarParaRevision(tx, id));
        await expect(s.conTx((tx) => s.impl.registrarDecision(tx, id, { tipo, motivo: '  ' }))).rejects.toBeInstanceOf(
          DecisionInvalida,
        );
        await s.conTx((tx) => s.impl.registrarDecision(tx, id, { tipo, motivo: 'Falta un documento' }));
        const d = await s.conTx((tx) => s.impl.obtener(tx, id));
        expect(d).toMatchObject({ estado: tipo, motivo: 'Falta un documento', montoAprobado: null });
        expect(d.eventos.at(-1)).toMatchObject({ aEstado: tipo, motivo: 'Falta un documento' });
      }
    });

    it('rechaza transiciones no permitidas', async () => {
      const s = await crear();
      const id = await s.crearEnviada(100_000n);
      // enviada → decisión directa: no (primero en_revision).
      await expect(
        s.conTx((tx) => s.impl.registrarDecision(tx, id, { tipo: 'aprobada', montoAprobado: 1n })),
      ).rejects.toBeInstanceOf(TransicionInvalida);
      await s.conTx((tx) => s.impl.tomarParaRevision(tx, id));
      await s.conTx((tx) => s.impl.registrarDecision(tx, id, { tipo: 'rechazada', motivo: 'No cumple' }));
      // Una decisión final no se cambia ni vuelve a revisión.
      await expect(
        s.conTx((tx) => s.impl.registrarDecision(tx, id, { tipo: 'aprobada', montoAprobado: 1n })),
      ).rejects.toBeInstanceOf(TransicionInvalida);
      await expect(s.conTx((tx) => s.impl.tomarParaRevision(tx, id))).rejects.toBeInstanceOf(TransicionInvalida);
    });
  });
}
