#!/usr/bin/env bash
# Backup cifrado (restic) de: roles globales, base de control, bases de clientes y /data.
# Se ejecuta dentro del contenedor "backup":
#   docker compose --profile tools run --rm backup /scripts/backup.sh [--prune]
# Las contraseñas de los roles NO se respaldan: el migrador las re-deriva (infra/scripts/migrar.sh).
set -euo pipefail

: "${RESTIC_REPOSITORY:?falta RESTIC_REPOSITORY}"
: "${RESTIC_PASSWORD:?falta RESTIC_PASSWORD}"
export PGUSER="${POSTGRES_USER:?falta POSTGRES_USER}"
export PGPASSWORD="${POSTGRES_PASSWORD:?falta POSTGRES_PASSWORD}"

DUMP_DIR=/tmp/cobro-dump
rm -rf "$DUMP_DIR"
mkdir -p "$DUMP_DIR"
chmod 700 "$DUMP_DIR"
trap 'rm -rf "$DUMP_DIR"' EXIT

if ! restic cat config >/dev/null 2>&1; then
  echo "[backup] inicializando repositorio restic"
  restic init >/dev/null
fi

echo "[backup] roles globales"
pg_dumpall --globals-only --no-role-passwords -f "$DUMP_DIR/globals.sql"

mapfile -t DBS < <(psql -d postgres -At -c "SELECT datname FROM pg_database WHERE datname LIKE 'cobro\_%' ORDER BY 1")
for db in "${DBS[@]}"; do
  echo "[backup] base $db"
  pg_dump -d "$db" -Fc -f "$DUMP_DIR/$db.dump"
done

mkdir -p /data
echo "[backup] subiendo a restic"
restic backup --tag cobro --host cobro-server "$DUMP_DIR" /data --quiet

if [[ "${1:-}" == "--prune" ]]; then
  restic forget --tag cobro --keep-daily 7 --keep-weekly 4 --keep-monthly 12 --prune --quiet
fi

restic snapshots --tag cobro --latest 1 --compact
echo "[backup] ok"
