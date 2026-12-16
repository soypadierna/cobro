# Contratos entre módulos

Los módulos nunca se importan entre sí: se comunican por contratos (ADR-015). Hay dos grupos:

- **app** (Dart, `packages/core/lib/src/contracts`). Un módulo **provee** un contrato registrando su
  implementación en `register(ctx)` (`ctx.registrar<T>(impl)`). Lo **consume** con
  `ref.read(registroModulosProvider).contrato<T>()`.
- **backend** (TypeScript, `backend/core/src/contracts`). Un módulo **provee** con
  `ctx.proveer('Nombre', impl)` en `registerModule` y **consume** con `ctx.contrato('Nombre')`.
  Todos los métodos reciben la transacción (`tx`) del que llama, así una operación que cruza
  módulos es atómica y queda auditada con el usuario de la petición.

`module.yaml` declara ambos grupos: `provides: {app: [...], backend: [...]}` y
`requires: {app: [...], backend: [...]}`. El build tool falla si un contrato requerido (de
cualquiera de los dos grupos) no tiene proveedor en el yaml del cliente. `crear-cliente`/
`actualizar-cliente` y el arranque de la API repiten la validación del grupo backend. En runtime,
un módulo no puede proveer ni consumir un contrato que no declaró.

Cada contrato tiene una **batería de pruebas reutilizable**: las de app en
`package:cobro_core/testing.dart` y las de backend en `backend/core/src/contracts/testing/`
(vitest). El mock y el módulo real pasan exactamente la misma batería.

**Dueño de los datos:** cada dato tiene un solo módulo dueño, que es el único que escribe sus
tablas. Los demás lo leen o lo cambian a través de su contrato. El estado de una solicitud vive en
`solicitud`: `revision` decide a través de `SolicitudesContract`, así `solicitud` no depende de
`revision`.

| Contrato | Grupo | Provee | Consume | Batería |
|---|---|---|---|---|
| `ClientesContract` | app | `clientes` (hoy `clientes_mock`) | `revision` (hoy `revision_mock`), `solicitud` | `bateriaClientesContract` |
| `RevisionContract` | app | `revision` (hoy `revision_mock`) | — (ver nota) | `bateriaRevisionContract` |
| `ClientesBackendContract` | backend | `clientes` (hoy `clientes_mock`) | `solicitud` | `bateriaClientesBackend` |
| `SolicitudesContract` | backend | `solicitud` | `revision` (hoy `revision_mock`) | `bateriaSolicitudes` |

---

## ClientesContract

```dart
abstract class ClientesContract {
  Future<Cliente?> buscarPorCedula(String cedula);
  Future<List<Cliente>> buscar(String texto, {int limite = 20});
  Future<EstadoFiador> evaluarFiador(String clienteId);
}
```

| Método | Comportamiento |
|---|---|
| `buscarPorCedula(cedula)` | Devuelve el `Cliente` (`id`, `cedula`, `nombre`). Devuelve `null` si no existe o si la cédula viene vacía. Determinista. |
| `buscar(texto, limite)` | Búsqueda para elegir fiador. Con solo dígitos (se ignoran espacios, puntos y guiones): clientes cuya cédula empieza por ellos. Si no: clientes en cuyo nombre cada palabra del texto es prefijo de alguna palabra (sin distinguir tildes ni mayúsculas). Texto vacío: cualquier cliente. A lo sumo `limite` resultados. |
| `evaluarFiador(clienteId)` | Devuelve `EstadoFiador(enMora, fiaduriasActivas, apto)`. `apto` es `!enMora && fiaduriasActivas < máximo`. Lanza `ClienteNoEncontrado` si el id no existe. |

**Batería:** `bateriaClientesContract(crear, FixturesClientes(...))`. Los fixtures dicen qué cédulas usar para el cliente normal, el cliente en mora, el cliente con el máximo de fiadurías y uno inexistente, y cuál es el máximo.

Datos del mock (`modules_mock/clientes_mock/lib/src/datos_prueba.dart`, ficticios):

| Cédula | Caso | En mora | Fiadurías | Apto |
|---|---|---|---|---|
| 1000000001 | normal | no | 1 | sí |
| 1000000002 | en mora | sí | 0 | no |
| 1000000003 | máximo de fiadurías (3) | no | 3 | no |

## RevisionContract

```dart
abstract class RevisionContract {
  Future<void> recibirSolicitud(String solicitudId);
  Stream<DecisionRevision> decisiones(String solicitudId);
}
sealed class DecisionRevision {}
final class Aprobada extends DecisionRevision { final int montoAprobado; }
final class Rechazada extends DecisionRevision { final String motivo; }
final class Devuelta extends DecisionRevision { final String motivo; }
```

| Método | Comportamiento |
|---|---|
| `recibirSolicitud(id)` | Entrega la solicitud a revisión. Es idempotente. |
| `decisiones(id)` | Emite las decisiones en orden, solo las de esa solicitud. Si la solicitud no fue recibida, emite el error `SolicitudNoEncontrada`. Una `Devuelta` puede seguirse de otra decisión. |

