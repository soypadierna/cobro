#!/usr/bin/env bash
# Aplica clients/<slug>.yaml a un cliente existente: nombre, moneda, módulos y su config.
#   infra/scripts/actualizar-cliente.sh <slug>
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
docker compose --profile tools run --rm -T migrador node dist/backend/core/src/cli/actualizar-cliente.js "$@"
