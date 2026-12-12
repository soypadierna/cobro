import { createHmac } from 'node:crypto';
import pg from 'pg';
import type { Config } from '../config.js';

export const SLUG_RE = /^[a-z][a-z0-9]{1,30}$/;
export const ROL_CONTROL = 'cobro_api_control';

export function validarSlug(slug: string): string {
  if (!SLUG_RE.test(slug)) {
    throw new Error('Slug inválido: solo minúsculas y dígitos, empieza con letra, 2 a 31 caracteres');
  }
  return slug;
}

/** Base de datos y rol PostgreSQL de un cliente (mismo nombre). */
export function nombreBdTenant(slug: string): string {
  return `cobro_t_${validarSlug(slug)}`;
}

/**
 * Contraseña del rol de un cliente: HMAC-SHA256(secreto, nombre). No se guarda en ningún lado
 * ni entra en los backups; se re-deriva cuando hace falta (ADR-004).
 */
export function derivarPassword(cfg: Config, rol: string): string {
  return createHmac('sha256', cfg.TENANT_DB_PASSWORD_SECRET).update(rol).digest('base64url');
}

export function poolAdmin(cfg: Config, database: string = cfg.POSTGRES_DB, max = 2): pg.Pool {
  return new pg.Pool({
    host: cfg.PG_HOST,
    port: cfg.PG_PORT,
    user: cfg.POSTGRES_USER,
    password: cfg.POSTGRES_PASSWORD,
    database,
    max,
  });
}

export interface InfoTenant {
  slug: string;
  activo: boolean;
  /** Módulos habilitados con supportsOffline = true. */
  modulosOffline: Set<string>;
  modulos: string[];
}

/**
 * Resuelve la base de cada cliente con un pool propio, autenticado con el rol del cliente.
 * Ese rol solo tiene CONNECT sobre su base: aunque hubiera un bug, no puede leer otra.
 */
export class Tenants {
  private readonly pools = new Map<string, pg.Pool>();
  private readonly cache = new Map<string, { info: InfoTenant | null; hasta: number }>();
  private readonly control: pg.Pool;

  constructor(
    private readonly cfg: Config,
    private readonly ttlMs = 30_000,
  ) {
    this.control = new pg.Pool({
      host: cfg.PG_HOST,
      port: cfg.PG_PORT,
      user: ROL_CONTROL,
      password: derivarPassword(cfg, ROL_CONTROL),
      database: cfg.POSTGRES_DB,
      max: 3,
    });
  }

  async info(slug: string): Promise<InfoTenant | null> {
    if (!SLUG_RE.test(slug)) return null;
    const c = this.cache.get(slug);
    if (c && c.hasta > Date.now()) return c.info;
    const t = await this.control.query<{ activo: boolean }>('SELECT activo FROM tenants WHERE slug = $1', [slug]);
    let info: InfoTenant | null = null;
    if (t.rows[0]) {
      const m = await this.control.query<{ modulo_id: string; offline: boolean }>(
        'SELECT modulo_id, offline FROM tenant_modules WHERE tenant_slug = $1 AND habilitado ORDER BY modulo_id',
        [slug],
      );
      info = {
        slug,
        activo: t.rows[0].activo,
        modulos: m.rows.map((r) => r.modulo_id),
        modulosOffline: new Set(m.rows.filter((r) => r.offline).map((r) => r.modulo_id)),
      };
    }
    this.cache.set(slug, { info, hasta: Date.now() + this.ttlMs });
    return info;
  }

  /** Pool de la base del cliente, o null si el cliente no existe o está inactivo. */
  async pool(slug: string): Promise<pg.Pool | null> {
    const info = await this.info(slug);
    if (!info?.activo) return null;
    let p = this.pools.get(slug);
    if (!p) {
      const nombre = nombreBdTenant(slug);
      p = new pg.Pool({
        host: this.cfg.PG_HOST,
        port: this.cfg.PG_PORT,
        user: nombre,
        password: derivarPassword(this.cfg, nombre),
        database: nombre,
        max: 5,
        idleTimeoutMillis: 60_000,
      });
      this.pools.set(slug, p);
    }
    return p;
  }

  invalidar(slug?: string): void {
    if (slug) this.cache.delete(slug);
    else this.cache.clear();
  }

  async ping(): Promise<void> {
    await this.control.query('SELECT 1');
  }

  async cerrar(): Promise<void> {
    await Promise.all([...this.pools.values()].map((p) => p.end()));
    this.pools.clear();
    await this.control.end();
  }
}
