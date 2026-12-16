# Decisiones de arquitectura (ADR)

Formato: contexto, decisión y consecuencias. Una ADR aceptada no se edita: se reemplaza con otra nueva.

---

## ADR-001 — Monorepo modular; los módulos solo hablan por contratos

**Contexto.** La plataforma tiene varios clientes, y cada uno recibe un build con sus módulos aprobados. Un módulo debe poder borrarse sin romper a los demás.

**Decisión.**
- Un solo repo: `app/` (shell), `packages/core` (`cobro_core`), `modules/` y `modules_mock/`, `backend/`, `infra/`, `tools/`, `clients/` y `docs/`.
- Un módulo solo importa `cobro_core`. Los contratos (`ClientesContract`, `RevisionContract`…) viven en `packages/core/lib/src/contracts`.
- Cada módulo declara `id`, `version`, `dependsOn`, `provides`, `requires`, `permissions` y `supportsOffline`, tanto en `module.yaml` como en su clase `AppModule`. Una prueba de cada módulo verifica que los dos coinciden (`ManifiestoModulo.diferenciasCon`).
- El id del módulo es independiente del nombre de su paquete: `clientes_mock` tiene id `clientes`. El módulo real usará el mismo id y quien depende de `clientes` no cambia.

**Consecuencias.** El build tool valida el grafo antes de compilar. En runtime, `RegistroModulos` valida otra vez: si algo no cuadra muestra una pantalla de error y nunca crashea. Sin pub workspaces, porque cada paquete se resuelve por `path`: así borrar una carpeta de módulo solo exige regenerar.

---

## ADR-002 — SQLCipher con los build hooks de `sqlite3` 3.x (y Flutter 3.50)

**Contexto.** El prompt exige Drift + SQLCipher y verificar que funcione en Windows. `sqlcipher_flutter_libs` quedó en EOL (0.7.0+eol): `sqlite3` 3.x trae binarios precompilados de SQLite, SQLite3MultipleCiphers y SQLCipher para todas las plataformas nativas, vía *build hooks*. Eso requiere Dart ≥ 3.10, y la máquina tenía Flutter 3.35 (Dart 3.9).

**Decisión.**
- Flutter estable 3.50.3 (Dart 3.14). El SDK global se actualizó con autorización del usuario.
- `hooks.user_defines.sqlite3.source: sqlcipher` en el `pubspec.yaml` de la app, del core y de los módulos (cada paquete con pruebas lo necesita).
- La base local se abre con una clave cruda de 256 bits (`PRAGMA key = "x'…'"`). La clave vive solo en `flutter_secure_storage`.
- `configurarCifrado` verifica `PRAGMA cipher_version`: si se cargó SQLite sin cifrado, la base **no se abre** (`SqlCipherNoDisponible`).

**Verificación.** En Windows x64, el binario es `cipher_version = 4.21.0 community`. El archivo no tiene cabecera SQLite en claro, sin clave no se lee y con clave sí. Lo cubre `packages/core/test/boveda_test.dart`, que corre en la VM del host (Windows).

**Consecuencias.** No hace falta una alternativa a SQLCipher. Queda pendiente verificar en un dispositivo Android real y en un build Windows de la app (ver deuda técnica).

---

## ADR-003 — Una base PostgreSQL por cliente, con un rol propio

**Contexto.** Los datos son muy sensibles. Un token del cliente A nunca debe tocar datos de B.

**Decisión.**
- La base de control `cobro_control` tiene `tenants`, `tenant_modules`, `superadmins` y `builds`.
- Cada cliente tiene la base `cobro_t_<slug>` y un rol del mismo nombre, con `CONNECT` **solo** sobre su base (`REVOKE ALL … FROM PUBLIC`).
- La API resuelve el cliente desde el claim `tid` del JWT firmado y usa un pool por cliente, autenticado con el rol de ese cliente.
- En cada petición se verifica, en la base del cliente, que el usuario y el dispositivo del token existan, estén activos y no estén revocados.
- La API lee la base de control con el rol `cobro_api_control`, que solo tiene `SELECT` sobre `tenants` y `tenant_modules`.

**Consecuencias.** El aislamiento no depende solo del código: aun con un bug, el rol de A no puede conectarse a la base de B. La prueba `aislamiento.test.ts` lo demuestra. Las migraciones corren como superusuario al arrancar la API y en `crear-cliente` (ver deuda: separar el migrador).

---

## ADR-004 — Contraseñas de los roles de cliente derivadas con HMAC

**Contexto.** Cada pool por cliente necesita una contraseña. Guardarla en la base de control la expondría en backups y lecturas.

**Decisión.** `password(rol) = base64url(HMAC-SHA256(TENANT_DB_PASSWORD_SECRET, rol))`. No se guarda en ningún lado. Los backups se hacen con `pg_dumpall --globals-only --no-role-passwords`. Al arrancar, la API re-aplica `ALTER ROLE … PASSWORD` para cada cliente; eso también repara los roles después de un restore.

**Consecuencias.** Rotar `TENANT_DB_PASSWORD_SECRET` exige reiniciar la API (re-deriva todo). Si el secreto se filtra, se filtran todos los roles del servidor de ese país: se trata igual que `POSTGRES_PASSWORD`.

---

## ADR-005 — Autenticación detrás de `AuthProvider`; tokens independientes del método

**Contexto.** El login definitivo se decidirá después y no debe tocar los módulos.

**Decisión.**
- **API:** la interfaz `AuthProvider` (`metodo`, `credenciales` como esquema zod, `autenticar(db, cred)`) tiene una implementación provisional, `PasswordAuthProvider`, con argon2id (m=19 MiB, t=2, p=1) y tiempo constante para usuarios inexistentes. `/auth/login` recibe `{tenant, metodo, credenciales, dispositivo}`.
- **App:** la interfaz `AuthProvider` (`metodo`, `construirFormulario`) tiene la implementación `PasswordAuthProvider`. Cambiar de método es cambiar una línea en `app/lib/main.dart`.
- **Tokens:**
  - El access token es un JWT HS256 de 15 min con `sub`, `tid` y `did`, y vive solo en memoria en la app.
  - El refresh token es aleatorio de 256 bits, rotativo, ligado al dispositivo y guardado como SHA-256.
  - Reutilizar un refresh token ya usado revoca toda su familia.
- **Dispositivos:** revocar uno invalida sus refresh tokens y, como cada petición verifica el dispositivo, también sus access tokens desde ese momento. La app recibe `dispositivo_revocado`, borra la clave de la base local (el archivo queda ilegible y se elimina) y descarta su id de dispositivo.
- **Rate limit:** el login se limita por IP + cliente (`LOGIN_RATE_MAX` por `LOGIN_RATE_WINDOW`).

**Consecuencias.** Los permisos se leen de la base en cada petición, no del token: un cambio de rol aplica de inmediato. Un nuevo método (OTP, OIDC…) es otra implementación en la API y otra en la app.

---

## ADR-006 — Auditoría append-only con triggers genéricos

**Decisión.**
- La tabla `auditoria` tiene triggers que bloquean `UPDATE`, `DELETE` y `TRUNCATE`, incluso para el superusuario. El rol del cliente no tiene esos privilegios.
- `cobro_registrar_tabla(tabla, ignorar[])` agrega el trigger `cobro_auditar` y el de `ultima_interaccion` a cualquier tabla de negocio. Los módulos lo llaman en sus migraciones.
- El diff guarda **solo los nombres de los campos** que cambiaron, nunca valores.
- El actor (usuario y dispositivo) llega a los triggers con `set_config('cobro.usuario_id', …, true)` dentro de la transacción de cada petición (`conTransaccion`).
- Las lecturas sensibles usan `auditarLectura()`, por ejemplo al descargar un archivo. Los eventos de auth también se registran.

