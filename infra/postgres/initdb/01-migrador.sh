#!/bin/sh
# Solo corre en un volumen nuevo (docker-entrypoint-initdb.d). Crea el rol migrador:
# CREATEDB + CREATEROLE, SIN superusuario (ADR-014). Volúmenes existentes:
# infra/scripts/bootstrap-migrador.sh
set -eu
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres \
  -v u="$MIGRADOR_USER" -v p="$MIGRADOR_PASSWORD" <<'SQL'
SELECT format('CREATE ROLE %I LOGIN NOSUPERUSER CREATEDB CREATEROLE PASSWORD %L', :'u', :'p') \gexec
SQL
