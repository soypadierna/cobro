import { existsSync } from 'node:fs';
import pg from 'pg';
import type { ConfigMigrador } from '../config.js';
import type { ModuloCatalogo } from '../modules/tipos.js';
import { aplicarMigraciones, migracionesCore, migracionesModulo, type FuenteMigraciones } from './migrate.js';
import { derivarPassword, nombreBdTenant, poolMigrador, ROL_CONTROL, validarSlug } from './tenants.js';

// Todo este archivo corre con el rol migrador (CREATEDB + CREATEROLE, sin superusuario),
// desde los comandos aparte "migrar", "crear-cliente" y "actualizar-cliente" (ADR-014).

const ident = (s: string): string => pg.escapeIdentifier(s);
const literal = (s: string): string => pg.escapeLiteral(s);

export interface Moneda {
  /** Código ISO 4217, p. ej. COP. */
  codigo: string;
  /** Decimales de la unidad mínima (COP 0, CRC 2...). Los montos se guardan como enteros en esa unidad. */
  decimales: number;
}

/** Un módulo habilitado para un cliente, con su configuración (tenant_modules.config). */
export interface ModuloTenant {
  modulo: ModuloCatalogo;
  config: Record<string, unknown>;
}

/**
 * Crea/actualiza un rol de LOGIN sin privilegios, con la contraseña derivada (idempotente).
 * En PostgreSQL 16 el migrador recibe ADMIN sobre los roles que crea, y con eso puede
 * cambiarles la contraseña después (p. ej. tras un restore).
 */
async function asegurarRol(c: pg.ClientBase, cfg: ConfigMigrador, rol: string): Promise<void> {
  const existe = await c.query('SELECT 1 FROM pg_roles WHERE rolname = $1', [rol]);
  const pass = literal(derivarPassword(cfg, rol));
  if (existe.rowCount === 0) {
    await c.query(`CREATE ROLE ${ident(rol)} LOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD ${pass}`);
  } else {
    await c.query(`ALTER ROLE ${ident(rol)} LOGIN PASSWORD ${pass}`);
  }
}

/** Crea una base (propiedad del migrador) si no existe. */
async function asegurarBase(cfg: ConfigMigrador, nombre: string): Promise<boolean> {
  const pool = poolMigrador(cfg, 'postgres', 1);
  try {
    const r = await pool.query('SELECT 1 FROM pg_database WHERE datname = $1', [nombre]);
    if (r.rowCount) return false;
    await pool.query(`CREATE DATABASE ${ident(nombre)} ENCODING 'UTF8' TEMPLATE template0`);
    await pool.query(`REVOKE ALL ON DATABASE ${ident(nombre)} FROM PUBLIC`);
    return true;
  } finally {
    await pool.end();
  }
}

