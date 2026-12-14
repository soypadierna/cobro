# Módulo: `solicitud`

## 1. Propósito

Crear solicitudes de crédito en campo, con los documentos del solicitante, y seguir su estado hasta la decisión. Lo usan analistas y cobradores (crean y corrigen), supervisores (ven todas) y el jefe.

Es el **dueño del estado** de la solicitud (ADR-015). `revision` solo decide a través de `SolicitudesContract`.

**Fuera de alcance:** el desembolso, el plan de pagos, la decisión de crédito (la toma `revision`) y la gestión de clientes (la da `clientes`).

## 2. Manifiesto

Ver `modules/solicitud/module.yaml`:

- `depends: [clientes]`
- `provides: { app: [], backend: [SolicitudesContract] }`
- `requires: { app: [ClientesContract], backend: [ClientesBackendContract] }`
- `offline: true`

**Config por cliente** (`clients/<slug>.yaml` → `modulos.solicitud.config`), validada por `backend/modules/solicitud/config.ts`:

```yaml
modulos:
  solicitud:
    config:
      metodos: [Efectivo, Transferencia]                 # método de desembolso
      documentos_requeridos: [cedula_frente, cedula_reverso]
      documentos_opcionales: [comprobante_ingresos, recibo_servicio, foto_negocio, otro]
      monto_minimo: 50000                                # unidad mínima de la moneda del cliente
      monto_maximo: 2000000
      pais_documento: CO                                 # extractor de documentos: CO | CR
      pais_telefono: CO                                  # país por defecto del teléfono: CO | CR
```

## 3. Permisos

| Permiso | Qué permite | Roles por defecto |
|---|---|---|
| `solicitud.crear` | Crear y enviar solicitudes, subir documentos, OCR del servidor | jefe, analista, cobrador |
| `solicitud.ver_propias` | Ver las solicitudes que creó y sus documentos | jefe, analista, cobrador |
| `solicitud.ver_todas` | Ver todas las solicitudes del cliente y sus documentos | jefe, supervisor |
| `solicitud.corregir` | Corregir y reenviar una solicitud devuelta (solo las propias) | jefe, analista, cobrador |

## 4. Contratos

- **Provee:** `SolicitudesContract` (backend). Lo usa `revision` para tomar una solicitud (`enviada → en_revision`) y registrar la decisión. Pasa `bateriaSolicitudes` contra PostgreSQL (`backend/core/test/solicitud.test.ts`).
- **Consume:**
  - `ClientesContract` (app): bloquear una cédula que ya es cliente (solo se aceptan clientes nuevos, ADR-018) y evaluar al fiador antes de enviar.
  - `ClientesBackendContract` (backend): repetir esas validaciones en el servidor al enviar.

## 5. Datos

### Backend (`backend/modules/solicitud/migrations/001_solicitud.sql`)

| Tabla | Columnas clave | Sensible | Notas |
|---|---|---|---|
| `solicitudes` | `id` (UUIDv7 de la app), `estado`, `cedula_cifrada`, `cedula_hmac`, `fecha_nacimiento_cifrada`, `telefono_cifrado`, `monto_solicitado`, `monto_aprobado`, `metodo`, `fiador_cliente_id`, `consentimiento_at`, `consentimiento_version`, `creado_por`, `version` | Sí | Cédula, fecha y teléfono cifrados (ADR-016). `telefono_cifrado` llega en `002_telefono.sql` y es `NULL` solo en filas previas a ADR-018; `cliente_id` queda en `NULL`. `CHECK monto_aprobado <= monto_solicitado`. Índice único parcial por `cedula_hmac` en estados activos |
| `solicitud_documentos` | `id` (= id del archivo), `tipo`, `origen` (camara/galeria), `gps_cifrado`, `capturado_at`, `sha256`, `ocr_confianza` | Sí | La imagen vive en `archivos` (sin EXIF; se rechaza si lo trae) |
| `solicitud_eventos` | `de_estado`, `a_estado`, `actor`, `motivo`, `monto`, `at` | No | Append-only |

**Estados:** `enviada → en_revision → aprobada | rechazada | devuelta`, y `devuelta → enviada` al corregir.

**Validación al enviar** (servidor; la app valida lo mismo antes):
- la cédula no es de un cliente existente (`cedula_ya_cliente`);
- teléfono en E.164 y válido para su país (`libphonenumber-js`; si no, 400);
- documentos requeridos presentes, subidos y con el mismo SHA-256;
- monto en el rango de la config;
- método de la config;
- consentimiento aceptado, con fecha y versión del texto;
- fiador existente y apto (`ClientesBackendContract`);
- sin otra solicitud activa con la misma cédula.

Online, un fallo responde 422 con un `codigo`. Por sync (offline), la solicitud queda `devuelta` con el motivo, para que el creador la corrija.

### App (local, cifrada con SQLCipher)

