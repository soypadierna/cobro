#!/usr/bin/env bash
# Prueba automatizada de backup + restore (criterio de aceptación 9).
# Requiere el stack levantado (docker compose up -d) y infra/.env.
# Uso: infra/scripts/test-backup-restore.sh
set -euo pipefail
export MSYS_NO_PATHCONV=1  # Git Bash en Windows: no traducir rutas del contenedor
cd "$(dirname "$0")/.."

DB=cobro_t_bkptest
RUN=(docker compose --profile tools run --rm -T backup -c)

echo "== preparar datos de prueba"
"${RUN[@]}" '
  set -e
  export PGUSER=$POSTGRES_USER PGPASSWORD=$POSTGRES_PASSWORD
  dropdb --if-exists '"$DB"'
  createdb '"$DB"'
  psql -q -d '"$DB"' -c "CREATE TABLE marca(id int primary key, valor text); INSERT INTO marca VALUES (1, '"'"'antes-del-backup'"'"');"
  mkdir -p /data/tenants/bkptest/files
  echo "contenido-de-prueba" > /data/tenants/bkptest/files/marca.txt
  sha256sum /data/tenants/bkptest/files/marca.txt | cut -d" " -f1 > /data/tenants/bkptest/sha.txt
'

echo "== backup"
docker compose --profile tools run --rm -T backup /scripts/backup.sh

echo "== daño simulado (borrar base y archivo)"
"${RUN[@]}" '
  set -e
  export PGUSER=$POSTGRES_USER PGPASSWORD=$POSTGRES_PASSWORD
  dropdb '"$DB"'
  rm -f /data/tenants/bkptest/files/marca.txt
'

echo "== restore"
docker compose --profile tools run --rm -T backup /scripts/restore.sh

echo "== verificar"
"${RUN[@]}" '
  set -e
  export PGUSER=$POSTGRES_USER PGPASSWORD=$POSTGRES_PASSWORD
  valor=$(psql -At -d '"$DB"' -c "SELECT valor FROM marca WHERE id = 1")
  [ "$valor" = "antes-del-backup" ] || { echo "FALLA: fila no restaurada ($valor)"; exit 1; }
  esperado=$(cat /data/tenants/bkptest/sha.txt)
  actual=$(sha256sum /data/tenants/bkptest/files/marca.txt | cut -d" " -f1)
  [ "$esperado" = "$actual" ] || { echo "FALLA: archivo no restaurado"; exit 1; }
  # Limpieza
  dropdb '"$DB"'
  rm -rf /data/tenants/bkptest
  # Este contenedor corre como root: /data vuelve al usuario de la API (node, 1000).
  chown 1000:1000 /data/tenants
'
echo "OK: backup y restore verificados"
