/**
 * Lo único que importan los backends de módulos que viven fuera de backend/ (p. ej.
 * modules_mock/<m>/backend): desde ahí no se resuelven los paquetes de npm, así que el core
 * re-exporta lo que necesitan. Un módulo nunca importa a otro módulo (ADR-015).
 */
export type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
export { z } from 'zod';
export type { ModuleContext, ModuloBackend } from './modules/tipos.js';
export { declararConfig, ConfigInvalida, type MetaCampoConfig, type ConfigDeclarada } from './modules/config_declarada.js';
export * from './contracts/index.js';
export type { CifradorCampos } from './cripto/campos.js';
export type { ActorSync, CambioSync, ManejadorSync, OpSync, ResultadoOp } from './sync/tipos.js';