- `sol_solicitudes`: borradores y solicitudes propias (estado, montos, teléfono, motivo, versión del servidor). La columna `telefono` se agrega al abrir si falta.
- `sol_documentos`: la imagen comprimida (BLOB) y su metadato hasta que el servidor confirma el envío. Después se borra el BLOB.
- **Outbox:** `solicitud.enviar` / `solicitud.reenviar`. El `ParticipanteSolicitudes` sube los documentos (PUT idempotente por id) antes de cada operación. El estado vuelve al creador por `/sync/pull` (cambios con `destinatario`). El servidor gana.
- Las imágenes **nunca** se guardan en la galería ni en carpetas públicas. Los temporales de la cámara se borran.

## 6. Endpoints (`/m/solicitud/...`)

| Método | Ruta | Permiso | Respuesta |
|---|---|---|---|
| GET | `/config` | crear o corregir | config del cliente |
| PUT | `/documentos/:id` | crear o corregir | multipart. 201 nuevo, 200 idéntico, 409 distinto, 415 tipo, 422 con metadatos |
| POST | `/solicitudes` | crear | 201 `{id, estado, version}`; 422 `{codigo}` |
| POST | `/solicitudes/:id/reenviar` | corregir | solo devueltas propias |
| GET | `/solicitudes` | ver_propias o ver_todas | lista (sin cédula) |
| GET | `/solicitudes/:id` | ver_propias o ver_todas | detalle con cédula descifrada; lectura auditada |
| GET | `/documentos/:id/contenido` | ver_propias o ver_todas | imagen, `no-store`; descarga auditada |
| POST | `/ocr` | crear o corregir | proxy al servicio interno `ocr` (Tesseract `spa` + zxing) |

Nada sensible en URLs: la cédula va en el cuerpo. Ver solicitudes ajenas sin `ver_todas` responde 404.

## 7. UI

- `/solicitudes`: "Solicitudes", la lista propia con su estado. Sincroniza al abrir.
- `/solicitudes/nueva`: modal "Nueva solicitud" (solo cliente nuevo, ADR-018). Capturas en `docs/capturas/{android,windows}_{sin_imagenes,cargado,desplegado}.png`:
  - **Zona de carga:** vacía ("Subir imágenes · Cédula por ambos lados") o con miniaturas en fila horizontal (tipo editable, quitar, "+" para agregar).
  - **Estado de la lectura** bajo las miniaturas: leyendo (spinner), correcta, dudosa (con los campos a revisar) o fallida.
  - **Tarjeta del solicitante:** avatar con el rostro recortado del carnet (o ícono), nombre en una línea (se desvanece solo si no cabe) y cédula con espacios por país (CO de a miles: `1 234 567 890`; CR `1 1234 0567`). Plegada por defecto; se despliega sola si la lectura no es correcta. Desplegada: nombres/apellidos, número de cédula y nacimiento (selector de fecha). Un dato dudoso queda resaltado hasta que el usuario lo toca y sale del campo.
  - Si la cédula ya es cliente: "Esta cédula ya está registrada como cliente" y no se puede enviar.
  - **Teléfono** obligatorio: bandera + prefijo (CO/CR, por defecto `pais_telefono`), formato mientras se escribe.
  - Monto con formato de la moneda y rango; filas Método, Fiador (bloqueado con el motivo si no es apto) y Nota (≤ 500, en hoja aparte).
  - Consentimiento obligatorio. "Enviar a revisión" se habilita solo cuando todo es válido.
- `/solicitudes/:id`: detalle con estado, motivo y montos. Si está devuelta: "Corregir y reenviar".

### Captura y extracción

- **Android:**
  - Escáner de documentos de ML Kit (con respaldo a la cámara del sistema) o galería.
  - Lectura offline con ML Kit: códigos (PDF417, QR) y texto.
- **Windows:** solo elegir archivo; la lectura la hace el servicio `ocr` vía `POST /m/solicitud/ocr`.
- **Compresión:** lado mayor ≤ 1600 px, JPEG calidad 75, sin EXIF/ICC/XMP, orientación aplicada.
- **Por documento:** tipo, origen, hora de captura, SHA-256, confianza del OCR y GPS si el usuario lo permite.
- **Rostro (avatar):** Android con ML Kit Face Detection; Windows con el `rostro` que devuelve el servicio `ocr` (OpenCV Haar). Se recorta en memoria (cuadrado de 192 px) y no se guarda ni se envía.
- **Orden de extracción:** códigos de barras y MRZ primero; luego OCR + expresiones regulares (`ExtractorDocumento`, uno por país).

