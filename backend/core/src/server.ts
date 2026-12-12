import { catalogoModulos, modulosBackend } from '../modules.generated.js';
import { construirApp } from './app.js';
import { cargarConfig } from './config.js';
import { asegurarTodo } from './db/provision.js';
import { programarRetencion } from './retencion/listar.js';

const cfg = cargarConfig();
await asegurarTodo(cfg, catalogoModulos);
const { app } = await construirApp({ cfg, modulos: modulosBackend });
const detenerRetencion = programarRetencion(cfg, app.log);

const cerrar = async (): Promise<void> => {
  detenerRetencion();
  await app.close();
  process.exit(0);
};
process.on('SIGTERM', () => void cerrar());
process.on('SIGINT', () => void cerrar());

await app.listen({ host: '0.0.0.0', port: cfg.PORT });
