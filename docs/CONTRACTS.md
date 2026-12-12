# Contratos entre módulos

Los módulos nunca se importan entre sí: se comunican por los contratos de
`packages/core/lib/src/contracts`. Un módulo **provee** un contrato registrando su
implementación en `register(ctx)` (`ctx.registrar<T>(impl)`). Un módulo **consume** un
contrato con `ref.read(registroModulosProvider).contrato<T>()`.

El build tool falla si un contrato requerido no tiene proveedor en el yaml del cliente.

Cada contrato tiene una **batería de pruebas reutilizable** en `package:cobro_core/testing.dart`.
El mock y el módulo real pasan exactamente la misma batería.

| Contrato | Provee | Consume | Batería |
|---|---|---|---|
| `ClientesContract` | `clientes` (hoy `clientes_mock`) | `revision` (hoy `revision_mock`) | `bateriaClientesContract` |
| `RevisionContract` | `revision` (hoy `revision_mock`) | — (lo consumirá `solicitud`) | `bateriaRevisionContract` |

---

## ClientesContract

```dart
abstract class ClientesContract {
  Future<Cliente?> buscarPorCedula(String cedula);
  Future<EstadoFiador> evaluarFiador(String clienteId);
}
```

| Método | Comportamiento |
|---|---|
| `buscarPorCedula(cedula)` | Devuelve el `Cliente` (`id`, `cedula`, `nombre`). Devuelve `null` si no existe o si la cédula viene vacía. Determinista. |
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

---

## Cómo agregar un contrato

1. Crea `packages/core/lib/src/contracts/<nombre>_contract.dart` con la clase abstracta, sus modelos inmutables y sus excepciones. Expórtalo en `cobro_core.dart`.
2. Escribe su batería en `packages/core/lib/src/testing/bateria_<nombre>.dart` y expórtala en `testing.dart`.
3. Agrega su fila a la tabla de este documento.
4. El módulo que lo provee lo declara en `provides` (en `module.yaml` y en la clase). Quien lo consume, en `requires`.