**Consecuencias.** No hay datos sensibles en la auditoría. Para saber *qué valor* cambió hará falta otra solución (por ejemplo, historial cifrado por tabla) si se pide.

---

## ADR-007 — Catálogo de módulos del backend = unión de los clientes del mismo servidor

**Contexto.** El prompt pide que el build tool genere `backend/core/modules.generated.ts` a partir del yaml del cliente. Pero un servidor por país atiende a **varios** clientes, cada uno con sus módulos.

**Decisión.** Al construir `clients/X.yaml`, el build tool genera el catálogo con la **unión** de los módulos de todos los `clients/*.yaml` que tienen el mismo `server_url`. También genera `modulosPorTenant`, que `crear-cliente` usa para llenar `tenant_modules`. Cada cliente solo ve sus módulos: la API exige el módulo en `tenant_modules` y además el permiso.

**Consecuencias.** Si dos clientes del mismo servidor piden versiones distintas de un módulo, el build falla con un mensaje claro: un servidor sirve una sola versión de cada módulo.

---

## ADR-008 — Build tool: script Dart sin extensión y `pubspec.yaml` en la raíz

**Contexto.** El comando pedido es `dart run tools/build_client clients/demo.yaml`. `dart run` acepta un archivo (aunque no tenga extensión), pero no un directorio.

**Decisión.**
- `tools/build_client` es un script Dart sin extensión. La lógica vive en `tools/src/build_client/` y las pruebas en `tools/test/`.
- La raíz del repo es el paquete `cobro_tools` (dependencias `yaml` y `path`).
- `module.yaml` agrega el campo `entry`: la clase `AppModule` que exporta `package:<paquete>/<paquete>.dart`.
- La app se marca por plataforma con archivos generados que los nativos ya incluyen:
  - Android: `android/cobro_build.properties`.
  - Windows: `windows/runner/cobro_build.h` y `windows/cobro_build.cmake`.
  - iOS: `ios/Flutter/CobroBuild.xcconfig`.
  - Los íconos se generan con `flutter_launcher_icons`.

**Consecuencias.** Todo se valida antes de escribir el primer archivo. Si algo falla, no se escribe nada.

---

## ADR-009 — `material_ui` en lugar de `package:flutter/material.dart`

**Contexto.** Flutter 3.47+ marca `package:flutter/material.dart` como deprecado y apunta al paquete `material_ui`. La regla 7 exige un `flutter analyze` sin avisos.

**Decisión.** Core, app y módulos importan `package:material_ui/material_ui.dart`.

**Consecuencias.** Un módulo nuevo debe declarar la dependencia `material_ui` (está en la plantilla).

---

## ADR-010 — Textos de la UI en clases Dart constantes por paquete

**Decisión.** `TextosCore` (core y shell) y una clase `Textos<Modulo>` por módulo. Ningún widget lleva strings sueltos. No se usa ARB/intl porque por ahora hay un solo idioma (español).

**Consecuencias.** Migrar a `intl`/ARB más adelante es mecánico: las claves ya están centralizadas.

---

## ADR-011 — Sync base: almacén versionado genérico, el servidor gana

**Decisión.**
- **App:** tabla `outbox` en la base cifrada, con ids UUIDv7 generados en el cliente. `MotorSync` envía solo las operaciones de módulos con `supportsOffline = true` y guarda el cursor de pull en `ajustes`.
- **API:** `/sync/push` es idempotente por id de operación (tabla `sync_ops`). Cada entidad tiene una `version`: si `version_base` no coincide, responde `conflicto` con la versión del servidor y la app la adopta. `/sync/pull?cursor=` lee el diario `sync_cambios`. Solo participan los módulos con `tenant_modules.offline = true`.
- Un módulo puede registrar su propio `ManejadorSync`. Si no, se usa el almacén genérico `sync_registros`.

**Consecuencias.** El almacén genérico guarda `datos` como `jsonb`. Los módulos reales con datos sensibles deberían registrar un manejador propio con sus tablas tipadas.

---

## ADR-012 — Backups: `pg_dump` por base + restic

**Decisión.** El contenedor `backup` (perfil `tools`, imagen postgres:16 + restic) toma `globals.sql` sin contraseñas, un `pg_dump -Fc` de cada base `cobro_*` y `/data`, y lo sube a un repositorio restic cifrado (`RESTIC_PASSWORD`). Retención: 7 diarios, 4 semanales y 12 mensuales (`--prune`). El restore reemplaza las bases y copia los archivos.

**Consecuencias.** La prueba automática es `infra/scripts/test-backup-restore.sh`. Después de un restore hay que reiniciar la API (re-deriva los roles). El restore de archivos no borra los creados después del snapshot.

---

## ADR-013 — Pruebas del backend contra el PostgreSQL de docker-compose

**Decisión.** `docker-compose.dev.yml` expone PostgreSQL **solo** en `127.0.0.1:${PG_DEV_PORT}`. Vitest lee `infra/.env` y cada prueba crea clientes temporales (`p<hex>`) que luego borra. En desarrollo, `COMPOSE_FILE` en `.env` incluye el override.

**Consecuencias.** Para correr las pruebas, el stack debe estar arriba. En producción no se usa el override y PostgreSQL no tiene puerto publicado.

---

## ADR-014 — Rol migrador separado; la API en runtime sin privilegios de superusuario

**Contexto.** En la Fase 0 la API corría las migraciones al arrancar con el superusuario de PostgreSQL (`POSTGRES_USER`), y `crear-cliente` corría dentro del contenedor `api`. Un fallo en la API exponía credenciales capaces de leer o borrar todas las bases del servidor (reemplaza la nota de ADR-003 sobre el migrador).

**Decisión.**
- **Rol `cobro_migrador`** (`MIGRADOR_USER`/`MIGRADOR_PASSWORD`): `LOGIN CREATEDB CREATEROLE`, **sin** superusuario. Lo crea `infra/postgres/initdb/01-migrador.sh` en un volumen nuevo, o `infra/scripts/bootstrap-migrador.sh` en uno existente. Es dueño de la base de control (que crea él mismo) y de las bases de los clientes. En PostgreSQL 16 recibe `ADMIN` sobre los roles que crea, así que puede re-derivar sus contraseñas.
- **El superusuario** solo existe dentro del contenedor `postgres` y en el contenedor `backup`. La base que crea la imagen es `postgres`.
- **Comando aparte:** el servicio `migrador` (perfil `tools`, misma imagen que la API) corre:
  - `migrar`: migra control y clientes, y re-deriva las contraseñas de los roles.
  - `crear-cliente <slug>` y `actualizar-cliente <slug>`: leen `clients/<slug>.yaml`, montado en solo lectura.
  - `cambiar-password <slug> <usuario>`: toma la contraseña nueva de `COBRO_PASSWORD`.
  - Scripts: `infra/scripts/{migrar,crear-cliente,actualizar-cliente,cambiar-password}.sh`.
- **La API** recibe en compose una lista explícita de variables (sin `env_file`): ni `POSTGRES_*` ni `MIGRADOR_*`. Su esquema de configuración (`cargarConfig`) no las define. En runtime solo usa `cobro_api_control` (SELECT en `tenants` y `tenant_modules`) y el rol de cada cliente. La retención también usa el rol de cada cliente.
- **Restore:** recrea las bases a nombre del migrador (`createdb -O`, `pg_restore --role`), re-aplica su contraseña y le da `ADMIN` sobre los roles de la plataforma. Después se corre `migrar`.
- **Config por cliente** (actualizado por ADR-022: el yaml es la semilla y lo editado vive en la base del cliente): el yaml del cliente declara `moneda: {codigo, decimales}` y `modulos.<id>.config`. `crear-cliente`/`actualizar-cliente` guardan la moneda en `tenants.moneda_codigo/moneda_decimales` y la config en `tenant_modules.config` (jsonb, validada por `validarConfig` del backend del módulo). La API la entrega en `/me` (`config_modulos`, `moneda`). La moneda también va embebida en `BuildConfig`.
- **Permisos por defecto:** `module.yaml` puede declarar `default_roles: {rol: [permisos]}`. Un permiso nuevo se asigna a `jefe` y a esos roles. Si después se le quita a un rol, no vuelve a asignarse.

