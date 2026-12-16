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

**Config por cliente** (`clients/<slug>.yaml` → `modulos.solicitud.config`, la semilla), declarada en `backend/modules/solicitud/config.ts` (ADR-022). El jefe edita con `PUT /config/modulos/solicitud` los campos `metodos`, `metodo_por_defecto`, `monto_minimo`, `monto_maximo` y `pais_telefono`; `identificaciones`, `documentos_opcionales` y `pais_documento` son de la plataforma (yaml + `actualizar-cliente --forzar-config`):

```yaml
modulos:
  solicitud:
    config:
      metodos: [Efectivo, Transferencia]                 # método de desembolso
      metodo_por_defecto: Efectivo                       # preseleccionado; uno de metodos (opcional)
      identificaciones:                                  # tipo de identificación -> imágenes requeridas (ADR-019)
        cedula: [cedula_frente, cedula_reverso]
        dimex: [cedula_frente]                           # solo CR: el DIMEX pide solo el frente
      documentos_opcionales: []                          # p. ej. comprobante_ingresos, recibo_servicio, foto_negocio, otro
      monto_minimo: 50000                                # unidad mínima de la moneda del cliente
      monto_maximo: 2000000
      pais_documento: CR                                 # extractor y tipos admitidos: CO (cedula) | CR (cedula, dimex)
      pais_telefono: CR                                  # país por defecto del teléfono: CO | CR
```

La moneda es la del cliente (`moneda.codigo` del yaml): el monto se muestra con su símbolo (CRC ₡, COP $). `demo` está en Costa Rica (CRC) y `demo2` en Colombia (COP).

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
| `solicitudes` | `id` (UUIDv7 de la app), `estado`, `tipo_identificacion` (`cedula` \| `dimex`, `003_tipo_identificacion.sql`), `cedula_cifrada`, `cedula_hmac`, `fecha_nacimiento_cifrada`, `monto_solicitado`, `monto_aprobado`, `metodo`, `consentimiento_at`, `consentimiento_version`, `creado_por`, `version` | Sí | Cédula y fecha cifradas (ADR-016). `telefono_cifrado` (`002_telefono.sql`) pasó a `solicitud_telefonos` y se borró en `005_telefonos.sql` (ADR-027); `cliente_id` queda en `NULL`. `CHECK monto_aprobado <= monto_solicitado`. Índice único parcial por `cedula_hmac` en estados activos |
| `solicitud_documentos` | `id` (= id del archivo), `tipo`, `origen` (camara/galeria), `gps_cifrado`, `capturado_at`, `sha256`, `ocr_confianza` | Sí | La imagen vive en `archivos` (sin EXIF; se rechaza si lo trae) |
| `solicitud_telefonos` | `solicitud_id`, `tipo` (`movil` \| `casa` \| `trabajo` \| `referencia` \| `otro`), `numero_cifrado`, `orden` (`005_telefonos.sql`, ADR-027) | Sí | E.164 cifrado con el contexto `solicitudes.telefono`; el orden 1 es el principal; se reemplazan todos en cada envío |
| `solicitud_fiadores` | `solicitud_id`, `cliente_id`, `orden` (`004_fiadores.sql`, ADR-024) | No | Un fiador por fila, en orden; sin repetir por solicitud |
| `solicitud_eventos` | `de_estado`, `a_estado`, `actor`, `motivo`, `monto`, `at` | No | Append-only |

**Estados:** `enviada → en_revision → aprobada | rechazada | devuelta`, y `devuelta → enviada` al corregir.

**Validación al enviar** (servidor; la app valida lo mismo antes):
- tipo de identificación presente en la config (`identificacion_no_admitida`);
- número con el formato del país y tipo (`cedula_invalida`): CR cédula 9 dígitos sin cero inicial, CR DIMEX 11 o 12 dígitos que empiezan en 1, CO 6 a 10 dígitos;
- la cédula no es de un cliente existente (`cedula_ya_cliente`);
- de 1 a 10 teléfonos con tipo, cada uno en E.164 y válido para su país (`libphonenumber-js`; si no, 400), sin repetir (`telefono_repetido`). Un envío viejo del outbox con `telefono` se lee como un móvil;
- documentos requeridos por el tipo de identificación presentes, subidos y con el mismo SHA-256;
- monto en el rango de la config;
- método de la config;
- consentimiento aceptado, con fecha y versión del texto;
- fiadores (ADR-024): hasta `max_fiadores`, sin repetir, cada uno existente y apto (`ClientesBackendContract`);
- sin otra solicitud activa con la misma cédula;
- frente y reverso del mismo documento (CR, cédula con los dos lados; `documento_no_coincide`): la API relee las dos imágenes guardadas con el servicio `ocr` (`POST /comparar`, extractor de Costa Rica en Python, `infra/ocr/extractor_cr.py`) y compara tipo y número. El servicio solo responde `coincide`/`motivo`, nunca los valores. El intento queda en `auditoria` con la acción `documento_no_coincide`, sin valores (en línea, en una transacción aparte porque el envío se deshace). Si el servicio no responde no se bloquea: se audita `documento_no_verificado`.

