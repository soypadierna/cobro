# Arquitectura de Cobro

Cobro es una plataforma modular y multi-cliente de gestión de créditos. Cada cliente (*tenant*) recibe un build propio, white-label, que solo incluye sus módulos aprobados. Hay un servidor por país y todos usan el mismo stack.

## 1. Stack

| Capa | Tecnología |
|---|---|
| App | Flutter estable 3.50 (Android, Windows; iOS preparado), Riverpod 3, go_router, Drift + SQLCipher (`sqlite3` 3.x con hooks), flutter_secure_storage, `material_ui` |
| Backend | Node 24 LTS, TypeScript 7 (`strict`), Fastify 5, zod 4, `pg`, jose (JWT), @node-rs/argon2 |
| Datos | PostgreSQL 16: una base de control + una base por cliente |
| Infra | docker-compose: `postgres`, `api`, `caddy` (HTTPS), `ocr` (placeholder) y `backup` (restic, perfil `tools`) |

## 2. Estructura del repo

```
app/                    Shell Flutter (router, login, inicio, pantalla de error de módulos)
  lib/modules.g.dart        GENERADO: módulos del build
  lib/build_config.g.dart   GENERADO: SERVER_URL, TENANT_SLUG, nombre, tema
packages/core/          cobro_core: auth, tenant (BuildConfig), permisos (Sesion), auditoría,
                        sync, storage cifrado, tema, textos, sistema de módulos, contratos,
                        baterías de contrato (testing.dart)
modules_mock/           clientes_mock (id clientes), revision_mock (id revision)
modules/                módulos reales (vacío en la Fase 0)
backend/core/           API: src/, migrations/{control,tenant}/, test/, modules.generated.ts
backend/modules/        módulos de backend (vacío en la Fase 0)
infra/                  docker-compose, Caddyfile, scripts (backup, restore, crear-cliente), .env.example
tools/build_client      build tool (script Dart); lógica en tools/src, pruebas en tools/test
clients/<slug>.yaml     configuración white-label y módulos de cada cliente
docs/                   este documento, CONTRACTS.md, DECISIONS.md, modules/_TEMPLATE.md
```

## 3. Reglas duras

1. **Un módulo nunca importa a otro módulo.** Solo importa `cobro_core` y se comunica por contratos (`docs/CONTRACTS.md`).
2. **Un módulo se puede borrar** (su carpeta y su línea en `clients/<slug>.yaml`). Tras regenerar, la app compila y corre. Si otro módulo dependía de él, el build tool falla con un mensaje claro. En runtime, `RegistroModulos` muestra una pantalla de error y nunca crashea.
3. **Cero secretos en el código.** Todo va en `infra/.env` (plantilla: `infra/.env.example`).
4. **Cero colores, tamaños o tipografías literales en los módulos.** Todo sale de `context.tokens` (`CobroTokens`: colores, espacios, radios, tipografía, medidas) y de los componentes compartidos del core (`CobroPantalla`, `CobroEncabezado`, `CobroGrupo`, `CobroFilaAccion`, `CobroTextoAyuda`, `CobroSegmentado`, `CobroZonaCarga`, `CobroCampo`, `CobroFilaNavegable`, `CobroFilaOpcion`, `CobroBotonPrincipal`, entre otros). El sistema visual (ADR-017, ADR-025) vive solo en `packages/core/lib/src/theme/`; la fuente Figtree va empaquetada en `packages/core/assets/fonts`. `tools/test/estilo_test.dart` falla si la app o un módulo usa un color o tamaño literal, o abre un modal sin `CobroModal` / `CobroHoja` (ADR-020).
5. **Textos de la UI en español y centralizados:** `TextosCore` y una clase `Textos<Modulo>` por módulo.
6. **Nada sensible en logs, URLs ni query strings:**
   - La API registra solo método, ruta sin query y status.
   - Caddy omite query y cabeceras.
   - Las credenciales y los refresh tokens van en el cuerpo.
7. **`flutter analyze` sin avisos y `tsc --strict` sin errores.**

### Sistema visual (ADR-025)

