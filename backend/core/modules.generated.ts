// GENERADO por tools/build_client. NO EDITAR A MANO.
// Catálogo de módulos de todos los clientes que comparten este servidor (mismo server_url).

import type { ModuloBackend, ModuloCatalogo } from './src/modules/tipos.js';
import * as m_clientes from '../../modules_mock/clientes_mock/backend/index.js';
import * as m_revision from '../../modules_mock/revision_mock/backend/index.js';
import * as m_solicitud from '../../backend/modules/solicitud/index.js';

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
  {
    id: "revision",
    paquete: "revision_mock",
    version: "0.1.0",
    offline: false,
    dependsOn: ["clientes"],
    permisos: ["revision.ver", "revision.decidir"],
    backend: true,
    proveeBackend: [],
    requiereBackend: ["SolicitudesContract"],
    rutaBackend: "modules_mock/revision_mock/backend",
  },
  {
    id: "solicitud",
    paquete: "solicitud",
    version: "0.1.0",
    offline: true,
    dependsOn: ["clientes"],
    permisos: ["solicitud.crear", "solicitud.ver_propias", "solicitud.ver_todas", "solicitud.corregir"],
    backend: true,
    proveeBackend: ["SolicitudesContract"],
    requiereBackend: ["ClientesBackendContract"],
    rutaBackend: "backend/modules/solicitud",
    rolesPorDefecto: {
      analista: ["solicitud.crear", "solicitud.ver_propias", "solicitud.corregir"],
      cobrador: ["solicitud.crear", "solicitud.ver_propias", "solicitud.corregir"],
      supervisor: ["solicitud.ver_todas"],
    },
  },
];

export const modulosBackend: Record<string, ModuloBackend> = {
  "clientes": m_clientes,
  "revision": m_revision,
  "solicitud": m_solicitud,
};
