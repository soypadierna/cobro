#!/usr/bin/env bash
# Migra la base de control y las de todos los clientes, y re-deriva las contraseñas de los
# roles. Corre en el servicio "migrador" (rol sin superusuario), nunca dentro de la API.
#   infra/scripts/migrar.sh
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
docker compose --profile tools run --rm -T migrador node dist/backend/core/src/cli/migrar.js