Online, un fallo responde 422 con un `codigo`. Por sync (offline), la solicitud queda `devuelta` con el motivo, para que el creador la corrija.

### App (local, cifrada con SQLCipher)

- `sol_solicitudes`: borradores y solicitudes propias (estado, tipo de identificación, montos, teléfonos, motivo, versión del servidor). Los teléfonos van en la columna `telefonos` (JSON `[{tipo, numero}]`); si falta, se lee la columna vieja `telefono`. Las columnas se agregan al abrir si faltan.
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
| POST | `/ocr` | crear o corregir | proxy al servicio interno `ocr` (Tesseract `spa` en tres pasadas + zxing + rostro), espera hasta 45 s |
| POST | `/cedula-activa` | crear o corregir | `{cedula, excluir?}` en el cuerpo → `{activa}`: solo sí o no (mismo criterio que `solicitud_duplicada`, sin datos de la otra) |
| POST | `/preparar` | crear o corregir | proxy a `ocr` `POST /preparar`: `{detectado, metodo, rotacion, imagen}` (JPEG base64 recortado y orientado); 422 `documento_no_detectado` (ADR-021) |

Nada sensible en URLs: la cédula va en el cuerpo. Ver solicitudes ajenas sin `ver_todas` responde 404.

## 7. UI

- `/solicitudes`: "Solicitudes", la lista propia con su estado. Sincroniza al abrir.
- `/solicitudes/nueva` y `/solicitudes/:id/corregir` (solo cliente nuevo, ADR-018). Diseño final en ADR-026. Las capturas se toman cuando se retomen las pruebas.
  - **Inicio (8):** "Nueva solicitud · Cédula por ambos lados", filas Tomar foto (solo con cámara) y Seleccionar fotos (hasta 2), y el texto "Con la cámara, la foto se toma sola cuando la cédula se ve nítida.".
  - **Escaneo (13):** modal con la cámara en vivo (marco blanco y "● Cámara") o la imagen elegida arriba, de borde a borde; cerrar sobre la imagen; título y subtítulo; botón abajo deshabilitado con spinner salvo "Elegir otra imagen". Captura y recaptura solas, sin confirmaciones; se cierra solo al terminar (ver Captura y extracción).
  - **Identidad (7):** atrás 48; foto del cliente en un círculo de 144 (rostro del documento) y "Agregar foto" / "Editar", que abre una hoja con ver documentos, repetir escaneo y cambiar foto. Grupo Nombres, Apellidos, Número, Nacimiento: vacío muestra "Obligatorio"; los datos que el escaneo dejó en duda llegan vacíos. Teléfonos estilo Contactos: "−" rojo (oculto con uno solo), tipo con chevron (hoja de tipos), línea, prefijo (hoja de país) y número; "+ añadir teléfono". Al menos uno; el primero es el principal. Bloqueos (ya es cliente, otra solicitud activa, imágenes que no coinciden) en rojo bajo la foto. "Continuar" se habilita con todo completo y válido.
  - **Crédito (6):** atrás 48 y píldora con foto y nombre; monto 48/700 editable con formato de moneda; menú del método (por defecto `metodo_por_defecto`); fiadores (foto, nombre, X; "Añadir fiador" / "Añadir otro fiador" hasta `max_fiadores`); "Notas" en línea que crece (≤ 500); texto legal de la config sin casilla (se guarda su versión) y "Enviar a revisión". "Volver" (y el botón atrás del sistema) regresa a la 7 sin perder nada.
  - **Añadir fiador (11):** X, título y "+" (crear fiador nuevo, sin diseño aún); clientes por inicial con índice A–Z y Ñ a la derecha; foto, nombre y estado (verde "Apto" / "N fiadurías"; rojo "En mora" / "N fiadurías" en el máximo, atenuado y sin poder elegirse); sin el solicitante ni los ya añadidos; búsqueda local abajo, "Buscar por nombre o cédula".
  - El borrador (cifrado, sin conexión) se guarda al cambiar de paso y al salir.
- `/solicitudes/:id`: detalle con estado, motivo y montos. Si está devuelta: "Corregir y reenviar".

### Captura y extracción