**Consecuencias.**
- La API arranca aunque haya migraciones pendientes. Se despliega en este orden: `migrar` y luego `docker compose up -d api`.
- Los volúmenes de la Fase 0 tienen objetos a nombre del superusuario y no se migran solos. En desarrollo se usa un volumen nuevo (`cobro_pgdata_dev`); en producción todavía no había datos.
- La prueba `backend/core/test/migrador.test.ts` verifica que ningún rol de la API ni el migrador sea superusuario, que la config de la API no cargue esas credenciales y que el rol de control no pueda escribir.

---

## ADR-015 — Contratos de backend; el estado de la solicitud vive en `solicitud`

**Contexto.** En la Fase 0 los contratos solo existían en la app. El módulo `solicitud` necesita evaluar fiadores en el servidor, y `revision` necesita decidir solicitudes. Si `solicitud` consumiera `RevisionContract`, dependería de `revision`, y un cliente sin revisión no podría tener solicitudes.

**Decisión.**
- **Dos grupos de contratos por módulo:** `app` (Dart, `packages/core`) y `backend` (TypeScript, `backend/core/src/contracts`). Valen las mismas reglas: un módulo nunca importa a otro, los proveedores se registran en el `ModuleContext` y el build tool valida que cada contrato requerido tenga proveedor.
- **`module.yaml`:** `provides: {app: [...], backend: [...]}` y `requires: {app: [...], backend: [...]}`. Si declara contratos de backend, el módulo debe traer backend.
- **Registro:** `ctx.proveer(nombre, impl)` y `ctx.contrato(nombre)`, tipados por `ContratosBackend`. La API valida al arrancar que cada contrato requerido tenga proveedor y que cada proveedor declarado lo haya registrado. En runtime, un módulo no puede proveer ni pedir un contrato que no declaró. `crear-cliente`/`actualizar-cliente` también rechazan un yaml sin proveedor.
- **Transacción explícita:** todos los métodos reciben el `tx` del que llama.
- **Dueño de los datos:** el estado de la solicitud vive en `solicitud`. `revision` decide a través de `SolicitudesContract`. La decisión le llega al creador por `/sync/pull`.
- **`RevisionContract` (app)** queda sin consumidores. No se borra; se re-evalúa en la fase de Revisión.
- **Baterías reutilizables** en vitest (`contracts/testing`), como en la app.
- **Backends fuera de `backend/`** (mocks): viven en `<módulo>/backend/index.ts` e importan solo `backend/core/src/sdk.ts` (los paquetes de npm no se resuelven desde `modules_mock/`). Un `package.json` mínimo (`"type": "module"`) los marca como ESM.

**Consecuencias.**
- Mientras no exista `solicitud` (Etapa 3), `revision_mock` no puede habilitarse: su `SolicitudesContract` no tiene proveedor. `clients/demo.yaml` lo saca temporalmente y lo vuelve a traer en la Etapa 3.
- Quitar `clientes_mock` de un yaml falla con un mensaje claro (`depende de "clientes"`, `requiere ClientesContract`). Quitar `revision_mock` compila y corre.

---

## ADR-016 — Cifrado de campos sensibles en la base (AES-256-GCM + índice ciego HMAC)

**Contexto.** La solicitud guarda cédula, fecha de nacimiento y la ubicación de cada captura. El cifrado del disco (LUKS, ADR-005) no protege contra un dump de la base, un backup filtrado o una consulta con un rol con más permisos de los debidos. Además hay que detectar cédulas duplicadas sin guardarlas en claro.

**Decisión.**
- **Secreto raíz:** `CAMPOS_SECRET` (≥ 32 bytes aleatorios) en `infra/.env`. Nunca en el código, en la base ni en los backups de la base.
- **Claves por cliente con HKDF-SHA256** (sal `cobro-campos-v1`):
  - `info = aes:<slug>` → clave AES-256 para cifrar;
  - `info = hmac:<slug>` → clave HMAC-SHA256 para el índice ciego.
  - Un dump de la base de un cliente no sirve con las claves de otro.
- **Formato del valor cifrado** (`bytea`): `0x01 | iv (12) | tag (16) | ciphertext`. AES-256-GCM con IV aleatorio y AAD `<slug>:<campo>`: un valor copiado a otra columna o a otro cliente no descifra.
- **Índice ciego:** `HMAC(clave_hmac, campo ‖ valor normalizado)`. Para identificadores se quitan espacios, puntos y guiones y se pasa a mayúsculas, así `1.234.567.890` y `1234567890` coinciden. Solo admite igualdad (la unicidad de la solicitud activa por cédula es un índice parcial único sobre `cedula_hmac`).
- **API para módulos:** `ctx.campos(db)` devuelve el cifrador del cliente de esa conexión (`cifrar`, `descifrar`, `indice`). El slug sale de `current_database()`, no del request.
- **Nunca en logs:** los valores descifrados solo salen en la respuesta del endpoint con permiso y lectura auditada. Los errores de validación no repiten el valor.
- **Campos cifrados hoy:** `solicitudes.cedula_cifrada`, `solicitudes.fecha_nacimiento_cifrada`, `solicitud_documentos.gps_cifrado`.

**Consecuencias.**
- **Perder `CAMPOS_SECRET` = perder esos campos.** Se respalda fuera del servidor, aparte de los backups de restic, igual que `RESTIC_PASSWORD`.
- Rotación: el byte de versión (`0x01`) permite agregar una clave nueva y re-cifrar en una migración de datos. No está implementada.
- No se puede buscar por prefijo ni ordenar por los campos cifrados.

---

## ADR-017 — Sistema visual: tokens, Figtree y componentes compartidos

**Contexto.** La Fase 0 usó un tema neutro de placeholder. La Fase 1 define el estilo final y lo aplica sin tocar la lógica de los módulos.

**Decisión.**
- **Colores:**
  - fondo `#FFFFFF`; superficie `#F6F6F7` (tarjetas, campos, filas agrupadas). Sin bordes ni sombras.
  - texto `#111113`, secundario `#6E6E73`, terciario `#B4B4B9`. El terciario solo se usa en placeholders y estados deshabilitados: no cumple contraste de texto.
  - primario `#3B6BEB`, con blanco encima.
  - Estados, con la saturación del primario (81.5 %) y la luminosidad ajustada a ≥ 4.5:1 sobre fondo y superficie: error `#E01724`, éxito `#0D8247`, aviso `#A45F11`.
  - El primario sobre superficie da 4.33:1: ahí se usa solo como elemento de interfaz (≥ 3:1), nunca como texto. Por eso `CobroTono` no tiene tono primario.
- **Forma:**
  - Radio 24 en tarjetas, campos, zonas de carga y botón principal.
  - Botón de ícono grande de 56 con radio 28 (`RoundedSuperellipseBorder`, squircle).
  - Chips y segmentados en píldora.
- **Espaciado y medidas:**
  - Escala 4/8/12/16/24/32 (`xs, s, sm, m, l, xl`); margen lateral de pantalla 24.
  - Campos y botón principal de 64 de alto; filas de opción y navegables de 56.
