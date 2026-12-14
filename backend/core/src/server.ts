import { catalogoModulos, modulosBackend } from '../modules.generated.js';
import { construirApp } from './app.js';
import { cargarConfig } from './config.js';
import { programarRetencion } from './retencion/listar.js';

// La API NO migra ni toca roles: eso lo hace el comando aparte "migrar" con el rol
// migrador (ADR-014). En runtime solo usa el rol de control y los roles de cada cliente.
const cfg = cargarConfig();
const { app, tenants } = await construirApp({ cfg, modulos: modulosBackend, catalogo: catalogoModulos });
const detenerRetencion = programarRetencion(cfg, tenants, app.log);

const cerrar = async (): Promise<void> => {
  detenerRetencion();
  await app.close();
  process.exit(0);
};
process.on('SIGTERM', () => void cerrar());
process.on('SIGINT', () => void cerrar());

await app.listen({ host: '0.0.0.0', port: cfg.PORT });