- **Modo claro y oscuro.** `construirTemaCobro(brillo:)` arma los dos temas con `coloresClaros` / `coloresOscuros` (`tokensBase` / `tokensOscuros`). La app usa `theme`, `darkTheme` y `ThemeMode.system`: un cambio de modo del sistema se aplica sin reiniciar. Los overrides de color del cliente se aplican a los dos.
- **Colores del diseño** (claro / oscuro): fondo `#F2F0F7` / `#010001`, contenedor `#FEFFFE` / `#1D1D1E`, texto `#111113` / `#FEFFFE`, textoSecundario `#8E8E93`, separador `#E5E5EA` / `#38383A`, chevron `#C4C4C8` / `#5A5A5E`, primario `#3B6BEB` / `#4C7BF5`, aviso `#C77700`, error `#D70015`, éxito `#1E7A46`. Los demás colores del modo oscuro son derivados y llevan `TODO(diseño)`.
- **Barra de estado.** `CobroBarraSistema` (en el `builder` de `MaterialApp`) pone barras transparentes con íconos de contraste según el brillo del tema; `activarBordeABorde()` en `main`. No aplica en Windows.
- **Medidas de pantalla.** Margen 16; grupos a 24 del borde (`espacios.grupo` 8); textos sueltos a 40 (`espacios.textoSuelto` 24), alineados con los íconos de las filas.
- **Componentes.**
  - `CobroPantalla`: botón atrás (`CobroBotonNav`, círculo 48 a 16 del borde y 6 bajo la barra), `CobroEncabezado` 34 más abajo y contenido 32 más abajo.
  - `CobroEncabezado`: título 28/700 y subtítulo 22 gris. El subtítulo mide como máximo el ancho del título +10 % (medido con `TextPainter`), en 2 líneas con elipsis.
  - `CobroGrupo`: contenedor de radio 26, sin borde ni sombra. Filas `CobroFilaAccion` de 58 de alto, con ícono 24 de trazo 1.7, texto 17, valor 15 gris y chevron 14. Separador de 1 px desde 56 hasta 16 antes del borde derecho.
  - `CobroTextoAyuda`: 13 gris, 16 bajo el grupo.
  - Estilo Contactos (ADR-026, `theme/contactos.dart`): `CobroBarraPersona` (atrás 48 + píldora con foto 40 y nombre 16/600), `CobroBotonPildora` (alto 34), `CobroFilaTelefono` y `CobroFilaAnadir` ("−" rojo / "+" verde de 22), `CobroGrupoNotas` (crece sin límite de alto), `CobroLetraSeccion` y `CobroIndiceAlfabetico` (A–Z con Ñ, 11/600), `CobroPieBoton` (botón a 40 de cada borde).
- **Botones.** Todos son píldoras. Principal `#0072CD` con texto `#61D8FE` en los dos modos; deshabilitado con fondo contenedor y texto chevron. Botones de barra y circulares de 48. Botones grandes y textos sueltos a 40 del borde.
- **Modales.** Título centrado 17/700; botones de 48, cerrar a la izquierda y acción a la derecha. Un campo obligatorio vacío muestra "Obligatorio" en color chevron (`placeholderObligatorio`).
- **Flujos y modales.** Los flujos principales son pantallas (rutas). Los modales (`CobroModal` / `CobroHoja`) quedan para selecciones puntuales y el escaneo: método, fecha, fiador, tipo y país del teléfono, escaneo del documento. Donde hay flecha atrás no hay "Cancelar".

## 4. Sistema de módulos

**App.** Cada módulo exporta una clase `AppModule`: `id`, `version`, `dependsOn`, `provides`, `requires`, `permissions`, `supportsOffline`, `routes()`, `menuEntries()` y `register(ctx)`. Su `module.yaml` declara lo mismo más `entry` (el nombre de la clase). Una prueba verifica que coinciden.

**Backend.** `backend/modules/<id>/index.ts` exporta `registerModule(app, ctx)` y trae `migrations/NNN_*.sql`. El `ModuleContext` ofrece:
- `requierePermiso(permiso | [permisos])`: exige sesión, el módulo habilitado para el cliente y el permiso (con lista, basta uno).
- `conTransaccion(req, fn)`: base del cliente, con el actor fijado para la auditoría.
- `auditarLectura`.
- `registrarManejadorSync` y `publicarCambio(db, cambio)` (cambio para `/sync/pull`, opcionalmente solo para un usuario).
- `proveer(nombre, impl)` / `contrato(nombre)`: contratos de backend (ADR-015).
- `configCliente(db)`: la `config` del módulo para ese cliente (`tenant_modules.config`).
- `campos(db)`: cifrado de campos sensibles e índice ciego (ADR-016).
- `archivos`: guardar y leer archivos del cliente (idempotente por id).

Los módulos que viven fuera de `backend/` importan solo `backend/core/src/sdk.ts`.

**module.yaml** (formato completo en `docs/modules/_TEMPLATE.md`):