- **Tipografía Figtree**, empaquetada en `packages/core/assets/fonts` (pesos 400/500/600/700/800, SIL OFL 1.1, `OFL.txt` junto a las fuentes). Nunca se descarga en runtime.
  - Título de pantalla: 32, peso 800, tracking −0.5.
  - Cuerpo 17; secundario 15.
- **Componentes compartidos** en `theme/componentes.dart`: `CobroScaffoldModal`, `CobroSegmentado`, `CobroZonaCarga`, `CobroCampo` (con `aviso` para datos dudosos y `error`), `CobroFilaNavegable`, `CobroFilaOpcion`, `CobroBotonPrincipal` (deshabilitado y cargando). También `CobroBotonIcono`, `CobroChip`, `CobroCasilla`, `CobroEtiquetaEstado`, `CobroMensaje`, `CobroFilaMiniatura`, `CobroContenido`, `CobroTituloPantalla`, `CobroSeccion` y `mostrarCobroHojaOpciones`.
- **`theme_overrides`** acepta las claves de `CobroColores.claves`. Se retiraron `secundario` y `borde` (ningún cliente las usaba).
- **Ajuste "Nueva solicitud" (Fase 1):**
  - Colores nuevos: `advertenciaIndicador` `#C77700` (punto de lectura dudosa; solo indicador, ≥ 3:1), `avisoFondo` `#FFF3DC` (fondo de campo dudoso; texto y secundario ≥ 4.5:1 encima), `iconoSecundario` `#8E8E93`, `linea` `#E8E8EC`, `lineaCampo` `#E2E2E6`, `avatarFondo` `#DDE3EC`, `avatarIcono` `#AEB7C5`, `textoDeshabilitado` `#9A9AA0`, `velo` (negro 62 %) y `sombra`.
  - Márgenes de pantalla 28 arriba y 32 abajo; radios 20 (`bloque`), 18 (`miniatura`) y 26 (`botonCarga`).
  - Tipografía: `destacado` 17/700, `seccionPequena` 15/700, `cuerpoMenor` 16, `nota` 14, `boton` 19/700. Título de pantalla con peso 800 (Figtree ExtraBold, del repositorio oficial `erikdkennedy/figtree`).
  - Componentes en `theme/componentes_datos.dart`: `CobroZonaCarga` (vacía y con miniaturas), `CobroMiniaturaCarga`, `CobroEstadoLectura`, `CobroAvatar`, `CobroTextoDesvanecido`, `CobroTarjetaPersona`, `CobroGrupoCampos`, `CobroCampoEnLinea`, `CobroFilaChip`, `CobroBandera`, `CobroCampoTelefono`, `CobroBotonCircular`. Se retiró `CobroFilaMiniatura`.

**Consecuencias.**
- Cambiar el estilo = cambiar `packages/core/lib/src/theme/`. Los módulos no se tocan.
- `tools/test/estilo_test.dart` recorre `app/lib`, `modules/*/lib` y `modules_mock/*/lib` y falla ante colores, fuentes, espaciados, medidas o radios literales.
- `packages/core/test/componentes_test.dart` verifica el contraste y el comportamiento de los componentes.

---

## ADR-018 — Solicitud solo para cliente nuevo; teléfono del solicitante

**Contexto.** El ajuste visual de "Nueva solicitud" quitó el selector "Cliente nuevo / existente". Un cliente que ya existe pide crédito por otro camino (fuera de esta fase). Además, la solicitud necesita un teléfono para contactar al solicitante.

**Decisión.**
- **Solo clientes nuevos.** Si la cédula ya es de un cliente, la app muestra "Esta cédula ya está registrada como cliente" y bloquea el envío (`ClientesContract.buscarPorCedula`). El servidor repite la validación con `ClientesBackendContract` y responde 422 `cedula_ya_cliente`. El campo `cliente_id` sale del cuerpo del envío y la columna queda en `NULL` (se conserva para filas viejas). El fiador sigue siendo un cliente existente.
- **Teléfono obligatorio** en formato E.164:
  - App: `phone_numbers_parser` formatea mientras se escribe y valida por país.
  - Servidor: `libphonenumber-js` (metadatos `max`) lo valida en el esquema zod.
  - País por defecto: `modulos.solicitud.config.pais_telefono` (`CO` | `CR`).
- **Cifrado como la cédula** (ADR-016): columna `solicitudes.telefono_cifrado` (`bytea`, AAD `<slug>:solicitudes.telefono`). No lleva índice ciego: no se busca por teléfono. En la base local de la app vive dentro de SQLCipher.
- **`telefono_cifrado` es nullable** (`002_telefono.sql`): las solicitudes previas no tienen teléfono. Toda solicitud nueva o reenviada lo exige. `DetalleSolicitud.telefono` es `null` solo en esas filas viejas.
- **Rostro para el avatar:** recorte cuadrado de la cara del carnet, solo en memoria de la pantalla (no se guarda ni se envía aparte).
  - Android: ML Kit Face Detection en el equipo.
  - Windows: el servicio `ocr` devuelve `rostro` (OpenCV Haar frontal, la cara más grande). OpenCV va empaquetado en la imagen; no descarga modelos en runtime.
  - Sin rostro: ícono de persona.
- **Banderas:** SVG locales de `flag-icons` 7.8.0 (MIT, licencia junto a los archivos), solo CO y CR. Nunca se descargan.

**Consecuencias.**
- Habilitar otro país de teléfono = agregar su bandera y el código al enum de la config.
- Haar falla con rostros de perfil o muy pequeños: ahí se muestra el ícono. Es solo visual; no afecta la validación.

---

## ADR-019 — Tipo de identificación (cédula / DIMEX), lectura de cada carnet, hojas iOS y moneda

**Contexto.** En Costa Rica hay dos documentos: la cédula del TSE (frente y reverso con MRZ) y el DIMEX de extranjeros (solo se pide el frente; no trae código de barras ni MRZ). Con documentos reales se vio que la imagen comprimida bajaba la precisión del OCR y que Tesseract no leía nada en algunos fondos. Además, los modales debían ser hojas estilo iOS, los campos debían tener un solo estilo y la moneda debía salir de la config del cliente.

**Decisión.**
- **Tipo de identificación por solicitud:** `cedula` | `dimex`.
  - Config: `modulos.solicitud.config.identificaciones` (tipo -> imágenes requeridas) reemplaza a `documentos_requeridos`. Ejemplo CR: `cedula: [cedula_frente, cedula_reverso]`, `dimex: [cedula_frente]`.
  - Tipos admitidos por país (`IDENTIFICACIONES_PAIS`): CO solo `cedula`; CR `cedula` y `dimex`. La config se rechaza si pide un tipo que su país no tiene.
  - Columna `solicitudes.tipo_identificacion` (`003_tipo_identificacion.sql`, `DEFAULT 'cedula'`, `CHECK`). En la app, `sol_solicitudes.tipo_identificacion` (se agrega al abrir si falta).
  - El servidor valida el número por país y tipo (`cedula_invalida`) y que el tipo esté en la config (`identificacion_no_admitida`). Formatos: CR cédula `^[1-9]\d{8}$`, CR DIMEX `^1\d{10,11}$`, CO `^\d{6,10}$`. La app valida lo mismo (`identificacionValida`).
  - La app toma el tipo de la lectura (el extractor reconoce el documento). Si la config tiene más de uno, el usuario lo puede cambiar en la fila "Documento". La config llega de un `jsonb`, que no conserva el orden de las claves: la app ordena los tipos (`cedula` primero) y usa el primero por defecto.
