#!/usr/bin/env bash
# Aplica clients/<slug>.yaml a un cliente existente: nombre, moneda y módulos. La config de los
# módulos que ya tenía solo se reemplaza con --forzar-config (ADR-022).
#   infra/scripts/actualizar-cliente.sh <slug> [--forzar-config]
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
docker compose --profile tools run --rm -T migrador node dist/backend/core/src/cli/actualizar-cliente.js "$@"