`montoAprobado` es un entero en la unidad mínima de la moneda del país.

**Batería:** `bateriaRevisionContract(() async => SujetoRevision(impl, decidir))`. `decidir` es como el arnés produce una decisión. En el mock es `RevisionMock.simular`; en el módulo real será el registro de la decisión de un analista.

> **Nota (Fase 1):** hoy no tiene consumidores. Con ADR-015 la decisión se registra en el backend a
> través de `SolicitudesContract` y le llega al creador por `/sync/pull`, así que `solicitud` no
> consume `RevisionContract`. No se borra: se re-evalúa en la fase de Revisión.

## ClientesBackendContract (backend)

```ts
interface ClientesBackendContract {
  buscarPorCedula(tx: Tx, cedula: string): Promise<Cliente | null>;
  evaluarFiador(tx: Tx, clienteId: string): Promise<EstadoFiador>; // ClienteNoEncontrado
}
interface EstadoFiador { enMora; fiaduriasActivas; maximoFiadurias; apto; motivo: string | null }
```

Mismo comportamiento que `ClientesContract`. Además, `motivo` explica por qué un fiador no es apto
(texto para mostrar, sin datos sensibles). El mock (`modules_mock/clientes_mock/backend`) usa las
mismas cédulas que el de la app.

**Batería:** `bateriaClientesBackend(nombre, crear, fixtures)`.

## SolicitudesContract (backend)

```ts
interface SolicitudesContract {
  listar(tx, { estados, desde?, limite }): Promise<ResumenSolicitud[]>;
  obtener(tx, id): Promise<DetalleSolicitud>;           // SolicitudNoEncontrada
  tomarParaRevision(tx, id): Promise<void>;             // enviada → en_revision, idempotente
  registrarDecision(tx, id, d: Decision): Promise<void>; // valida transición, monto y motivo
}
type Decision =
  | { tipo: 'aprobada'; montoAprobado: bigint } // 0 < montoAprobado ≤ montoSolicitado
  | { tipo: 'rechazada'; motivo: string }
  | { tipo: 'devuelta'; motivo: string };
```

| Situación | Error |
|---|---|
| El id no existe | `SolicitudNoEncontrada` (404) |
| Transición no permitida (p. ej. decidir sin pasar por `en_revision`, o cambiar una decisión final) | `TransicionInvalida` (409) |
| Monto aprobado ≤ 0 o mayor que el solicitado; motivo vacío o de más de 500 caracteres | `DecisionInvalida` (400) |

Estados: `enviada → en_revision → aprobada | rechazada | devuelta`, y `devuelta → enviada` (la
corrige el creador). Cada transición deja un evento con sus valores (monto, motivo, actor).
`DetalleSolicitud` trae la cédula, la fecha de nacimiento y los teléfonos descifrados: quien los
muestre por la API exige permiso y audita la lectura. `telefonos` es la lista `{tipo, numero}` en
orden (E.164; tipo `movil | casa | trabajo | referencia | otro`, ADR-027); `telefono` es el
principal (el primero), `null` solo en solicitudes previas a ADR-018.
`DetalleSolicitud.tipoIdentificacion` es `'cedula' | 'dimex'` (ADR-019; las filas previas quedan
en `'cedula'`).

**Batería:** `bateriaSolicitudes(nombre, crear)`. El arnés sabe crear una solicitud `enviada`.

**Mock consumidor:** `revision_mock` expone `POST /m/revision/simular` (permiso
`revision.decidir`, solo si `COBRO_ENTORNO != produccion`) con
`{solicitud_id, decision: aprobada|rechazada|devuelta, monto_aprobado?, motivo?}`.
`monto_aprobado` va como texto de dígitos para no perder precisión.

---

## Cómo agregar un contrato

**App:**

1. Crea `packages/core/lib/src/contracts/<nombre>_contract.dart` con la clase abstracta, sus modelos inmutables y sus excepciones. Expórtalo en `cobro_core.dart`.
2. Escribe su batería en `packages/core/lib/src/testing/bateria_<nombre>.dart` y expórtala en `testing.dart`.
3. Agrega su fila a la tabla de este documento.
4. El módulo que lo provee lo declara en `provides.app` (en `module.yaml`) y en la clase. Quien lo consume, en `requires.app`.

**Backend:**

1. Crea `backend/core/src/contracts/<nombre>.ts` con la interfaz (métodos con `tx`), sus tipos y sus errores (subclases de `ErrorContrato`).
2. Agrégalo a `ContratosBackend` en `contracts/index.ts`.
3. Escribe su batería en `contracts/testing/bateria_<nombre>.ts`.
4. Declara el contrato en `provides.backend` / `requires.backend` del `module.yaml` y agrega su fila a la tabla.

Los backends de módulos que viven fuera de `backend/` (p. ej. `modules_mock/<m>/backend`) importan solo `backend/core/src/sdk.ts`. Desde ahí no se resuelven los paquetes de npm.
