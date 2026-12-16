import type { FastifyInstance, preHandlerHookHandler } from 'fastify';
import type pg from 'pg';
import { z } from 'zod';
import { conTransaccion, exigirPermiso } from '../auth/sesion.js';
import type { InfoTenant, Tenants } from '../db/tenants.js';
import { ErrorApi } from '../http/errores.js';
import { parsear } from '../http/validar.js';
import { ConfigInvalida, type EditorConfig } from '../modules/config_declarada.js';
import type { ModuloBackend } from '../modules/tipos.js';

const EDITAR = 'config.editar';

type Consultable = Pick<pg.ClientBase, 'query'>;

/** Config efectiva de los módulos de un cliente (ADR-022). */
export interface ResolverConfig {
  /**
   * La editada desde la API (config_modulos, en la base del cliente) o, si no hay, la semilla del
   * yaml (tenant_modules.config). Con config declarada, validada y con sus defectos.
   */
  de(db: Consultable, info: InfoTenant, id: string): Promise<{ config: Record<string, unknown>; version: number }>;
  /** La de todos los módulos habilitados (para /me). */
  todas(db: Consultable, info: InfoTenant): Promise<Record<string, Record<string, unknown>>>;
}

export function crearResolverConfig(modulos: Record<string, ModuloBackend>): ResolverConfig {
  /** Completa defectos nuevos; si ya no valida (p. ej. el módulo cambió), se entrega tal cual. */
  const normalizar = (id: string, cruda: Record<string, unknown>): Record<string, unknown> => {
    const decl = modulos[id]?.config;
    if (!decl) return cruda;
    try {
      return decl.validar(cruda);
    } catch {
      return cruda;
    }
  };
  return {
    async de(db, info, id) {
      const r = await db.query<{ config: Record<string, unknown>; version: number }>(
        'SELECT config, version FROM config_modulos WHERE id = $1',
        [id],
      );
      const fila = r.rows[0];
      return fila
        ? { config: normalizar(id, fila.config), version: fila.version }
        : { config: normalizar(id, info.configModulos[id] ?? {}), version: 0 };
    },
    async todas(db, info) {
      const r = await db.query<{ id: string; config: Record<string, unknown> }>('SELECT id, config FROM config_modulos');
      const editadas = new Map(r.rows.map((f) => [f.id, f.config]));
      return Object.fromEntries(
        info.modulos.map((id) => [id, normalizar(id, editadas.get(id) ?? info.configModulos[id] ?? {})]),
      );
    },
  };
}

/** Igualdad de valores JSON sin depender del orden de las claves (jsonb lo cambia). */
function igual(a: unknown, b: unknown): boolean {
  if (a === b) return true;
  if (Array.isArray(a) || Array.isArray(b)) {
    return Array.isArray(a) && Array.isArray(b) && a.length === b.length && a.every((x, i) => igual(x, b[i]));
  }
  if (a && b && typeof a === 'object' && typeof b === 'object') {
    const ka = Object.keys(a).filter((k) => (a as Record<string, unknown>)[k] !== undefined);
    const kb = Object.keys(b).filter((k) => (b as Record<string, unknown>)[k] !== undefined);
    return ka.length === kb.length && ka.every((k) => igual((a as Record<string, unknown>)[k], (b as Record<string, unknown>)[k]));
  }
  return false;
}

const esquemaId = z.object({ id: z.string().regex(/^[a-z][a-z0-9_]*$/) });
const esquemaCambio = z.object({
  /** Solo las claves que cambian; las demás quedan como están. */
  valores: z.record(z.string(), z.unknown()),
  /** Versión leída en GET: si otro la cambió entretanto, 409. */
  version: z.number().int().nonnegative().optional(),
});

/**
 * GET /config/modulos (cualquier usuario del cliente: no tiene secretos) y
 * PUT /config/modulos/:id (permiso config.editar; auditado; solo campos con editor "jefe").
 */
