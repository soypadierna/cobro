import { existsSync } from 'node:fs';
import pg from 'pg';
import type { Config } from '../config.js';
import type { ModuloCatalogo } from '../modules/tipos.js';
import { aplicarMigraciones, migracionesCore, migracionesModulo, type FuenteMigraciones } from './migrate.js';
import { derivarPassword, nombreBdTenant, poolAdmin, ROL_CONTROL, validarSlug } from './tenants.js';

const ident = (s: string): string => pg.escapeIdentifier(s);
const literal = (s: string): string => pg.escapeLiteral(s);

/** Crea/actualiza un rol con la contraseña derivada (idempotente). */
async function asegurarRol(admin: pg.ClientBase, cfg: Config, rol: string): Promise<void> {
  const existe = await admin.query('SELECT 1 FROM pg_roles WHERE rolname = $1', [rol]);
  const pass = literal(derivarPassword(cfg, rol));
  if (existe.rowCount === 0) {
    await admin.query(`CREATE ROLE ${ident(rol)} LOGIN NOINHERIT NOCREATEDB NOCREATEROLE PASSWORD ${pass}`);
  } else {
    await admin.query(`ALTER ROLE ${ident(rol)} LOGIN PASSWORD ${pass}`);
  }
}

/** Migraciones de la base de control + rol de solo lectura para la API. */
export async function asegurarControl(cfg: Config): Promise<string[]> {
  const pool = poolAdmin(cfg);
  try {
    const c = await pool.connect();
    try {
      const aplicadas = await aplicarMigraciones(c, [migracionesCore('control')]);
      await asegurarRol(c, cfg, ROL_CONTROL);
      await c.query(`REVOKE ALL ON DATABASE ${ident(cfg.POSTGRES_DB)} FROM PUBLIC`);
      await c.query(`GRANT CONNECT ON DATABASE ${ident(cfg.POSTGRES_DB)} TO ${ident(ROL_CONTROL)}`);
      await c.query(`GRANT USAGE ON SCHEMA public TO ${ident(ROL_CONTROL)}`);
      await c.query(`GRANT SELECT ON tenants, tenant_modules TO ${ident(ROL_CONTROL)}`);
      return aplicadas;
    } finally {
      c.release();
    }
  } finally {
    await pool.end();
  }
}

function fuentesTenant(modulos: ModuloCatalogo[]): FuenteMigraciones[] {
  const f: FuenteMigraciones[] = [migracionesCore('tenant')];
  for (const m of modulos) {
    const fuente = migracionesModulo(m.id);
    if (m.backend && existsSync(fuente.dir)) f.push(fuente);
  }
  return f;
}

/**
 * Migra la base de un cliente (core + módulos habilitados), registra los permisos de sus
 * módulos (el rol jefe los recibe todos) y aplica los privilegios mínimos de su rol.
 */
export async function migrarTenant(
  cfg: Config,
  slug: string,
  modulos: ModuloCatalogo[],
  fuentesExtra: FuenteMigraciones[] = [],
): Promise<string[]> {
  const nombre = nombreBdTenant(slug);
  const pool = poolAdmin(cfg, nombre, 1);
  try {
    const c = await pool.connect();
    try {
      const aplicadas = await aplicarMigraciones(c, [...fuentesTenant(modulos), ...fuentesExtra]);
      for (const m of modulos) {
        for (const permiso of m.permisos) {
          await c.query(
            'INSERT INTO permisos (codigo, modulo) VALUES ($1, $2) ON CONFLICT (codigo) DO NOTHING',
            [permiso, m.id],
          );
          await c.query(
            "INSERT INTO roles_permisos (rol, permiso) VALUES ('jefe', $1) ON CONFLICT DO NOTHING",
            [permiso],
          );
        }
      }
      const r = ident(nombre);
      await c.query(`GRANT USAGE ON SCHEMA public TO ${r}`);
      await c.query(`GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO ${r}`);
      await c.query(`GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO ${r}`);
      // Auditoría: solo agregar y leer. Migraciones y catálogos: solo leer.
      await c.query(`REVOKE UPDATE, DELETE, TRUNCATE ON auditoria FROM ${r}`);
      await c.query(`REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON schema_migraciones, roles, permisos FROM ${r}`);
      return aplicadas;
    } finally {
      c.release();
    }
  } finally {
    await pool.end();
  }
}

export interface NuevoTenant {
  slug: string;
  nombre: string;
  modulos: ModuloCatalogo[];
}