- **Lectura de cada carnet (frente sin código incluido):**
  - El extractor devuelve `ResultadoExtraccion {campos, identificacion, lado}`. El lado corrige la etiqueta provisional de la imagen (frente/reverso). Si ese lado ya lo tenía otra imagen, se intercambian.
  - El servicio `ocr` hace tres pasadas en paralelo sobre la imagen (`gris`, `adaptativa`, `clahe`) y devuelve `pasadas`. El extractor procesa cada pasada y elige por campo el valor de mayor confianza. Si dos pasadas leen lo mismo (cada una ≥ 0.4), sube a 0.85. Un valor que sale solo del OCR queda en 0.79 como máximo (bajo el umbral de 0.8): se pide revisarlo.
  - MRZ: la corrección de dígitos del OCR (O→0, I→1, S→5, B→8…) solo se acepta si cuadran los dígitos de control. Los nombres truncados de la MRZ se completan con la línea "Nombre:" impresa en el reverso, que además devuelve la Ñ y las tildes.
  - En la pantalla, una lectura nueva no pisa un campo autollenado con mayor confianza. Si el valor es el mismo sin tildes, se queda el que las trae. Lo que escribió el usuario nunca se pisa.
  - Verificado con cédulas y un DIMEX reales del cliente. Esas imágenes y sus lecturas quedan solo en `modules/solicitud/test/cedulas_reales/`, ignorada por git. Las pruebas versionadas usan datos inventados.
- **Precisión vs. peso:** se decodifica una vez. Para leer se usa una versión en memoria de lado ≤ 2400 px, JPEG calidad 92, que nunca se guarda ni se envía. Se guarda y se envía la de lado ≤ 1600 px, calidad 75, sin metadatos.
- **Hojas estilo iOS** (`theme/hojas.dart`, `cupertino_ui`). Todos los modales usan `CupertinoSheetRoute` / `showCupertinoSheet` del SDK:
  - `CobroPaginaHoja` para las pantallas modales de go_router ("Nueva solicitud", "Corregir").
  - `mostrarCobroHoja` + `CobroHoja` (título y cerrar) para fiador y nota.
  - `mostrarCobroHojaOpciones` para opciones, `mostrarCobroSelectorFecha` (ruedas día/mes/año, botón "Listo") y `mostrarCobroVisorImagen`.
  - Tocar una miniatura muestra la imagen (ya no abre un selector de tipo: en este módulo solo hay imágenes del documento). Con el documento completo y sin opcionales, desaparece el "+".
- **Un solo estilo de campo** (`CobroCajaCampo`): caja de superficie, etiqueta pequeña arriba y el valor debajo; error dentro de la caja. Lo usan `CobroCampo`, `CobroCampoEnLinea` y `CobroCampoTelefono` (que ahora pide `etiqueta`).
- **Moneda:** el símbolo sale del código ISO de la config (`prefijoMoneda`: CRC ₡, COP $, USD $, EUR €; otro código, "XXX "). `demo` usa CRC (Costa Rica) y `demo2` COP (Colombia). El monto ya no muestra el rango debajo; solo lo muestra como error si queda fuera.
- **iOS** (preparado, sin verificar: requiere Mac):
  - `Info.plist` con los textos de cámara, fotos y ubicación.
  - `Podfile` y `IPHONEOS_DEPLOYMENT_TARGET` en 15.5, que pide ML Kit.
  - ML Kit en el equipo para texto, códigos y rostro. Cámara del sistema, sin el escáner de documentos, que solo existe en Android.

**Consecuencias.**
- Agregar un documento = agregarlo a `tiposIdentificacion`, a `IDENTIFICACIONES_PAIS`, a su formato y a su extractor, más un `ALTER` del `CHECK`.
- La lectura del servidor tarda más (tres pasadas): el proxy `/ocr` espera hasta 45 s.
- Figtree no trae el glifo ₡: el sistema lo dibuja con su fuente.
- El QR del reverso de la cédula CR no se decodifica: su contenido no está documentado.

---

**Actualización (Ajustes 2).** Se quitó el selector manual "Documento": el tipo lo reconoce la lectura y, si no se puede (con más de un tipo posible), la lectura falla y se pide otra foto. El formato del número lo define cada extractor de país.

## ADR-020 — Una sola transición de modal, en core

**Contexto.** ADR-019 usó las hojas Cupertino del SDK y "Nueva solicitud" era un modal. Se pidió que "Nueva solicitud" sea una pantalla normal y que todos los modales (selectores, fiador, nota, fecha, país, origen de la imagen, vista previa, confirmaciones) compartan una transición propia, definida en un solo lugar.

**Decisión.**
- `CobroModal.mostrar` / `CobroHoja.mostrar` (`packages/core/lib/src/theme/hojas.dart`) empujan una `RutaModalCobro`. Es un `PageRoute` no opaco: Flutter solo delega la transición de la ruta de fondo (`delegatedTransition`) entre `PageRoute`.
- Ruta de fondo: escala 0.92, baja 14 px, radio 20 y una capa negra al 18 %, sobre fondo negro. Modal: entra desde abajo, con radio superior 20 y barra de arrastre. 480 ms, `Cubic(0.32, 0.72, 0, 1)`. Todo sale de `CobroTokens.efectos`.
- Se cierra con la X, deslizando hacia abajo (sigue al dedo sin curva; se cierra si se suelta por debajo del 70 % o rápido), tocando fuera o con "atrás".
- Escritorio (Windows, macOS, Linux): mismo efecto, modal centrado, ancho máximo 480 y sin barra de arrastre.
- "Reducir movimiento" del sistema: fundido de 200 ms y el fondo solo se oscurece.
- Un modal sobre otro no vuelve a encoger al de abajo (misma `delegatedTransition`).
- `tools/test/estilo_test.dart` falla si la app o un módulo llama a `showModalBottomSheet`, `showDialog`, `showGeneralDialog`, `showCupertinoSheet`, `showCupertinoModalPopup`, `showDatePicker`, `showTimePicker` o crea rutas de diálogo propias.
- "Nueva solicitud" y "Corregir solicitud" son rutas normales de go_router con botón "volver". Se retiró `CobroPaginaHoja`.

**Consecuencias.**
- Cambiar la transición = cambiar `hojas.dart` y los tokens; los módulos no se tocan.
- Con contenido desplazable, arrastrar sobre la lista la desplaza: el modal se cierra arrastrando desde el encabezado o la barra.

## ADR-021 — Preparación de la foto del documento y medición de precisión

**Contexto.** Las fotos de cédula llegan inclinadas, con fondo (mesa, hojas rayadas), giradas o con mucho margen. La lectura (OCR, MRZ, códigos) fallaba o salía con poca confianza, y no había forma de medir si un cambio la mejoraba.