- **Android:**
  - Escaneo con cámara propia (plugin `camera`) o galería (ADR-026). Cada fotograma se mide con OpenCV en un isolate (tarjeta ID-1, área, nitidez, brillo, reflejos, inclinación) para guiar ("Acerca la cédula", "Más luz, evita reflejos", "Mantén quieto…") y capturar solo. Pide el reverso salvo con DIMEX; cada dato en duda se recaptura sola con zoom, máximo 2 veces.
  - Lectura offline con ML Kit: códigos (PDF417, QR), texto y rostro.
- **iOS** (preparado, sin verificar en un equipo): cámara del sistema o galería, y lectura con ML Kit en el equipo. `Info.plist` con los textos de cámara, fotos y ubicación; mínimo iOS 15.5 (`app/ios/Podfile`).
- **Windows:** solo elegir archivo; la preparación y la lectura las hace el servicio `ocr` vía `POST /m/solicitud/preparar` y `POST /m/solicitud/ocr`.
- **Imagen del documento de identidad** (ADR-021), en este orden fijo: preparar → previsualizar → analizar → comprimir → guardar.
  1. **Preparar:** detectar la tarjeta (contornos con proporción ID-1 sobre varios mapas; sin borde visible, el bloque de contenido), recortar y corregir la perspectiva, y orientar 0°/180° por el texto que se lee (no por EXIF). Android/iOS: OpenCV en el equipo (`dartcv4`) + ML Kit; Windows: servicio `ocr`. Mismo algoritmo y umbrales (`infra/ocr/preparacion.py` = `lib/src/preparacion/geometria.dart`).
  2. **Mostrar:** la foto preparada llena el área del escaneo (650 ms). Sin confirmación (ADR-026): si no sirve, la cámara vuelve a capturar o la galería pide otra imagen.
  3. **Analizar** la foto preparada a resolución completa (lado largo ≤ 2000, JPEG 92, solo en memoria). La miniatura lleva el marco animado de core (`CobroAnalisisDocumento`) y el texto es el paso real que corre; al terminar, el borde queda del color del resultado (ADR-021). Capturas: `docs/capturas/android_analisis.png`, `windows_analisis.png`.
  4. **Comprimir:** lado ≤ 1600 px, JPEG 75, sin EXIF/ICC/XMP. El SHA-256 es del archivo final.
  5. **Guardar** en el almacén cifrado y el outbox. La foto original no se guarda en ningún lado (ni equipo, ni outbox, ni servidor).
- Las imágenes opcionales (no de identidad) solo se comprimen y guardan.
- **Por documento:** tipo, origen, hora de captura, SHA-256, confianza del OCR y GPS si el usuario lo permite.
- **Rostro (avatar):** ML Kit Face Detection en Android/iOS; en Windows, el `rostro` que devuelve el servicio `ocr` (OpenCV Haar). Se recorta en memoria (cuadrado de 192 px) y no se guarda ni se envía.
- **Servicio `ocr`:** cuatro pasadas de Tesseract en paralelo devueltas en `pasadas`: `gris` y `clahe` tal cual, y `realzada` y `adaptativa` sobre una copia realzada solo para el análisis (ampliada a 2000 px de ancho si es menor y enfocada con máscara de desenfoque). Así se leen carnets con fondo de líneas, poco contraste o letra chica. Los códigos se buscan a escala 1 y, si no aparece ninguno, ×2 y ×3 (el QR del reverso CR solo se lee ampliado). Motor: Tesseract (ADR-023).
- **Extracción** (`ExtractorDocumento`, uno por país). Devuelve campos, tipo de identificación y lado.
  - Prioridad por fuente: código de barras > MRZ (dígitos de control) > OCR + expresiones regulares.
  - Cada pasada se extrae por separado y, por campo, gana la de mayor confianza. Si dos pasadas leen lo mismo, la confianza sube a 0.85.
  - Un valor que sale solo del OCR no pasa de 0.79: se pide revisarlo.
  - Entre pasadas que leen el mismo valor sin tildes, queda el que trae tildes o Ñ (la MRZ no las tiene).
  - **Validaciones cruzadas** (`validarCampos`, al final de `extraer`): número con el formato del país y tipo; fecha real de una persona de 18 a 100 años; nombres y apellidos solo con letras; un apellido que casi siempre lleva Ñ (NUÑEZ, MUÑOZ, PEÑA…) leído sin ella. Lo que no pasa queda en 0.4: dudoso, nunca se da por bueno. QR y MRZ con números distintos: dudoso. Frente y reverso con números distintos: no se puede seguir (P8).
  - Una lectura nueva no pisa un campo autollenado con más confianza ni lo escrito por el usuario. Si el valor es el mismo sin tildes, se queda el que las trae.

