#!/usr/bin/env bash
# Crea un cliente a partir de clients/<slug>.yaml (servicio "migrador", ADR-014).
#   infra/scripts/crear-cliente.sh <slug> [--modulos a,b] [--jefe usuario]
# Contraseña del primer jefe: variable COBRO_JEFE_PASSWORD; si no existe, se genera y se
# muestra una sola vez.
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
docker compose --profile tools run --rm -T ${COBRO_JEFE_PASSWORD:+-e COBRO_JEFE_PASSWORD} migrador \
  node dist/backend/core/src/cli/crear-cliente.js "$@"
