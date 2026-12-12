#!/usr/bin/env bash
# Restaura un snapshot de restic (por defecto el último).
#   docker compose --profile tools run --rm backup /scripts/restore.sh [snapshot] [--solo-db <base>]
# Reemplaza las bases restauradas (DROP + CREATE) y los archivos de /data.
# Después del restore, reinicia la API para que re-derive las contraseñas de los roles:
#   docker compose restart api
set -euo pipefail

: "${RESTIC_REPOSITORY:?falta RESTIC_REPOSITORY}"
: "${RESTIC_PASSWORD:?falta RESTIC_PASSWORD}"
export PGUSER="${POSTGRES_USER:?falta POSTGRES_USER}"
export PGPASSWORD="${POSTGRES_PASSWORD:?falta POSTGRES_PASSWORD}"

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

for dump in "$DUMP_DIR"/*.dump; do
  db="$(basename "$dump" .dump)"
  if [[ -n "$SOLO_DB" && "$db" != "$SOLO_DB" ]]; then continue; fi
  echo "[restore] base $db"
  psql -d postgres -q -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '$db' AND pid <> pg_backend_pid()" >/dev/null
  dropdb --if-exists "$db"
  createdb "$db"
  pg_restore -d "$db" --no-owner --role="$PGUSER" --exit-on-error "$dump"
  # Restaurar CONNECT: solo el rol del cliente (mismo nombre que su base) puede conectarse.
  if psql -d postgres -At -c "SELECT 1 FROM pg_roles WHERE rolname = '$db'" | grep -q 1; then
    psql -d postgres -q -c "REVOKE ALL ON DATABASE \"$db\" FROM PUBLIC; GRANT CONNECT ON DATABASE \"$db\" TO \"$db\";"
  fi
done

if [[ -z "$SOLO_DB" && -d "$RESTORE_DIR/data" ]]; then
  echo "[restore] archivos /data"
  mkdir -p /data
  cp -a "$RESTORE_DIR/data/." /data/
fi

echo "[restore] ok. Reinicia la API: docker compose restart api"
