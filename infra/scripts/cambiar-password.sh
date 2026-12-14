#!/usr/bin/env bash
# Cambia la contraseña de un usuario. La nueva va en la variable COBRO_PASSWORD.
#   COBRO_PASSWORD=... infra/scripts/cambiar-password.sh <slug> <usuario>
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
: "${COBRO_PASSWORD:?falta COBRO_PASSWORD}"
docker compose --profile tools run --rm -T -e COBRO_PASSWORD migrador \
  node dist/backend/core/src/cli/cambiar-password.js "$@"
