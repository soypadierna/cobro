# Cobro

Plataforma modular y multi-cliente de gestión de créditos: una app Flutter (Android, Windows; iOS preparado) y una API Node + PostgreSQL, con un servidor por país.

- Arquitectura: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- Contratos entre módulos: [docs/CONTRACTS.md](docs/CONTRACTS.md)
- Decisiones (ADR): [docs/DECISIONS.md](docs/DECISIONS.md)
- Plantilla de módulo: [docs/modules/_TEMPLATE.md](docs/modules/_TEMPLATE.md)

## Requisitos

- Flutter estable ≥ 3.50 (Dart ≥ 3.12).
- Windows: Visual Studio con el workload *Desktop development with C++* y el **Modo de desarrollador** de Windows activo (symlinks de plugins).
- Node 24 LTS.
- Docker con Compose v2.

## Comandos

### Levantar la infraestructura

```bash
cp infra/.env.example infra/.env      # y reemplaza todos los "cambiar-..."
cd infra
docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d --build   # dev: Postgres en 127.0.0.1
docker compose ps                                                             # todos healthy
```

### Generar el build de un cliente

```bash
dart pub get                                   # una vez, en la raíz (paquete del build tool)
dart run tools/build_client clients/demo.yaml
cd app && flutter run -d windows               # o: flutter build apk
```

Después de generar, reconstruye la API para que tome el nuevo catálogo: `docker compose up -d --build api`.

### Crear un cliente en el servidor

```bash
COBRO_JEFE_PASSWORD='...' infra/scripts/crear-cliente.sh demo --nombre "Cliente Demo"
infra/scripts/crear-cliente.sh demo2 --modulos clientes   # sin COBRO_JEFE_PASSWORD se genera una y se muestra una vez
```

### Pruebas

```bash
cd backend && npm ci && npm run typecheck && npm test          # requiere el stack con docker-compose.dev.yml
cd packages/core && flutter analyze && flutter test
cd modules_mock/clientes_mock && flutter analyze && flutter test
cd modules_mock/revision_mock && flutter analyze && flutter test
cd app && flutter analyze && flutter test
dart analyze tools && dart test tools/test                      # desde la raíz
infra/scripts/test-backup-restore.sh                            # backup + restore
```

### Backups

```bash
cd infra
docker compose --profile tools run --rm backup /scripts/backup.sh --prune
docker compose --profile tools run --rm backup /scripts/restore.sh [snapshot]
docker compose restart api
```
