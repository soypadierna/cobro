import type { FastifyInstance, ModuleContext } from '../../core/src/sdk.js';
import { configDeclarada, validarConfig } from './config.js';
import { rutasSolicitud } from './rutas.js';
import { crearServicio } from './servicio.js';
import { crearManejadorSync } from './sync.js';
import { verificadorOcr } from './verificacion.js';

/**
 * Módulo solicitud (backend). Dueño del estado de las solicitudes: provee SolicitudesContract
 * (lo consume revision) y requiere ClientesBackendContract (fiadores y clientes existentes).
 */
export async function registerModule(app: FastifyInstance, ctx: ModuleContext): Promise<void> {
  const servicio = crearServicio(ctx, () => ctx.contrato('ClientesBackendContract'), verificadorOcr(ctx));
  ctx.proveer('SolicitudesContract', servicio.contrato);
  ctx.registrarManejadorSync('solicitud', crearManejadorSync(servicio));
  rutasSolicitud(app, ctx, servicio);
}

export { validarConfig };
export const config = configDeclarada;
