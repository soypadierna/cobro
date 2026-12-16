import { createHmac } from 'node:crypto';
import pg from 'pg';
import type { ConfigBase, ConfigMigrador } from '../config.js';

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

/** Inverso de nombreBdTenant: el slug del cliente dueño de una base. */
export function slugDeBase(base: string): string {
  if (!base.startsWith('cobro_t_')) throw new Error('La base no es de un cliente');
  return validarSlug(base.slice('cobro_t_'.length));
}

/** Slug del cliente de la transacción (cada cliente tiene su propia base). */
export async function slugDeTx(db: import('pg').ClientBase): Promise<string> {
  const r = await db.query<{ base: string }>('SELECT current_database() AS base');
  return slugDeBase(r.rows[0]!.base);
}

/**
 * Contraseña del rol de un cliente: HMAC-SHA256(secreto, nombre). No se guarda en ningún lado
 * ni entra en los backups; se re-deriva cuando hace falta (ADR-004).
 */
export function derivarPassword(cfg: Pick<ConfigBase, 'TENANT_DB_PASSWORD_SECRET'>, rol: string): string {
  return createHmac('sha256', cfg.TENANT_DB_PASSWORD_SECRET).update(rol).digest('base64url');
}

/**
 * Pool del rol migrador (CREATEDB + CREATEROLE, sin superusuario). Solo lo usan los comandos
 * aparte (migrar, crear-cliente, actualizar-cliente) y las pruebas; nunca la API (ADR-014).
 */
export function poolMigrador(cfg: ConfigMigrador, database: string = cfg.CONTROL_DB, max = 2): pg.Pool {
  return new pg.Pool({
    host: cfg.PG_HOST,
    port: cfg.PG_PORT,
    user: cfg.MIGRADOR_USER,
    password: cfg.MIGRADOR_PASSWORD,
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
  /** Semilla de la config de cada módulo (tenant_modules.config, del yaml). La efectiva: ResolverConfig. */
  configModulos: Record<string, Record<string, unknown>>;
  moneda: { codigo: string; decimales: number };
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
    private readonly cfg: ConfigBase,
    private readonly ttlMs = 30_000,
  ) {
    this.control = new pg.Pool({
      host: cfg.PG_HOST,
      port: cfg.PG_PORT,
      user: ROL_CONTROL,
      password: derivarPassword(cfg, ROL_CONTROL),
      database: cfg.CONTROL_DB,
      max: 3,
    });
  }

  async info(slug: string): Promise<InfoTenant | null> {
    if (!SLUG_RE.test(slug)) return null;
    const c = this.cache.get(slug);
    if (c && c.hasta > Date.now()) return c.info;
    const t = await this.control.query<{ activo: boolean; moneda_codigo: string; moneda_decimales: number }>(
      'SELECT activo, moneda_codigo, moneda_decimales FROM tenants WHERE slug = $1',
      [slug],
    );
    let info: InfoTenant | null = null;
    if (t.rows[0]) {
      const m = await this.control.query<{ modulo_id: string; offline: boolean; config: Record<string, unknown> }>(
        'SELECT modulo_id, offline, config FROM tenant_modules WHERE tenant_slug = $1 AND habilitado ORDER BY modulo_id',
        [slug],
      );
      info = {
        slug,
        activo: t.rows[0].activo,
        modulos: m.rows.map((r) => r.modulo_id),
        modulosOffline: new Set(m.rows.filter((r) => r.offline).map((r) => r.modulo_id)),
        configModulos: Object.fromEntries(m.rows.map((r) => [r.modulo_id, r.config])),
        moneda: { codigo: t.rows[0].moneda_codigo, decimales: t.rows[0].moneda_decimales },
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

  /** Slugs de todos los clientes (para tareas como la retención). */
  async slugs(): Promise<string[]> {
    const r = await this.control.query<{ slug: string }>('SELECT slug FROM tenants ORDER BY slug');
    return r.rows.map((x) => x.slug);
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
