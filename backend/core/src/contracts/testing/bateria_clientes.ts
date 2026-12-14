import { describe, expect, it } from 'vitest';
import { ClienteNoEncontrado, type ClientesBackendContract, type Tx } from '../index.js';

/** Qué cédulas usar para cada caso (el mock y el módulo real traen sus propios datos). */
export interface FixturesClientesBackend {
  cedulaNormal: string;
  cedulaEnMora: string;
  cedulaMaxFiadurias: string;
  cedulaInexistente: string;
  idInexistente: string;
  maximoFiadurias: number;
}

export interface SujetoClientesBackend {
  impl: ClientesBackendContract;
  /** Corre fn dentro de una transacción en la base del cliente de prueba. */
  conTx<T>(fn: (tx: Tx) => Promise<T>): Promise<T>;
}

/** Batería de ClientesBackendContract: el mock y el módulo real pasan exactamente esta. */
export function bateriaClientesBackend(
  nombre: string,
  crear: () => Promise<SujetoClientesBackend> | SujetoClientesBackend,
  f: FixturesClientesBackend,
): void {
  describe(`ClientesBackendContract: ${nombre}`, () => {
    it('buscarPorCedula devuelve el cliente, o null si no existe o viene vacía', async () => {
      const s = await crear();
      const c = await s.conTx((tx) => s.impl.buscarPorCedula(tx, f.cedulaNormal));
      expect(c).not.toBeNull();
      expect(c!.cedula).toBe(f.cedulaNormal);
      expect(c!.id).toEqual(expect.any(String));
      expect(c!.nombre.length).toBeGreaterThan(0);
      expect(await s.conTx((tx) => s.impl.buscarPorCedula(tx, f.cedulaInexistente))).toBeNull();
      expect(await s.conTx((tx) => s.impl.buscarPorCedula(tx, ''))).toBeNull();
    });

    it('es determinista', async () => {
      const s = await crear();
      const a = await s.conTx((tx) => s.impl.buscarPorCedula(tx, f.cedulaNormal));
      const b = await s.conTx((tx) => s.impl.buscarPorCedula(tx, f.cedulaNormal));
      expect(a).toEqual(b);
    });

    it('evaluarFiador: normal apto, en mora y con el máximo no aptos (con motivo)', async () => {
      const s = await crear();
      const estado = async (cedula: string) =>
        s.conTx(async (tx) => {
          const c = await s.impl.buscarPorCedula(tx, cedula);
          return s.impl.evaluarFiador(tx, c!.id);
        });
      const normal = await estado(f.cedulaNormal);
      expect(normal).toMatchObject({ enMora: false, apto: true, motivo: null, maximoFiadurias: f.maximoFiadurias });
      expect(normal.fiaduriasActivas).toBeLessThan(f.maximoFiadurias);

      const mora = await estado(f.cedulaEnMora);
      expect(mora).toMatchObject({ enMora: true, apto: false });
      expect(mora.motivo).toEqual(expect.any(String));

      const max = await estado(f.cedulaMaxFiadurias);
      expect(max).toMatchObject({ enMora: false, apto: false, fiaduriasActivas: f.maximoFiadurias });
      expect(max.motivo).toEqual(expect.any(String));
    });

    it('evaluarFiador lanza ClienteNoEncontrado con un id inexistente', async () => {
      const s = await crear();
      await expect(s.conTx((tx) => s.impl.evaluarFiador(tx, f.idInexistente))).rejects.toBeInstanceOf(ClienteNoEncontrado);
    });
  });
}