```yaml
id: solicitud
version: 0.1.0
entry: SolicitudModule
depends: [clientes]
provides: { app: [], backend: [SolicitudesContract] }
requires: { app: [ClientesContract], backend: [ClientesBackendContract] }
permissions: [solicitud.crear, solicitud.ver_propias, solicitud.ver_todas, solicitud.corregir]
default_roles: { analista: [solicitud.crear], supervisor: [solicitud.ver_todas] }
offline: true
```

**Config del cliente** (`clients/<slug>.yaml`): además de la marca, `moneda: { codigo, decimales }` (montos enteros en la unidad mínima) y, por módulo, `modulos.<id>.config`. Esa config es la **semilla** (ADR-022):
- El módulo la declara con un esquema (`declararConfig` en el SDK, exportado como `config` en su `index.ts`): tipo zod, etiqueta, descripción, control (`lista` | `numero` | `moneda` | `seleccion` | `interruptor`), defecto y editor (`jefe` | `superadmin`). Con ese esquema se valida en `crear-cliente` / `actualizar-cliente` y en la API.
- `crear-cliente` la guarda en `tenant_modules.config` (control); `actualizar-cliente` la escribe solo para los módulos que se habilitan. Para reemplazar la de los que ya estaban: `actualizar-cliente <slug> --forzar-config` (borra también lo editado, queda auditado).
- Después la edita el cliente: `PUT /config/modulos/:id` (permiso `config.editar`, auditado, solo campos con editor `jefe`) la guarda en `config_modulos` de la base del cliente. La API nunca escribe la base de control (ADR-014).
- La config efectiva (la editada o la semilla, con sus defectos) llega a la app en `/me` y en `GET /config/modulos`. La app la lee al iniciar sesión y después de cada sync (`Sesion.configDe(id)`). Ningún valor configurable va fijo en la app.

Las rutas del módulo quedan bajo `/m/<id>/`.

**Permisos.** Se declaran en el módulo con el prefijo `<id>.`. `crear-cliente` y las migraciones los insertan en `permisos`, y el rol `jefe` los recibe todos. La API los verifica en cada endpoint; la UI solo oculta entradas del menú.

## 5. Flujo de build

```
clients/demo.yaml ──► dart run tools/build_client clients/demo.yaml
   1. Lee y valida el yaml (slug, package_id, server_url https, logo/icono PNG, theme_overrides).
   2. Localiza cada módulo en modules/ o modules_mock/ y lee su module.yaml.
   3. Valida: ids únicos, depends presentes, cada contrato requerido con un proveedor,
      un solo proveedor por contrato, permisos con prefijo y sin ciclos.
   4. Valida los demás clients/*.yaml con el mismo server_url (catálogo del backend).
   ── si algo falla: mensaje claro, código 1, NO escribe nada ──
   5. Genera:
      app/lib/modules.g.dart, app/lib/build_config.g.dart, bloque MODULOS de app/pubspec.yaml,
      app/assets/branding/logo.png, android/cobro_build.properties, windows/runner/cobro_build.h,
      windows/cobro_build.cmake, ios/Flutter/CobroBuild.xcconfig, cobro_icons.yaml,
      backend/core/modules.generated.ts (unión por servidor + modulosPorTenant).
   6. flutter pub get + flutter_launcher_icons.
```

Luego: `cd app && flutter build apk` / `flutter build windows`. La imagen de la API se reconstruye con el nuevo `modules.generated.ts`.

## 6. Multi-cliente

- **Control** (`cobro_control`): `tenants`, `tenant_modules` (versión, offline, habilitado), `superadmins` y `builds`.
- **Cliente** (`cobro_t_<slug>`): `usuarios`, `roles`, `permisos`, `roles_permisos`, `dispositivos`, `refresh_tokens`, `auditoria`, `archivos`, `sync_registros`, `sync_cambios`, `sync_ops`, `config_modulos` (config editada por el cliente, ADR-022), más las tablas de sus módulos.
- **Rol PostgreSQL por cliente**, con `CONNECT` solo sobre su base y la contraseña derivada con HMAC (ADR-004).
- **Resolución:** JWT (`tid`) → pool del cliente → verificación de usuario y dispositivo en esa base. La prueba `backend/core/test/aislamiento.test.ts` demuestra que un token de A no lee ni escribe en B.
- **`crear-cliente <slug>`** crea la base y el rol, registra el cliente y sus módulos, migra el core y los módulos y crea el primer `jefe`.
- **Retención:** toda tabla de negocio tiene `ultima_interaccion`, que un trigger actualiza. Una tarea diaria en la API (y `npm run retencion`) **lista** los conteos de registros con más de `RETENCION_ANIOS` (5) años sin interacción. No borra nada.

## 7. Seguridad

