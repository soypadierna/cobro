# Módulo: `<id>`

> Copia este archivo como `docs/modules/<id>.md` y complétalo antes de escribir código.

## 1. Propósito

Qué problema resuelve y para qué roles. Qué queda **fuera** del alcance.

## 2. Manifiesto

```yaml
# modules/<paquete>/module.yaml
id: <id>
version: 0.1.0
entry: <Clase>Module          # clase que implementa AppModule
depends: []                   # ids de módulos
provides:                     # contratos que implementa (ADR-015)
  app: []                     # Dart (ej. ClientesContract)
  backend: []                 # TypeScript (ej. SolicitudesContract)
requires:                     # contratos que consume
  app: []
  backend: []
permissions:                  # siempre con el prefijo "<id>."
  - <id>.ver
default_roles:                # opcional: permisos de otros roles además de jefe
  analista: [<id>.ver]
offline: false                # true: participa en /sync
```

## 3. Permisos

| Permiso | Qué permite | Roles por defecto |
|---|---|---|
| `<id>.ver` | | jefe |

La API verifica cada permiso en cada endpoint (`ctx.requierePermiso`). La UI solo oculta.

## 4. Contratos

- **Provee:** contrato, métodos, errores. Agrégalo a `docs/CONTRACTS.md`.
- **Consume:** contratos y para qué.
- **Batería:** el módulo pasa la batería de cada contrato que provee.

## 5. Datos

### Backend (`backend/modules/<id>/migrations/NNN_<nombre>.sql`)

| Tabla | Columnas clave | Sensible | Notas |
|---|---|---|---|

Reglas:
- Toda tabla de negocio tiene `ultima_interaccion timestamptz NOT NULL DEFAULT now()`.
- Toda tabla de negocio se registra con `SELECT cobro_registrar_tabla('<tabla>', ARRAY[...columnas_ruidosas]);` (auditoría + retención).
- Las migraciones son inmutables una vez aplicadas: los cambios van en una migración nueva.

### App (local, cifrada)

Qué guarda offline. Si `offline: true`: entidades, operaciones del outbox y manejo de conflictos (el servidor gana).

## 6. Endpoints (`/m/<id>/...`)

| Método | Ruta | Permiso | Cuerpo (zod) | Respuesta |
|---|---|---|---|---|

Nada sensible en la URL ni en el query string. Las lecturas sensibles llaman a `ctx.auditarLectura`.

## 7. UI

- Rutas (`routes()`) y entradas de menú (`menuEntries()`), con su permiso.
- Textos en `lib/src/textos.dart`.
- Solo tokens de `context.tokens` (colores, espacios, radios, tipografía, medidas).

## 8. Seguridad y privacidad

Datos sensibles, quién los ve, qué se audita y retención.

## 9. Pruebas

- [ ] Batería de cada contrato provisto.
- [ ] `module.yaml` coincide con la clase (`ManifiestoModulo.diferenciasCon`).
- [ ] Endpoints: permisos (403), aislamiento entre clientes y auditoría.
- [ ] Widgets principales.

## 10. Checklist de entrega

- [ ] Solo importa `cobro_core` (y paquetes de terceros permitidos).
- [ ] Borrar la carpeta y su línea del yaml del cliente, y regenerar, deja la app compilando.
- [ ] `flutter analyze`, `flutter test` y `tsc` en verde.
- [ ] Docs actualizados (`CONTRACTS.md` y este archivo).
