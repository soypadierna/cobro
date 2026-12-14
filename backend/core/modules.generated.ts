// GENERADO por tools/build_client. NO EDITAR A MANO.
// Catálogo de módulos de todos los clientes que comparten este servidor (mismo server_url).

import type { ModuloBackend, ModuloCatalogo } from './src/modules/tipos.js';
import * as m_clientes from '../../modules_mock/clientes_mock/backend/index.js';

export const catalogoModulos: ModuloCatalogo[] = [
  {
    id: "clientes",
    paquete: "clientes_mock",
    version: "0.1.0",
    offline: true,
    dependsOn: [],
    permisos: ["clientes.ver"],
    backend: true,
    proveeBackend: ["ClientesBackendContract"],
    requiereBackend: [],
    rutaBackend: "modules_mock/clientes_mock/backend",
  },
];

export const modulosBackend: Record<string, ModuloBackend> = {
  "clientes": m_clientes,
};
