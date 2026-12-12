import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { jwtVerify, SignJWT } from 'jose';
import type pg from 'pg';
import type { Config } from '../config.js';

export interface ClaimsAcceso {
  /** id del usuario */
  sub: string;
  /** slug del cliente */
  tid: string;
  /** id del dispositivo */
  did: string;
}

const AUDIENCIA = 'cobro-api';

export class Tokens {
  private readonly clave: Uint8Array;

  constructor(private readonly cfg: Config) {
    this.clave = new TextEncoder().encode(cfg.JWT_SECRET);
  }

  async emitirAcceso(c: ClaimsAcceso): Promise<string> {
    return new SignJWT({ tid: c.tid, did: c.did })
      .setProtectedHeader({ alg: 'HS256', typ: 'JWT' })
      .setSubject(c.sub)
      .setIssuer(this.cfg.JWT_ISSUER)
      .setAudience(AUDIENCIA)
      .setIssuedAt()
      .setJti(randomUUID())
      .setExpirationTime(`${this.cfg.ACCESS_TOKEN_TTL_SECONDS}s`)
      .sign(this.clave);
  }

  /** Verifica firma, emisor, audiencia y expiración. Lanza si el token no es válido. */
  async verificarAcceso(token: string): Promise<ClaimsAcceso> {
    const { payload } = await jwtVerify(token, this.clave, {
      algorithms: ['HS256'],
      issuer: this.cfg.JWT_ISSUER,
      audience: AUDIENCIA,
    });
    const { sub, tid, did } = payload as Record<string, unknown>;
    if (typeof sub !== 'string' || typeof tid !== 'string' || typeof did !== 'string') {
      throw new Error('claims incompletos');
    }
    return { sub, tid, did };
  }

  get ttlAccesoSegundos(): number {
    return this.cfg.ACCESS_TOKEN_TTL_SECONDS;
  }

  /** Crea un refresh token ligado al dispositivo. Solo se guarda su hash. */
  async emitirRefresh(
    db: pg.ClientBase,
    usuarioId: string,
    dispositivoId: string,
    familia: string = randomUUID(),
  ): Promise<string> {
    const token = `rt_${randomBytes(32).toString('base64url')}`;
    await db.query(
      `INSERT INTO refresh_tokens (usuario_id, dispositivo_id, familia, token_hash, expira)
       VALUES ($1, $2, $3, $4, now() + make_interval(days => $5))`,
      [usuarioId, dispositivoId, familia, hashToken(token), this.cfg.REFRESH_TOKEN_TTL_DAYS],
    );
    return token;
  }

  /**
   * Rota un refresh token: lo marca usado y emite otro de la misma familia.
   * Si se reutiliza un token ya usado (posible robo), se revoca toda la familia.
   */
  async rotarRefresh(db: pg.ClientBase, token: string): Promise<ResultadoRotacion> {
    const r = await db.query<{
      id: string;
      usuario_id: string;
      dispositivo_id: string;
      familia: string;
      vencido: boolean;
      usado_en: Date | null;
      revocado_en: Date | null;
      disp_revocado: boolean;
      usuario_activo: boolean;
    }>(
      `SELECT t.id, t.usuario_id, t.dispositivo_id, t.familia, t.expira < now() AS vencido,
              t.usado_en, t.revocado_en, d.revocado AS disp_revocado, u.activo AS usuario_activo
         FROM refresh_tokens t
         JOIN dispositivos d ON d.id = t.dispositivo_id
         JOIN usuarios u ON u.id = t.usuario_id
        WHERE t.token_hash = $1
        FOR UPDATE OF t`,
      [hashToken(token)],
    );
    const t = r.rows[0];
    if (!t) return { ok: false, codigo: 'token_invalido' };
    if (t.disp_revocado) return { ok: false, codigo: 'dispositivo_revocado' };
    if (t.usado_en) {
      await db.query('UPDATE refresh_tokens SET revocado_en = now() WHERE familia = $1 AND revocado_en IS NULL', [
        t.familia,
      ]);
      return { ok: false, codigo: 'token_reutilizado', usuarioId: t.usuario_id, dispositivoId: t.dispositivo_id };
    }
    if (t.revocado_en || t.vencido || !t.usuario_activo) return { ok: false, codigo: 'token_invalido' };

    await db.query('UPDATE refresh_tokens SET usado_en = now() WHERE id = $1', [t.id]);
    const nuevo = await this.emitirRefresh(db, t.usuario_id, t.dispositivo_id, t.familia);
    return { ok: true, usuarioId: t.usuario_id, dispositivoId: t.dispositivo_id, refresh: nuevo };
  }
}

export type ResultadoRotacion =
  | { ok: true; usuarioId: string; dispositivoId: string; refresh: string }
  | { ok: false; codigo: 'token_invalido' | 'dispositivo_revocado' }
  | { ok: false; codigo: 'token_reutilizado'; usuarioId: string; dispositivoId: string };

export function hashToken(token: string): string {
  return createHash('sha256').update(token).digest('hex');
}
