// GENERADO por tools/build_client. NO EDITAR A MANO.
// Catálogo de módulos de todos los clientes que comparten este servidor (mismo server_url).

import type { ModuloBackend, ModuloCatalogo } from './src/modules/tipos.js';

export const catalogoModulos: ModuloCatalogo[] = [
  {
    id: "clientes",
    paquete: "clientes_mock",
    version: "0.1.0",
    offline: true,
    dependsOn: [],
    permisos: ["clientes.ver"],
    backend: false,
  },
  {
    id: "revision",
    paquete: "revision_mock",
    version: "0.1.0",
    offline: false,
    dependsOn: ["clientes"],
    permisos: ["revision.ver", "revision.decidir"],
    backend: false,
  },
];

export const modulosPorTenant: Record<string, string[]> = {
  demo: ["clientes", "revision"],
};

export const modulosBackend: Record<string, ModuloBackend> = {
};