| País | Verificado | Genérico (pendiente de verificar con documentos reales) |
|---|---|---|
| CO | MRZ TD1 (ICAO 9303) probada con el espécimen ICAO en ML Kit y Tesseract. La fecha la protege un dígito de control; nombres y apellidos no tienen dígito y llevan la confianza del OCR de su línea (Tesseract leyó "MARIA" como "MARTA": se marca para revisión). Con la imagen comprimida, Tesseract lee la MRZ de forma irregular: a veces los dígitos de control la descartan y nombres y fecha se escriben a mano. Pendiente: segunda pasada del servidor sobre las líneas MRZ con lista blanca `A-Z0-9<` | Número de cédula por regex sobre OCR y contenido de PDF417/QR. Siempre se marca para revisión |
| CR | — | Número de cédula de 9 dígitos por regex. Fecha genérica |

No se inventaron formatos de códigos de barras: el contenido del PDF417 de la cédula colombiana no se decodifica campo a campo hasta verificarlo con documentos reales.

## 8. Seguridad y privacidad

- Cédula, fecha de nacimiento, teléfono y GPS cifrados por campo (ADR-016); duplicados de cédula por índice ciego.
- Se auditan la lectura del detalle y cada descarga de imagen.
- El servidor rechaza imágenes con EXIF/XMP y tipos fuera de JPEG/PNG/WebP.
- El servicio `ocr` no tiene puertos publicados, corre sin root y no registra el contenido.
- Retención: tablas registradas con `cobro_registrar_tabla` (`ultima_interaccion`).

## 9. Pruebas

- `backend/core/test/solicitud.test.ts`:
  - batería de `SolicitudesContract`;
  - flujo completo con aprobación por un monto menor;
  - CHECK de monto aprobado;
  - fiadores no aptos, cédula duplicada y cédula que ya es cliente;
  - teléfono obligatorio y válido por país;
  - cifrado en reposo;
  - permisos y aislamiento entre clientes;
  - sync offline.
- `modules/solicitud/test/solicitud_test.dart`:
  - MRZ (espécimen ICAO) y extractores CO/CR;
  - formato de montos, cédula por país y teléfono;
  - recorte del rostro;
  - compresión sin EXIF;
  - manifiesto;
  - formulario: lectura dudosa, confirmación, avatar, teléfono, cédula que ya es cliente y fiador bloqueado.

### E2E (solo desarrollo)

`app/integration_test/solicitud_e2e_test.dart` corre la app real contra la API local con el usuario `e2e` (`DEV_E2E_PASSWORD` en `infra/.env`): login, menú, dos imágenes inyectadas desde archivo (sin el diálogo nativo), lectura, corrección de datos con una cédula nueva al azar, teléfono, monto, método, consentimiento y envío. Guarda las capturas `<plataforma>_{login,inicio,sin_imagenes,cargado,desplegado,enviada}.png` (y `fallo.png` si algo no aparece). Las imágenes son `especimen_frente_rostro.jpg` (espécimen ICAO con un rostro) y `especimen_reverso.jpg`. Requiere el build `clients/dev/demo.yaml` (API en `http://localhost:3000`).

**Windows** (lectura del servidor). El tool de Flutter busca `cobro.exe`:

```bash
dart run tools/build_client clients/dev/demo.yaml
cd app && flutter build windows --debug && cp build/windows/x64/runner/Debug/cobro_demo.exe build/windows/x64/runner/Debug/cobro.exe
flutter test integration_test/solicitud_e2e_test.dart -d windows --dart-define=E2E_CONTRASENA=... --dart-define=E2E_IMAGENES=<carpeta> --dart-define=E2E_CAPTURAS=<carpeta>
```

**Android** (emulador; lectura con ML Kit). `flutter test` desinstala la app al terminar, así que las imágenes van en `/data/local/tmp/cobro` y las capturas en `/sdcard/Download/cobro_capt`. El permiso de ubicación se concede por `adb` apenas se instala la app (si no, el diálogo nativo bloquea la captura):

```bash
adb reverse tcp:3000 tcp:3000
adb push especimen_frente_rostro.jpg especimen_reverso.jpg /data/local/tmp/cobro/
# en otra terminal, cuando aparezca el paquete:
adb shell pm grant com.cobro.demo android.permission.ACCESS_FINE_LOCATION
flutter test integration_test/solicitud_e2e_test.dart -d <emulador> --dart-define=E2E_CONTRASENA=... --dart-define=E2E_IMAGENES=/data/local/tmp/cobro --dart-define=E2E_CAPTURAS=/sdcard/Download/cobro_capt
adb pull /sdcard/Download/cobro_capt/. <carpeta>
```

## 10. Checklist de entrega

- [x] Solo importa `cobro_core` y paquetes de terceros.
- [x] Quitar `revision_mock` deja el build válido; quitar `clientes_mock` falla con mensajes claros (`tools/test/build_client_test.dart`).
- [x] `flutter analyze`, `flutter test`, `tsc` y `vitest` en verde.
- [x] `CONTRACTS.md`, ADR-016, ADR-018 y este archivo.
