#!/usr/bin/env bash
# Restaura un snapshot de restic (por defecto el último).
#   docker compose --profile tools run --rm backup /scripts/restore.sh [snapshot] [--solo-db <base>]
# Reemplaza las bases restauradas (DROP + CREATE) y los archivos de /data.
# Después del restore, corre el migrador para re-derivar las contraseñas de los roles:
#   infra/scripts/migrar.sh
set -euo pipefail

: "${RESTIC_REPOSITORY:?falta RESTIC_REPOSITORY}"
: "${RESTIC_PASSWORD:?falta RESTIC_PASSWORD}"
export PGUSER="${POSTGRES_USER:?falta POSTGRES_USER}"
export PGPASSWORD="${POSTGRES_PASSWORD:?falta POSTGRES_PASSWORD}"
MIGRADOR="${MIGRADOR_USER:?falta MIGRADOR_USER}"
: "${MIGRADOR_PASSWORD:?falta MIGRADOR_PASSWORD}"

SNAPSHOT="latest"
SOLO_DB=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --solo-db) SOLO_DB="$2"; shift 2 ;;
    *) SNAPSHOT="$1"; shift ;;
  esac
done

RESTORE_DIR="$(mktemp -d /tmp/cobro-restore.XXXXXX)"
trap 'rm -rf "$RESTORE_DIR"' EXIT

echo "[restore] extrayendo snapshot $SNAPSHOT"
restic restore "$SNAPSHOT" --tag cobro --target "$RESTORE_DIR" --quiet
DUMP_DIR="$RESTORE_DIR/tmp/cobro-dump"
[[ -d "$DUMP_DIR" ]] || { echo "[restore] el snapshot no contiene dumps" >&2; exit 1; }

echo "[restore] roles globales (los existentes se conservan)"
psql -d postgres -q -v ON_ERROR_STOP=0 -f "$DUMP_DIR/globals.sql" >/dev/null 2>&1 || true
# El dump de roles no trae contraseñas: se re-aplica la del migrador (ADR-014).
psql -d postgres -q -v ON_ERROR_STOP=1 -v u="$MIGRADOR" -v p="$MIGRADOR_PASSWORD" <<'SQL'
SELECT format('CREATE ROLE %I LOGIN NOSUPERUSER CREATEDB CREATEROLE', :'u')
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'u') \gexec
SELECT format('ALTER ROLE %I LOGIN NOSUPERUSER CREATEDB CREATEROLE PASSWORD %L', :'u', :'p') \gexec
-- El migrador administra los roles de la plataforma (para re-derivar sus contraseñas).
SELECT format('GRANT %I TO %I WITH ADMIN OPTION', rolname, :'u') FROM pg_roles
 WHERE rolname LIKE 'cobro\_t\_%' OR rolname = 'cobro_api_control' \gexec
SQL

for dump in "$DUMP_DIR"/*.dump; do
  db="$(basename "$dump" .dump)"
  if [[ -n "$SOLO_DB" && "$db" != "$SOLO_DB" ]]; then continue; fi
  echo "[restore] base $db"
  psql -d postgres -q -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '$db' AND pid <> pg_backend_pid()" >/dev/null
  dropdb --if-exists "$db"
  # Las bases y sus objetos quedan a nombre del migrador, que es quien las migra después.
  createdb -O "$MIGRADOR" "$db"
  pg_restore -d "$db" --no-owner --role="$MIGRADOR" --exit-on-error "$dump"
  # Restaurar CONNECT: solo el rol del cliente (mismo nombre que su base) puede conectarse.
  if psql -d postgres -At -c "SELECT 1 FROM pg_roles WHERE rolname = '$db'" | grep -q 1; then
    psql -d postgres -q -c "REVOKE ALL ON DATABASE \"$db\" FROM PUBLIC; GRANT CONNECT, TEMPORARY ON DATABASE \"$db\" TO \"$db\";"
  else
    psql -d postgres -q -c "REVOKE ALL ON DATABASE \"$db\" FROM PUBLIC;"
  fi
done

if [[ -z "$SOLO_DB" && -d "$RESTORE_DIR/data" ]]; then
  echo "[restore] archivos /data"
  mkdir -p /data
  cp -a "$RESTORE_DIR/data/." /data/
  # La API corre como node (1000): los archivos restaurados deben ser suyos.
  chown -R 1000:1000 /data/tenants 2>/dev/null || true
fi

echo "[restore] ok. Re-deriva los roles y la API: infra/scripts/migrar.sh && docker compose restart api"
