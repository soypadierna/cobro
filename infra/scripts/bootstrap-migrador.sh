#!/usr/bin/env bash
# Crea o repara el rol migrador en un volumen de PostgreSQL ya existente (ADR-014).
# Usa el superusuario SOLO dentro del contenedor postgres (socket local); la API nunca lo ve.
#   infra/scripts/bootstrap-migrador.sh
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."
docker compose exec -T postgres sh -c '
psql -q -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres \
  -v u="$MIGRADOR_USER" -v p="$MIGRADOR_PASSWORD" <<'"'"'SQL'"'"'
SELECT format($$CREATE ROLE %I LOGIN NOSUPERUSER CREATEDB CREATEROLE$$, :'"'"'u'"'"')
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'"'"'u'"'"') \gexec
SELECT format($$ALTER ROLE %I LOGIN NOSUPERUSER CREATEDB CREATEROLE PASSWORD %L$$, :'"'"'u'"'"', :'"'"'p'"'"') \gexec
SQL'
echo "Rol migrador listo."