**Decisión — preparación.**
- Orden fijo: preparar → previsualizar → analizar → comprimir → guardar. La foto preparada reemplaza a la original, que no se guarda en ningún lado.
- Detección: sobre una copia de 800 px, contornos casi rectangulares (rectangularidad ≥ 0.85, proporción 1.35–1.85, que no toquen dos bordes de la foto) en 11 mapas: Canny en tres umbrales y Otsu de gris, saturación, L y b (normal e invertido). Gana el de mejor puntaje (rectangularidad, cercanía a la proporción ID-1 85,6/54 y área).
- Sin contorno: si toda la foto ya tiene la proporción ID-1 (±0.035), es el escáner del sistema y se usa completa; si no, plan B por contenido: bordes sin trazos finos y largos (rayas del papel) ni lo que toca el marco, cerrados en bloques; el bloque mayor más los vecinos, con 6 % de margen y llevado a la proporción ID-1.
- Esquinas: entre las aproximaciones de 4 lados del casco y su rectángulo mínimo gana la de mayor IoU con el casco. Una esquina redondeada o en sombra hacía que `approxPolyDP` dejara fuera un trozo de la tarjeta (en un reverso cortaba la MRZ), y el rectángulo mínimo deforma una tarjeta en perspectiva.
- Recorte con `warpPerspective` (lado largo horizontal, ≤ 2000 px). Orientación 0°/180° por contenido: gana la que lee más texto con confianza (Tesseract `psm 11` en el servidor; ML Kit en el equipo, descartando palabras con ángulo > 90°). Sin texto legible (puntaje < 3): "No encontramos el documento" y no se puede usar.
- Android/iOS: OpenCV por FFI (`dartcv4`, solo `imgproc` e `imgcodecs`). Windows: servicio `ocr` (`POST /preparar`, OpenCV de Python). Mismos umbrales en los dos; las pruebas de `tool/precision` comparan ambos con el set.
- El análisis corre sobre la foto preparada a resolución completa; se retiró la "versión de lectura" de 2400 px.
- Mientras se analiza, `CobroAnalisisDocumento` (core, `theme/analisis.dart`, `CustomPainter`) envuelve la miniatura: una línea de luz con brillo azul-violeta la recorre de arriba abajo en bucle (`duracionBarrido`) y el borde lleva un gradiente azul → violeta → azul que gira (`duracionGiro`). Al terminar, el borde pasa al color del resultado (verde, ámbar o rojo) en `duracionResultado` (300 ms). Colores, grosor y duraciones en `CobroTokens.efectos`. Con "reducir movimiento" no hay barrido ni giro y el color cambia sin transición.
- El texto bajo las miniaturas es el paso real que corre, avisado por el lector (`LectorDocumento.leer(alPaso:)`): "Detectando documento…" (preparación), "Leyendo código de barras…", "Leyendo el texto…", "Buscando el rostro…" (ML Kit; en el servidor códigos y texto van juntos: "Leyendo código de barras y texto…"), "Extrayendo datos…" y "Verificando coincidencias…" (solo si ya hay otra imagen leída). Sin pasos falsos ni esperas inventadas; el lector de pantalla anuncia cada paso.

**Decisión — medición.**
- Set de prueba con documentos reales **fuera del repo** (carpeta en `.gitignore`, nunca se sube): `<id>.jpg` + `esperado.json`.
- `tool/precision/medir_precision_test.dart` (servidor, por `docker exec`) y `app/integration_test/precision_mlkit_test.dart` (ML Kit en un emulador propio; las imágenes se copian a `/data/local/tmp` y se borran al terminar). El reporte trae por campo acierto, aceptado sin revisar y "falso seguro" (mal con confianza alta), y la forma de cada fallo (largo o palabras que coinciden). Nunca valores.

**Consecuencias.**
- Un cambio en la detección se hace en `infra/ocr/preparacion.py` y en `modules/solicitud/lib/src/preparacion/geometria.dart`, y se vuelve a medir.
- `dartcv4` descarga en el build el OpenCV precompilado de su autor (GitHub releases) sin fijar hash; el paquete va con versión fija en `pubspec.lock`. El APK crece por las librerías nativas de OpenCV.
- Preparar en el equipo agrega ~0,1–0,3 s más dos lecturas de ML Kit para la orientación.

---

## ADR-022 — Configuración por módulo con esquema declarativo

**Contexto.** La config de cada módulo salía del yaml del cliente y `actualizar-cliente` la pisaba en cada corrida. Se pidió que el jefe la edite (`PUT /config/modulos/:id`), con un esquema que diga cómo mostrar y validar cada campo y quién puede cambiarlo. La API solo puede leer la base de control (ADR-014), donde vivía la config.

**Decisión.**
- **Esquema declarativo** en el core (`backend/core/src/modules/config_declarada.ts`, exportado en el SDK): `declararConfig(forma, meta, reglas)`. `forma` es un `z.object` con el tipo de cada campo. `meta` trae por campo `etiqueta`, `descripcion`, `control` (`lista` | `numero` | `moneda` | `seleccion` | `interruptor`), `defecto`, `editor` (`jefe` | `superadmin`) y, para selección, `opciones` fijas o `{campo}` (las da otra lista, p. ej. `metodo_por_defecto` sale de `metodos`). `reglas` son validaciones entre campos. No arranca si un campo no tiene metadatos o viceversa. Valida en modo estricto, completa los defectos y nunca repite valores en los errores.
- El módulo exporta `config` en su `index.ts`; `crear-cliente` / `actualizar-cliente` y la API validan con él (se mantiene `validarConfig` para módulos sin esquema).
- **La base manda.** El yaml es la semilla: `crear-cliente` la guarda en `tenant_modules.config`; `actualizar-cliente` la escribe solo al habilitar un módulo. `--forzar-config` reemplaza la semilla y borra lo editado (evento `config.forzada` en la auditoría del cliente).
- **Lo editado vive en la base del cliente**, tabla `config_modulos` (`id` del módulo, `config`, `version`), que el rol del cliente sí puede escribir. Así la API sigue sin escribir en control (ADR-014). Config efectiva = la editada o, si no hay, la semilla; con los defectos del esquema.
- **Rutas del core:**
  - `GET /config/modulos` (cualquier usuario del cliente, no tiene secretos): por módulo, `version` y sus campos con metadatos, `valor`, opciones resueltas y `editable` para quien pregunta.
  - `PUT /config/modulos/:id` (permiso `config.editar`, del core, para `jefe`): `{valores, version?}` con solo lo que cambia; `null` quita un campo opcional. 409 `config_desactualizada` si la versión no coincide, 403 `campo_solo_superadmin` si cambia un campo de la plataforma (el mismo valor no es cambio), 400 `campo_desconocido` / `config_invalida`. Se audita `config.editar` con los nombres de los campos cambiados, sin valores, además del trigger de la tabla.
  - `/me` (`config_modulos`) y `ctx.configCliente` del módulo entregan la efectiva.
- **App:** lee la config al iniciar sesión (`/me`) y después de cada sync (`MotorSync.alTerminar` → `ServicioAuth.actualizarConfig`, `GET /config/modulos`). Sin conexión queda la anterior. Ningún valor configurable va fijo en la app (se quitaron los `'CO'` por defecto de `ConfigSolicitud`).

**Consecuencias.**
- Los campos `superadmin` hoy solo se cambian con el yaml y `--forzar-config`: la API todavía no tiene sesiones de superadmin.
- Un campo nuevo con `defecto` aplica a los clientes existentes sin migración. Uno obligatorio sin defecto exige `--forzar-config` con el yaml completo; mientras tanto se entrega la config tal cual.
- Cambiar la config ya no requiere desplegar ni correr comandos; cambiar su forma sí (es código del módulo).
- `backend/core/test/config_modulos.test.ts` cubre la declaración, los permisos, las versiones, la validación sin valores, la auditoría y `--forzar-config`.

---

## ADR-023 — Motor de OCR del servidor: Tesseract (comparado con PaddleOCR)

**Contexto.** P7 (Ajustes 2) pidió comparar PaddleOCR con Tesseract en el servicio `ocr` con el mismo set de documentos reales (ADR-021) y quedarse con el mejor.

**Prueba.** Contenedor aparte, fuera del repo, igual al servicio `ocr` salvo la función `ocr()`. Usó PaddleOCR 3.8 (PP-OCRv6, `lang=es`, CPU, sin oneDNN, que fallaba con Paddle 3.3) y la misma preparación, pasadas, extractor y validaciones. Se midió con `tool/precision/medir_precision_test.dart` (`COBRO_CONTENEDOR_OCR`). Set: 5 imágenes de 3 documentos (cédula CR ×2, DIMEX).