| Tema | Medida |
|---|---|
| Contraseñas | argon2id (m=19 MiB, t=2, p=1), mínimo 12 caracteres, tiempo constante para usuarios inexistentes |
| Tokens | Access JWT HS256 de 15 min, solo en memoria en la app. Refresh rotativo de 256 bits, guardado como SHA-256 y ligado al dispositivo; reutilizarlo revoca la familia |
| Dispositivos | La revocación aplica de inmediato: cada petición verifica el dispositivo. La app borra la clave de la base local y el archivo |
| Login | Rate limit por IP + cliente; errores genéricos (`credenciales_invalidas`); intentos auditados |
| Permisos | Verificados en la API en cada endpoint y leídos de la base en cada petición |
| Auditoría | Append-only (triggers que bloquean UPDATE/DELETE/TRUNCATE y sin privilegios para el rol). El diff solo guarda nombres de campos. Se auditan lecturas sensibles y eventos de auth |
| Datos locales | SQLCipher (AES-256), clave cruda de 256 bits en Keystore/Keychain/DPAPI; nunca se abre sin cifrado |
| Transporte | HTTPS con Caddy (HSTS, nosniff, `X-Frame-Options: DENY`, no-referrer); `Cache-Control: no-store` en la API |
| Archivos | Solo por la API, con sesión y permiso. SHA-256 guardado, permisos 0600/0700, tipos permitidos (jpeg, png, webp, pdf), sin URLs públicas, descarga auditada |
| Campos sensibles | Cédula, fecha de nacimiento y GPS cifrados por campo con AES-256-GCM, clave por cliente derivada de `CAMPOS_SECRET`; duplicados por índice ciego HMAC (ADR-016) |
| Secretos | Solo en `infra/.env`. Los backups no incluyen las contraseñas de los roles |

### Storage de archivos y cifrado en reposo

Los archivos viven en `/data/tenants/{slug}/files/AAAA/MM/<uuid>`, dentro del contenedor `api`. En el host, `COBRO_DATA_HOST` (por defecto `infra/data`) **debe estar en un volumen cifrado con LUKS**, igual que el volumen de PostgreSQL y el repositorio local de restic:

```bash
cryptsetup luksFormat /dev/sdX            # una vez
cryptsetup open /dev/sdX cobro_datos
mkfs.ext4 /dev/mapper/cobro_datos         # una vez
mount /dev/mapper/cobro_datos /srv/cobro  # COBRO_DATA_HOST=/srv/cobro/data
```

Docker y la base de datos solo arrancan después de abrir el volumen (clave fuera del servidor o TPM + PIN). Los backups de restic van cifrados de extremo a extremo con `RESTIC_PASSWORD`.

## 8. Offline y sync

- **App:** la base cifrada tiene las tablas `outbox`, `entidades_sync` y `ajustes`. `MotorSync.encolar()` solo acepta módulos con `supportsOffline`; `sincronizar()` hace push y luego pull.
- **Participantes:** un módulo con tablas propias registra un `ParticipanteSync` (`ctx.registrarParticipanteSync`): prepara el envío de cada operación (p. ej. subir documentos antes), adopta la respuesta y recibe sus cambios del pull. Sus datos no pasan por `entidades_sync`.
- **API:** `/sync/push` es idempotente por UUIDv7. El servidor gana: un conflicto devuelve la versión del servidor y la app la adopta. `/sync/pull?cursor=` es paginado. Solo participan los módulos con `tenant_modules.offline = true`. Ver ADR-011.

## 9. Despliegue por país

Cada país tiene su servidor con el mismo `docker-compose.yml` y su propio `infra/.env`: `COBRO_PAIS`, `API_DOMAIN` y secretos generados con `openssl rand -base64 48`.

1. Abre el volumen LUKS y define `COBRO_DATA_HOST` y `COBRO_BACKUP_HOST` dentro de él.
2. Arranca el stack: `docker compose up -d --build`. Caddy obtiene el certificado para `API_DOMAIN`.
3. Por cada cliente:
   1. `dart run tools/build_client clients/<slug>.yaml`, con `server_url` igual al dominio del país.
   2. Reconstruye la API: `docker compose up -d --build api`.
   3. `infra/scripts/crear-cliente.sh <slug>`.
4. Programa los backups (cron del host): `docker compose --profile tools run --rm backup /scripts/backup.sh --prune`.
5. Verifica el restore periódicamente con `infra/scripts/test-backup-restore.sh` (en un servidor de staging).

Los builds de la app se distribuyen por cliente (APK o MSIX/ZIP para Windows), cada uno con su `SERVER_URL` y su `TENANT_SLUG` embebidos.