/** Base de control: la crea si falta, la migra y deja el rol de solo lectura de la API. */
export async function asegurarControl(cfg: ConfigMigrador): Promise<string[]> {
  await asegurarBase(cfg, cfg.CONTROL_DB);
  const pool = poolMigrador(cfg);
  try {
    const c = await pool.connect();
    try {
      const aplicadas = await aplicarMigraciones(c, [migracionesCore('control')]);
      await asegurarRol(c, cfg, ROL_CONTROL);
      await c.query(`GRANT CONNECT ON DATABASE ${ident(cfg.CONTROL_DB)} TO ${ident(ROL_CONTROL)}`);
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
    if (!m.backend) continue;
    const fuente = migracionesModulo(m);
    if (existsSync(fuente.dir)) f.push(fuente);
  }
  return f;
}

/**
 * Migra la base de un cliente (core + módulos habilitados), registra los permisos de sus
 * módulos y aplica los privilegios mínimos de su rol. Un permiso nuevo se asigna a `jefe`
 * y a los roles por defecto que declare el módulo; si luego se le quita a un rol, no vuelve.
 */
export async function migrarTenant(
  cfg: ConfigMigrador,
  slug: string,
  modulos: ModuloCatalogo[],
  fuentesExtra: FuenteMigraciones[] = [],
): Promise<string[]> {
  const nombre = nombreBdTenant(slug);
  const pool = poolMigrador(cfg, nombre, 1);
  try {
    const c = await pool.connect();
    try {
      const aplicadas = await aplicarMigraciones(c, [...fuentesTenant(modulos), ...fuentesExtra]);
      for (const m of modulos) {
        for (const permiso of m.permisos) {
          const nuevo = await c.query(
            'INSERT INTO permisos (codigo, modulo) VALUES ($1, $2) ON CONFLICT (codigo) DO NOTHING',
            [permiso, m.id],
          );
          if (!nuevo.rowCount) continue;
          const roles = new Set(['jefe']);
          for (const [rol, permisos] of Object.entries(m.rolesPorDefecto ?? {})) {
            if (permisos.includes(permiso)) roles.add(rol);
          }
          for (const rol of roles) {
            await c.query('INSERT INTO roles_permisos (rol, permiso) VALUES ($1, $2) ON CONFLICT DO NOTHING', [
              rol,
              permiso,
            ]);
          }
        }
      }
      const r = ident(nombre);
      await c.query(`GRANT CONNECT, TEMPORARY ON DATABASE ${r} TO ${r}`);
      await c.query(`GRANT USAGE ON SCHEMA public TO ${r}`);
      await c.query(`GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO ${r}`);
      await c.query(`GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO ${r}`);
      // Auditoría: solo agregar y leer. Migraciones y catálogos: solo leer.
      await c.query(`REVOKE UPDATE, DELETE, TRUNCATE ON auditoria FROM ${r}`);
      await c.query(`REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON schema_migraciones, roles, permisos FROM ${r}`);
      // Tablas append-only de los módulos (las marcan con COMMENT 'cobro:append-only').
      const appendOnly = await c.query<{ relname: string }>(
        `SELECT c.relname FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
          WHERE n.nspname = 'public' AND c.relkind = 'r' AND obj_description(c.oid, 'pg_class') = 'cobro:append-only'`,
      );
      for (const t of appendOnly.rows) {
        await c.query(`REVOKE UPDATE, DELETE, TRUNCATE ON ${ident(t.relname)} FROM ${r}`);
      }
      return aplicadas;
    } finally {
      c.release();
    }
  } finally {
    await pool.end();
  }
}

export interface DatosTenant {
  slug: string;
  nombre: string;
  moneda: Moneda;
  modulos: ModuloTenant[];
}

/**
 * Escribe nombre, moneda y módulos en la base de control. La config del yaml es la semilla: se
 * escribe al crear el cliente o al habilitar un módulo; después la edita el cliente (ADR-022) y
 * solo se pisa con [forzarConfig].
 */
async function escribirControl(
  c: pg.ClientBase,
  cfg: ConfigMigrador,
  t: DatosTenant,
  nuevo: boolean,
  forzarConfig = false,
): Promise<void> {
  if (nuevo) {
    await c.query(
      'INSERT INTO tenants (slug, nombre, pais, moneda_codigo, moneda_decimales) VALUES ($1, $2, $3, $4, $5)',
      [t.slug, t.nombre, cfg.COBRO_PAIS, t.moneda.codigo, t.moneda.decimales],
    );
  } else {
    await c.query(
      'UPDATE tenants SET nombre = $2, moneda_codigo = $3, moneda_decimales = $4, ultima_interaccion = now() WHERE slug = $1',
      [t.slug, t.nombre, t.moneda.codigo, t.moneda.decimales],
    );
  }
  for (const { modulo: m, config } of t.modulos) {
    await c.query(
      `INSERT INTO tenant_modules (tenant_slug, modulo_id, version, offline, config, habilitado)
       VALUES ($1, $2, $3, $4, $5, true)
       ON CONFLICT (tenant_slug, modulo_id) DO UPDATE
         SET version = EXCLUDED.version, offline = EXCLUDED.offline,
             config = CASE WHEN $6 THEN EXCLUDED.config ELSE tenant_modules.config END,
             habilitado = true, actualizado = now(), ultima_interaccion = now()`,
      [t.slug, m.id, m.version, m.offline, JSON.stringify(config), forzarConfig],
    );
  }
  // Los módulos que ya no están en el yaml se deshabilitan (sus datos se conservan).
  await c.query(
    `UPDATE tenant_modules SET habilitado = false, actualizado = now()
      WHERE tenant_slug = $1 AND habilitado AND NOT (modulo_id = ANY($2::text[]))`,
    [t.slug, t.modulos.map((x) => x.modulo.id)],
  );
}

/** Crea la base de un cliente, su rol y su registro en la base de control, y la migra. */
export async function crearTenant(
  cfg: ConfigMigrador,
  t: DatosTenant,
  opciones?: { fuentesExtra?: FuenteMigraciones[] },
): Promise<string[]> {
  validarSlug(t.slug);
  const nombre = nombreBdTenant(t.slug);
  const pool = poolMigrador(cfg);
  try {
    const c = await pool.connect();
    try {
      const existe = await c.query('SELECT 1 FROM tenants WHERE slug = $1', [t.slug]);
      if (existe.rowCount) throw new Error(`El cliente "${t.slug}" ya existe; usa actualizar-cliente`);
      await asegurarRol(c, cfg, nombre);
      if (!(await asegurarBase(cfg, nombre))) {
        throw new Error(`La base ${nombre} ya existe sin registro en control; revísala a mano`);
      }
      await c.query('BEGIN');
      try {
        await escribirControl(c, cfg, t, true);
        await c.query('COMMIT');
      } catch (e) {
        await c.query('ROLLBACK');
        throw e;
      }
    } finally {
      c.release();
    }
  } finally {
    await pool.end();
  }
  return migrarTenant(cfg, t.slug, t.modulos.map((m) => m.modulo), opciones?.fuentesExtra);
}

/**
 * Aplica a un cliente existente lo que diga su yaml: nombre, moneda y módulos. Migra los módulos
 * nuevos (con la config del yaml como semilla). Los que ya no están quedan deshabilitados (no se
 * borra nada). La config de los módulos que ya tenía no se toca, salvo con [forzarConfig]: entonces
 * el yaml reemplaza la semilla y se borra lo editado desde la API (queda en la auditoría).
 */
export async function actualizarTenant(
  cfg: ConfigMigrador,
  t: DatosTenant,
  opciones: { forzarConfig?: boolean } = {},
): Promise<string[]> {
  const forzar = opciones.forzarConfig ?? false;
  const pool = poolMigrador(cfg);
  try {
    const c = await pool.connect();
    try {
      const existe = await c.query('SELECT 1 FROM tenants WHERE slug = $1', [t.slug]);
      if (!existe.rowCount) throw new Error(`El cliente "${t.slug}" no existe; usa crear-cliente`);
      await c.query('BEGIN');
      try {
        await escribirControl(c, cfg, t, false, forzar);
        await c.query('COMMIT');
      } catch (e) {
        await c.query('ROLLBACK');
        throw e;
      }
    } finally {
      c.release();
    }
  } finally {
    await pool.end();
  }
  const aplicadas = await migrarTenant(cfg, t.slug, t.modulos.map((m) => m.modulo));
  if (forzar) await borrarConfigEditada(cfg, t.slug, t.modulos.map((m) => m.modulo.id));
  return aplicadas;
}

/** Borra la config editada desde la API de esos módulos (vuelve a valer la del yaml). */
async function borrarConfigEditada(cfg: ConfigMigrador, slug: string, modulos: string[]): Promise<void> {
  const pool = poolMigrador(cfg, nombreBdTenant(slug), 1);
  try {
    const c = await pool.connect();
    try {
      await c.query('BEGIN');
      const r = await c.query<{ id: string }>('DELETE FROM config_modulos WHERE id = ANY($1::text[]) RETURNING id', [modulos]);
      for (const { id } of r.rows) {
        await c.query(
          `INSERT INTO auditoria (accion, entidad, entidad_id) VALUES ('config.forzada', 'config_modulos', $1)`,
          [id],
        );
      }
      await c.query('COMMIT');
    } catch (e) {
      await c.query('ROLLBACK');
      throw e;
    } finally {
      c.release();
    }
  } finally {
    await pool.end();
  }
}

/**
 * Comando "migrar": migra la base de control y la de cada cliente con sus módulos habilitados,
 * y re-deriva las contraseñas de los roles (p. ej. tras un restore, ADR-004).
 */
export async function migrarTodo(cfg: ConfigMigrador, catalogo: ModuloCatalogo[]): Promise<string[]> {
  const aplicadas = (await asegurarControl(cfg)).map((m) => `control: ${m}`);
  const pool = poolMigrador(cfg);
  try {
    const tenants = await pool.query<{ slug: string }>('SELECT slug FROM tenants ORDER BY slug');
    for (const { slug } of tenants.rows) {
      const c = await pool.connect();
      try {
        await asegurarRol(c, cfg, nombreBdTenant(slug));
      } finally {
        c.release();
      }
      const habilitados = await pool.query<{ modulo_id: string }>(
        'SELECT modulo_id FROM tenant_modules WHERE tenant_slug = $1 AND habilitado',
        [slug],
      );
      const ids = new Set(habilitados.rows.map((r) => r.modulo_id));
      const desconocidos = [...ids].filter((id) => !catalogo.some((m) => m.id === id));
      if (desconocidos.length) {
        throw new Error(`El cliente "${slug}" tiene módulos que este build no trae: ${desconocidos.join(', ')}`);
      }
      const r = await migrarTenant(cfg, slug, catalogo.filter((m) => ids.has(m.id)));
      aplicadas.push(...r.map((m) => `${slug}: ${m}`));
    }
  } finally {
    await pool.end();
  }
  return aplicadas;
}

/** Crea un usuario con su hash ya calculado. */
export async function insertarUsuario(
  cfg: ConfigMigrador,
  slug: string,
  u: { usuario: string; nombre: string; rol: string; passwordHash: string },
): Promise<string> {
  const pool = poolMigrador(cfg, nombreBdTenant(slug), 1);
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

/** Cambia la contraseña de un usuario existente (comando cambiar-password). */
export async function cambiarPasswordUsuario(
  cfg: ConfigMigrador,
  slug: string,
  usuario: string,
  passwordHash: string,
): Promise<boolean> {
  const pool = poolMigrador(cfg, nombreBdTenant(slug), 1);
  try {
    const r = await pool.query('UPDATE usuarios SET password_hash = $2 WHERE usuario = $1', [
      usuario.toLowerCase(),
      passwordHash,
    ]);
    return (r.rowCount ?? 0) > 0;
  } finally {
    await pool.end();
  }
}

/** Borra un cliente por completo. Solo para pruebas automáticas. */
export async function eliminarTenantSoloPruebas(cfg: ConfigMigrador, slug: string): Promise<void> {
  if (cfg.NODE_ENV !== 'test') throw new Error('eliminarTenantSoloPruebas solo corre con NODE_ENV=test');
  const nombre = nombreBdTenant(slug);
  const pool = poolMigrador(cfg, 'postgres', 1);
  try {
    await pool.query(`DROP DATABASE IF EXISTS ${ident(nombre)} WITH (FORCE)`);
  } finally {
    await pool.end();
  }
  const control = poolMigrador(cfg);
  try {
    await control.query('DELETE FROM tenants WHERE slug = $1', [slug]);
    await control.query(`DROP ROLE IF EXISTS ${ident(nombre)}`);
  } finally {
    await control.end();
  }
}
