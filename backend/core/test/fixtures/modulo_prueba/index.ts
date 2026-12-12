import { join } from 'node:path';
import type { FastifyInstance } from 'fastify';
import type { FuenteMigraciones } from '../../../src/db/migrate.js';
import type { ModuleContext, ModuloBackend, ModuloCatalogo } from '../../../src/modules/tipos.js';

export const catalogo: ModuloCatalogo = {
  id: 'notas',
  paquete: 'notas_prueba',
  version: '0.1.0',
  offline: true,
  dependsOn: [],
  permisos: ['notas.ver', 'notas.crear'],
  backend: false, // sus migraciones se pasan explícitamente en las pruebas
};

export const migraciones: FuenteMigraciones = { modulo: 'notas', dir: join(import.meta.dirname, 'migrations') };

export const modulo: ModuloBackend = {
  registerModule(app: FastifyInstance, ctx: ModuleContext) {
    app.get('/notas', { preHandler: ctx.requierePermiso('notas.ver') }, async (req) =>
      ctx.conTransaccion(req, async (db) => (await db.query('SELECT id, texto FROM prueba_notas ORDER BY id')).rows),
    );
    app.post('/notas', { preHandler: ctx.requierePermiso('notas.crear') }, async (req, reply) => {
      const texto = (req.body as { texto?: unknown }).texto;
      if (typeof texto !== 'string') return reply.code(400).send({ codigo: 'solicitud_invalida' });
      const id = await ctx.conTransaccion(req, async (db) => {
        const r = await db.query<{ id: string }>(
          'INSERT INTO prueba_notas (texto, creado_por) VALUES ($1, $2) RETURNING id',
          [texto, req.sesion!.usuarioId],
        );
        return r.rows[0]!.id;
      });
      return reply.code(201).send({ id });
    });
  },
};