/** Crea la base de un cliente, su rol y su registro en la base de control. */
export async function crearTenant(
  cfg: Config,
  t: NuevoTenant,
  opciones?: { fuentesExtra?: FuenteMigraciones[] },
): Promise<string[]> {
  validarSlug(t.slug);
  const nombre = nombreBdTenant(t.slug);
  const pool = poolAdmin(cfg);
  try {
    const c = await pool.connect();
    try {
      const existe = await c.query('SELECT 1 FROM tenants WHERE slug = $1', [t.slug]);
      if (existe.rowCount) throw new Error(`El cliente "${t.slug}" ya existe`);
      const bd = await c.query('SELECT 1 FROM pg_database WHERE datname = $1', [nombre]);
      if (bd.rowCount) throw new Error(`La base ${nombre} ya existe sin registro en control; revísala a mano`);

      await asegurarRol(c, cfg, nombre);
      await c.query(`CREATE DATABASE ${ident(nombre)} ENCODING 'UTF8' TEMPLATE template0`);
      await c.query(`REVOKE ALL ON DATABASE ${ident(nombre)} FROM PUBLIC`);
      await c.query(`GRANT CONNECT, TEMPORARY ON DATABASE ${ident(nombre)} TO ${ident(nombre)}`);

      await c.query('BEGIN');
      await c.query('INSERT INTO tenants (slug, nombre, pais) VALUES ($1, $2, $3)', [t.slug, t.nombre, cfg.COBRO_PAIS]);
      for (const m of t.modulos) {
        await c.query(
          'INSERT INTO tenant_modules (tenant_slug, modulo_id, version, offline) VALUES ($1, $2, $3, $4)',
          [t.slug, m.id, m.version, m.offline],
        );
      }
      await c.query('COMMIT');
    } finally {
      c.release();
    }
  } finally {
    await pool.end();
  }
  return migrarTenant(cfg, t.slug, t.modulos, opciones?.fuentesExtra);
}

/** Al arrancar: re-deriva contraseñas de roles (p. ej. tras un restore) y migra todo. */
export async function asegurarTodo(cfg: Config, catalogo: ModuloCatalogo[]): Promise<void> {
  await asegurarControl(cfg);
  const pool = poolAdmin(cfg);
  try {
    const tenants = await pool.query<{ slug: string }>('SELECT slug FROM tenants ORDER BY slug');
    for (const { slug } of tenants.rows) {
      const nombre = nombreBdTenant(slug);
      const c = await pool.connect();
      try {
        await asegurarRol(c, cfg, nombre);
      } finally {
        c.release();
      }
      const habilitados = await pool.query<{ modulo_id: string }>(
        'SELECT modulo_id FROM tenant_modules WHERE tenant_slug = $1 AND habilitado',
        [slug],
      );
      const ids = new Set(habilitados.rows.map((r) => r.modulo_id));
      await migrarTenant(cfg, slug, catalogo.filter((m) => ids.has(m.id)));
    }
  } finally {
    await pool.end();
  }
}

/** Crea el primer usuario (o cualquier usuario) con su hash ya calculado. */
export async function insertarUsuario(
  cfg: Config,
  slug: string,
  u: { usuario: string; nombre: string; rol: string; passwordHash: string },
): Promise<string> {
  const pool = poolAdmin(cfg, nombreBdTenant(slug), 1);
  try {
    const r = await pool.query<{ id: string }>(
      'INSERT INTO usuarios (usuario, nombre, rol, password_hash) VALUES ($1, $2, $3, $4) RETURNING id',
      [u.usuario.toLowerCase(), u.nombre, u.rol, u.passwordHash],
    );
    return r.rows[0]!.id;
  } finally {
    await pool.end();
  }
}

/** Borra un cliente por completo. Solo para pruebas automáticas. */
export async function eliminarTenantSoloPruebas(cfg: Config, slug: string): Promise<void> {
  if (cfg.NODE_ENV !== 'test') throw new Error('eliminarTenantSoloPruebas solo corre con NODE_ENV=test');
  const nombre = nombreBdTenant(slug);
  const pool = poolAdmin(cfg);
  try {
    await pool.query(`DROP DATABASE IF EXISTS ${ident(nombre)} WITH (FORCE)`);
    await pool.query('DELETE FROM tenants WHERE slug = $1', [slug]);
    await pool.query(`DROP ROLE IF EXISTS ${ident(nombre)}`);
  } finally {
    await pool.end();
  }
}