| | Tesseract, 4 pasadas | PaddleOCR, 4 pasadas | PaddleOCR, 1 pasada |
|---|---|---|---|
| Acierto por documento (5 campos) | 100 % | 100 % | 67–100 % (nombres DIMEX vacío) |
| Falso seguro | 0 % | 0 % | 0 % |
| Campos por imagen sin revisar | 40–100 % | 100 % | 40–100 % |
| Tiempo por imagen | ~2 s | ~90 s | ~15 s |
| Memoria del servicio | ~85 MB | ~950 MB | ~950 MB |
| Imagen Docker | ~0,7 GB | ~2,5 GB (+ modelos descargados al arrancar) | ídem |

**Decisión.** Se queda Tesseract. Con el mismo acierto, PaddleOCR pide revisar menos campos, pero tarda unas 45 veces más en CPU (el usuario espera la lectura frente a la miniatura), usa unas 10 veces más memoria y baja modelos al arrancar. Con una sola pasada, para acercar el tiempo, acierta menos que Tesseract con cuatro.

**Consecuencias.**
- Se puede revisar si el servidor tiene GPU o si el set crece y Tesseract cae: el contenedor de prueba se rehace con el Dockerfile y `servidor_paddle.py` descritos aquí (reemplaza `servidor.ocr`).
- Con 5 imágenes, la medición dice poco de la generalidad: los ajustes de P7 pueden estar adaptados a este set. Cada imagen real nueva que se agregue al set mejora la estimación.

---

## ADR-024 — Varios fiadores por solicitud y consentimiento sin casilla

**Contexto.** El rediseño de "Nueva solicitud" (Fase 1) permite añadir varios fiadores (una fila por fiador y "Añadir otro fiador") y quita la casilla de consentimiento: el texto legal queda sobre el botón "Enviar a revisión". Hasta ahora `solicitudes.fiador_cliente_id` guardaba un solo fiador y la app exigía marcar la casilla.

**Decisión.**
- **Fiadores en su propia tabla.** `004_fiadores.sql` crea `solicitud_fiadores (id, solicitud_id, cliente_id, orden)` con `UNIQUE (solicitud_id, orden)` y `UNIQUE (solicitud_id, cliente_id)`. Copia los fiadores que ya había (orden 1) y borra `fiador_cliente_id`. La tabla se audita como las demás; `id` existe para que la auditoría tenga `entidad_id`.
- **Contrato.** El envío trae `fiadores: string[]` (ids de cliente, en orden) en vez de `fiador_cliente_id`. `DetalleSolicitud.fiadores` reemplaza a `fiadorClienteId`. Un envío con `fiador_cliente_id` (outbox de una app anterior) se lee como `fiadores` de uno o de ninguno.
- **Validación en el servidor**, para cada envío y reenvío: como máximo `max_fiadores` (config del módulo, por defecto 2; 0 = sin fiadores) → `demasiados_fiadores`; sin repetir → `fiador_repetido`; cada uno existe (`fiador_no_encontrado`) y es apto (`fiador_no_apto`, con el motivo del contrato de clientes). El solicitante nunca es su propio fiador: la solicitud solo se crea para una cédula que no es cliente (ADR-018), y un fiador siempre lo es. La app aplica las mismas reglas antes de enviar: excluye al solicitante y a los ya añadidos de la búsqueda, muestra los no aptos sin dejarlos elegir y quita "Añadir fiador" al llegar al máximo.
- **Consentimiento sin casilla.** El texto y su versión están en la config del módulo: `consentimiento_texto` y `consentimiento_version` (los dos `superadmin`). La app muestra el texto sobre el botón. Al enviar manda `consentimiento {aceptado: true, at, version}` con la versión del texto que mostró. El servidor guarda `consentimiento_at` y `consentimiento_version` como antes. No compara la versión con la config actual, porque una solicitud hecha sin conexión pudo mostrar la versión anterior: lo que se guarda es la versión que vio el solicitante.
- **Frases rápidas de la nota** en la config (`notas_rapidas`, editor `jefe`).
- Se agrega el control `texto` a la config declarada (ADR-022) para los dos campos de consentimiento.

**Consecuencias.**
- `004_fiadores.sql` es de un solo sentido: borra la columna después de copiar sus datos.
- Cambiar el texto del consentimiento exige cambiar su versión. Hoy solo se hace con el yaml y `--forzar-config` (no hay sesiones de superadmin, ADR-022).
- `backend/core/test/solicitud.test.ts` cubre el orden, las repeticiones, el máximo, los no aptos e inexistentes, el envío de una app anterior y la versión del consentimiento guardada.

## ADR-025 — Sistema visual iOS con modo claro y oscuro

**Contexto.** El diseño de la pantalla "Nueva solicitud" (cédula por ambos lados) trae una tabla de colores para claro y oscuro y medidas de estilo iOS: grupos redondeados, filas con ícono y chevron, encabezado grande y barra de estado del color del fondo. La app solo tenía tema claro (ADR-017), y el inicio de la solicitud era un modal.

**Decisión.**
- **Dos juegos de colores en core.** `coloresClaros` y `coloresOscuros` con los valores del diseño. `superficie` pasa a llamarse `contenedor` y `linea` pasa a `separador`, como en el diseño. La app usa `ThemeMode.system`.
- **Colores derivados.** El diseño no da todos los colores del modo oscuro: terciario, deshabilitado, avatar, aviso de fondo, línea de campo, círculo de botón, buscador, asa y menú emergente. Se derivan de la escala de grises de iOS y quedan marcados `TODO(diseño)` en `cobro_theme.dart`.
- **Barra de estado** transparente, de borde a borde, con íconos de contraste. Se configura una vez en core con `CobroBarraSistema` y `activarBordeABorde()`, y cambia con el tema.
- **Componentes nuevos en core.** `CobroPantalla` reemplaza a `CobroScaffoldModal`. Se suman `CobroEncabezado` (con la regla de ancho del subtítulo), `CobroFilaAccion` y `CobroTextoAyuda` (antes `CobroTextoLegal`). `CobroGrupo` pasa a radio 26 con margen de 8. Las medidas viven en los tokens (`espacios`, `radios`, `medidas`, `tipografia`).
- **El inicio de la solicitud es una pantalla.** `/solicitudes/nueva` muestra "Nueva solicitud" (Tomar foto / Seleccionar fotos) y pasa al Paso 1 con `pushReplacement`. Los modales quedan para selecciones puntuales (ADR-020).
- **Se mantienen los colores del diseño aunque bajen del contraste AA** en algunos usos. Excepciones, todas impuestas por la tabla del diseño:
  - Claro: textoSecundario sobre el fondo, 2.89:1 (3.25 sobre el contenedor).
  - Claro: primario como texto sobre el fondo, 4.14:1.
  - Claro: aviso sobre el fondo, 4.40:1.
  - Oscuro: error como texto, 3.89:1 sobre el fondo y 3.13:1 sobre el contenedor.
  - Oscuro: éxito como texto, 3.92:1 sobre el fondo y 3.15:1 sobre el contenedor.
  - Oscuro: primario sobre el contenedor, 4.38:1.
  - Oscuro: blanco sobre el primario, 3.85:1.
  
  `packages/core/test/componentes_test.dart` fija estos mínimos para que no empeoren.

**Consecuencias.**
- Toda pantalla nueva debe verse en claro y en oscuro. Las capturas de referencia están en `docs/capturas/sistema_visual/`.
- Lo que no tiene diseño (campos de login con etiqueta, chips y tarjeta de los mocks, hojas de fecha y país, errores del Paso 1, entre otros) queda con `TODO(diseño)` hasta tener uno.
- La regla de estilo (`tools/test/estilo_test.dart`) sigue prohibiendo literales en la app y los módulos.