| País | Documento | Qué se lee |
|---|---|---|
| CO | Cédula | MRZ TD1 (ICAO 9303) probada con el espécimen ICAO en ML Kit y Tesseract: fecha con dígito de control; nombres y apellidos con la confianza de su línea. Número por regex sobre OCR y contenido de PDF417/QR, siempre para revisión. El PDF417 no se decodifica campo a campo hasta verificarlo con documentos reales |
| CR | Cédula (TSE), frente | Verificado con cédulas reales. Número `1 2345 0678`; etiquetas "Nombre:", "1°Apellido:", "2°Apellido:", "F. Nac: dd/mm/aaaa". Un solo apellido leído se marca para revisión |
| CR | Cédula (TSE), reverso | Verificado. MRZ TD1 `IDCRI` + número de 9 (dígito de control, con corrección de dígitos del OCR) y "Nombre:" con el nombre completo, que completa los nombres truncados de la MRZ y devuelve la Ñ. QR: URL de verificación del TSE (`https://…tse.go.cr`, parámetro `cedula` de 9 dígitos); se lee el número en el equipo, la URL nunca se abre; gana a la MRZ. Algunos reversos traen además número y nombre impresos |
| CR | DIMEX, frente | Verificado con un DIMEX real. Sin código ni MRZ: "Apellidos" y "Nombre" con el valor en la línea siguiente, "Documento No." de 11 o 12 dígitos, "F.nac dd mm aaaa" o, sin etiqueta (en la línea de la nacionalidad), la única fecha de una persona de 18 a 100 años fuera de las líneas de emisión y vencimiento (se pide revisar). Se reconoce por "Migración", "Extranjería", "DIMEX" o "Residente" |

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
  - teléfonos: al menos uno, válidos por país, sin repetir, varios con tipo y compatibilidad con el envío viejo;
  - cifrado en reposo;
  - permisos y aislamiento entre clientes;
  - sync offline.
- `modules/solicitud/test/solicitud_test.dart`:
  - MRZ (espécimen ICAO) y extractores CO/CR: cédula CR (frente y reverso) y DIMEX con datos inventados, pasadas que coinciden;
  - config: orden de los tipos de identificación; formato del número por país y tipo;
  - formato de montos, cédula por país y teléfono;
  - recorte del rostro;
  - compresión sin EXIF;
  - manifiesto;
  - formulario: lectura dudosa, lado corregido por la lectura, visor de imagen, confirmación, avatar, teléfono, cédula que ya es cliente y fiador bloqueado.
- `modules/solicitud/test/cedulas_reales_test.dart`: corre `ExtractorCostaRica` sobre las lecturas del servidor de documentos reales. Se salta si no existe la carpeta.

### Documentos reales (solo en el equipo de desarrollo)

`modules/solicitud/test/cedulas_reales/` está ignorada por git (su propio `.gitignore`) y **nunca se versiona**: contiene datos personales. Guarda las imágenes (`<nombre>.jpg`), la lectura del servidor (`<nombre>.servidor.json`) y lo esperado (`esperado.json`: `{nombre: {identificacion, lado, campos}}`). La prueba solo imprime campos y confianzas, nunca los valores. Para regenerar una lectura con el servicio `ocr` local (sin puertos publicados): la imagen entra por stdin de `docker exec`, así no queda copia en el contenedor.

```bash
docker exec -i cobro-ocr-1 python3 -c "import sys,urllib.request as u; print(u.urlopen(u.Request('http://localhost:8080/procesar', sys.stdin.buffer.read()), timeout=120).read().decode())" \
  < modules/solicitud/test/cedulas_reales/cr1_frente.jpg > modules/solicitud/test/cedulas_reales/cr1_frente.servidor.json
```

### E2E (solo desarrollo)

`app/integration_test/solicitud_e2e_test.dart` corre la app real contra la API local con el usuario `e2e` (`DEV_E2E_PASSWORD` en `infra/.env`): login, menú, las dos imágenes elegidas a la vez desde archivo (sin el diálogo nativo), vista previa de las dos fotos preparadas, cada una a su lado por la lectura (espera cada miniatura), visor de imagen, sin "+" con el documento completo, corrección de datos con una cédula CR nueva al azar, fecha en la hoja de ruedas, teléfono +506, monto en colones, método, consentimiento y envío (espera el aviso y que la hoja se cierre). Guarda las capturas `<plataforma>_{login,inicio,sin_imagenes,vista_previa,analisis,leido,visor,cargado,fecha,paso1,paso2,enviada}.png` (y `fallo.png` si algo no aparece). Las imágenes son `especimen_frente_rostro.jpg` (espécimen ICAO ficticio con un rostro, rotulado "CEDULA DE IDENTIDAD" para que se reconozca el tipo) y `especimen_reverso.jpg`. Requiere el build `clients/dev/demo.yaml` (API en `http://localhost:3000`).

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
- [x] `CONTRACTS.md`, ADR-016, ADR-018, ADR-019 y este archivo.
