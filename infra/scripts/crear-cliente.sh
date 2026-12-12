#!/usr/bin/env bash
# Crea un cliente en el servidor de este país (dentro del contenedor api).
#   infra/scripts/crear-cliente.sh <slug> [--nombre "Nombre"] [--modulos a,b] [--jefe usuario]
# Contraseña del primer jefe: variable COBRO_JEFE_PASSWORD; si no existe, se genera y se
# muestra una sola vez. Los módulos por defecto salen de clients/<slug>.yaml (vía build tool).
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
docker compose exec -T ${COBRO_JEFE_PASSWORD:+-e COBRO_JEFE_PASSWORD} api node dist/core/src/cli/crear-cliente.js "$@"