export function rutasConfig(
  app: FastifyInstance,
  autenticar: preHandlerHookHandler,
  tenants: Tenants,
  modulos: Record<string, ModuloBackend>,
  resolver: ResolverConfig,
): void {
  // Los campos "superadmin" solo los cambia la plataforma (yaml + actualizar-cliente
  // --forzar-config): la API todavía no tiene sesiones de superadmin.
  const puede = (permisos: Set<string>) => (editor: EditorConfig) => editor === 'jefe' && permisos.has(EDITAR);

  app.get('/config/modulos', { preHandler: [autenticar] }, async (req) => {
    const s = req.sesion!;
    const info = await tenants.info(s.tenant);
    if (!info) throw new ErrorApi(404, 'cliente_no_encontrado');
    const salida = [];
    for (const id of info.modulos) {
      const decl = modulos[id]?.config;
      if (!decl) continue;
      const { config, version } = await resolver.de(s.pool, info, id);
      salida.push({ id, version, campos: decl.describir(config, puede(s.permisos)) });
    }
    return { modulos: salida };
  });

  app.put('/config/modulos/:id', { preHandler: [autenticar, exigirPermiso(EDITAR)] }, async (req) => {
    const { id } = parsear(esquemaId, req.params);
    const cambio = parsear(esquemaCambio, req.body);
    const s = req.sesion!;
    const info = await tenants.info(s.tenant);
    const decl = modulos[id]?.config;
    if (!info?.modulos.includes(id) || !decl) throw new ErrorApi(404, 'modulo_sin_config');

    return conTransaccion(req, async (db) => {
      // Bloquea la fila (si existe) para que dos PUT a la vez no se pisen.
      await db.query('SELECT 1 FROM config_modulos WHERE id = $1 FOR UPDATE', [id]);
      const actual = await resolver.de(db, info, id);
      if (cambio.version !== undefined && cambio.version !== actual.version) {
        throw new ErrorApi(409, 'config_desactualizada', 'Otro usuario cambió la configuración; vuelve a cargarla');
      }
      const desconocidos = Object.keys(cambio.valores).filter((k) => !(k in decl.campos));
      if (desconocidos.length) throw new ErrorApi(400, 'campo_desconocido', `Campos desconocidos: ${desconocidos.join(', ')}`);
      const cambiados = Object.keys(cambio.valores).filter((k) => !igual(cambio.valores[k], actual.config[k]));
      const ajenos = cambiados.filter((k) => !puede(s.permisos)(decl.campos[k]!.editor));
      if (ajenos.length) {
        throw new ErrorApi(403, 'campo_solo_superadmin', `Solo la plataforma puede cambiar: ${ajenos.join(', ')}`);
      }
      if (!cambiados.length) return { id, version: actual.version, config: actual.config };

      const nueva: Record<string, unknown> = { ...actual.config };
      for (const k of cambiados) {
        // null en un campo opcional lo quita.
        if (cambio.valores[k] === null) delete nueva[k];
        else nueva[k] = cambio.valores[k];
      }
      let config: Record<string, unknown>;
      try {
        config = decl.validar(nueva);
      } catch (e) {
        if (e instanceof ConfigInvalida) throw new ErrorApi(400, 'config_invalida', e.message);
        throw e;
      }
      const r = await db.query<{ version: number }>(
        `INSERT INTO config_modulos (id, config, version) VALUES ($1, $2, $3)
         ON CONFLICT (id) DO UPDATE SET config = EXCLUDED.config, version = config_modulos.version + 1, actualizado = now()
         RETURNING version`,
        [id, JSON.stringify(config), actual.version + 1],
      );
      // Qué campos cambiaron (los nombres, no los valores), además del registro del trigger.
      await db.query(
        `INSERT INTO auditoria (usuario_id, dispositivo_id, accion, entidad, entidad_id, diff)
         VALUES ($1, $2, 'config.editar', 'config_modulos', $3, $4)`,
        [s.usuarioId, s.dispositivoId, id, JSON.stringify({ campos: cambiados.sort() })],
      );
      return { id, version: r.rows[0]!.version, config };
    });
  });
}