---

## ADR-026 — Escaneo automático con cámara propia; pantallas finales de la solicitud

**Contexto.** El diseño final de las pantallas 6, 7, 8, 11 y 13 quita los pasos de confirmación: la cámara toma la foto sola cuando la cédula se ve nítida, pide el reverso, lee y vuelve a capturar lo que quedó en duda, y cierra sola. El escáner de documentos de ML Kit (ADR-021) no permite guiar en vivo, recapturar con zoom ni mostrar la cámara dentro del modal. Además, la pantalla 7 ya no muestra indicadores de confianza, y el modal de nota y sus frases rápidas desaparecen.

**Decisión — escaneo (13).**
- **Cámara propia.** Plugin `camera` (CameraX en Android), cámara trasera, sin audio. Cada fotograma (YUV, reducido a 320 px) se mide en un isolate con OpenCV (`dartcv4`): tarjeta con proporción ID-1 que no toca los bordes, área, nitidez (varianza del laplaciano), brillo, reflejos (píxeles > 245) e inclinación. Se retira `google_mlkit_document_scanner`; ML Kit sigue para el texto, los códigos y el rostro.
- **Guía en vivo** (`AnalizadorEscaneo`): "Acerca la cédula", "Más luz, evita reflejos", "Mantén quieto…". Captura sola cuando la tarjeta está completa, nítida, derecha, sin reflejos y quieta durante 3 fotogramas. Los umbrales (`UmbralesEscaneo`) son valores iniciales: se ajustan midiendo con documentos reales.
- **Flujo con cámara** (`ControladorEscaneo`):
  1. La captura muestra un destello; la foto preparada llena el área en 650 ms (`duracionEnderezar`).
  2. "Frente listo · Ahora voltea la cédula". El frente se lee mientras tanto; un DIMEX no pide reverso.
  3. "Leyendo datos · Comparando frente y reverso…" con el barrido de luz (`CobroAnalisisDocumento`).
  4. Para cada dato por debajo de `umbralConfianza`, "Acerca la cámara" y en ámbar "Falta leer …", zoom ×1,5 y recaptura sola. Se queda la imagen que mejor leyó ese dato. Máximo 2 recapturas por dato.
  5. El modal se cierra solo y aparece la pantalla 7.
- **Galería:** hasta 2 imágenes, clasificadas solas como frente y reverso por su contenido. "Leyendo imágenes · Recortando y leyendo datos…". Si una no sirve (borrosa, sin tarjeta, mismo lado dos veces u otro documento), el título dice qué subir ("Sube otro reverso"), el subtítulo en ámbar dice por qué y se activa "Elegir otra imagen". Ese es el único momento con el botón activo; el resto del tiempo el botón está deshabilitado con spinner.
- **Datos en duda llegan vacíos.** Lo que sigue por debajo del umbral tras las recapturas no se llena: el usuario lo escribe en la pantalla 7. No hay puntos ámbar ni estado "revisar".
- **Privacidad sin cambios** (P5): la captura vive en memoria; se guarda solo la imagen preparada y comprimida. Los archivos temporales de `takePicture` se borran al leerlos.
- **Permisos Android.** `CAMERA`; `camera.any` no es obligatorio. `RECORD_AUDIO` y `WRITE_EXTERNAL_STORAGE`, que trae el plugin, se quitan con `tools:node="remove"`.
- **Windows** sigue solo con galería (sin cámara en vivo).

**Decisión — pantallas.**
- **7 (identidad):** foto del cliente en un círculo de 144 (rostro recortado del documento; no se pide otra foto) y botón píldora "Agregar foto" / "Editar". El botón abre una hoja: ver documentos, repetir escaneo, cambiar foto (rostro de otra imagen del documento). Grupo Nombres, Apellidos, Número, Nacimiento con "Obligatorio" en color chevron si están vacíos. Teléfonos estilo Contactos (ADR-027). Sin fila de imágenes ni indicadores.
- **6 (crédito):** píldora con foto y nombre junto al botón atrás; monto 48/700 alineado a la izquierda; menú de método; grupo de fiadores; notas en línea, estilo Contactos, que crecen un renglón a la vez (máximo 500); texto legal sin casilla (ADR-024).
- **11 (añadir fiador):** secciones por inicial, índice A–Z con Ñ (toque o arrastre, vibración leve), búsqueda local abajo, "+" para crear un fiador nuevo (sin diseño aún).
- **Modal de nota y `notas_rapidas` retirados.** `declararConfig` acepta claves retiradas: se ignoran al validar, así una config vieja que todavía trae `notas_rapidas` no falla.
- **Botón principal** `#0072CD` con texto `#61D8FE` en los dos modos (deshabilitado: contenedor y chevron). Contraste ≈ 3:1: excepción impuesta por el diseño, como las de ADR-025.
- **Componentes nuevos en core** (`theme/contactos.dart`): `CobroBarraPersona`, `CobroPildoraPersona`, `CobroBotonPildora`, `CobroFilaTelefono`, `CobroFilaAnadir`, `CobroGrupoNotas`, `CobroLetraSeccion`, `CobroIndiceAlfabetico` y `CobroPieBoton`. Colores nuevos: `botonPrincipal`, `sobreBotonPrincipal`, `eliminar` `#FF3B30`, `anadir` `#34C759`; `placeholderObligatorio` es el chevron.

**Consecuencias.**
- Reemplaza en ADR-021 el paso "previsualizar" (y su "Usar" / "Tomar de nuevo") y el escáner de ML Kit. La preparación, el análisis, la compresión y la medición de precisión siguen igual.
- Las guías de enderezar y alejar, la cámara que no abre, la recaptura de un dato del otro lado y el lado que falta en la galería no tienen diseño: quedan con `TODO(diseño)`. La zona exacta de un dato no se conoce (el OCR no da posiciones): el zoom va al centro.
- El APK incluye CameraX. La detección corre en cada fotograma limitado (un isolate a la vez), sin guardar fotogramas.

---

## ADR-027 — Varios teléfonos por solicitud

**Contexto.** La pantalla 7 permite varios teléfonos con tipo (móvil, casa, trabajo, referencia, otro), estilo Contactos. ADR-018 guardaba uno solo en `solicitudes.telefono_cifrado`.

**Decisión.**
- **Tabla `solicitud_telefonos`** (`005_telefonos.sql`): `solicitud_id` (FK con `ON DELETE CASCADE`), `tipo` (CHECK con los cinco tipos), `numero_cifrado` (`bytea`), `orden` (≥ 1, único por solicitud). El orden 1 es el principal.
- **Migración:** copia cada `telefono_cifrado` como `movil` de orden 1 y borra la columna. Usa el mismo contexto de cifrado (`solicitudes.telefono`), así los bytes se copian sin descifrar.
- **Validación en el servidor:** de 1 a 10 teléfonos, cada uno en E.164 y válido para su país (`libphonenumber-js`), sin repetir (`telefono_repetido`). Se reemplazan todos en cada envío y reenvío.
- **Compatibilidad del outbox:** un envío viejo con `telefono` se lee como `[{tipo: 'movil', numero}]`.
- **Contrato:** `DetalleSolicitud.telefonos` trae la lista; `telefono` se mantiene como el principal.
- **App:** cada teléfono con su país (selector de país por fila); el borrador local guarda la lista en JSON (`sol_solicitudes.telefonos`) y lee la columna vieja `telefono` si la lista no existe.

**Consecuencias.**
- Reemplaza en ADR-018 la columna `telefono_cifrado` y el "teléfono obligatorio" único: ahora es al menos uno.
- Los selectores de tipo y de país no tienen diseño: son hojas de opciones de core con `TODO(diseño)`.
