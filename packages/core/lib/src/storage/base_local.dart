import 'package:drift/drift.dart';

part 'base_local.g.dart';

/// Operaciones pendientes de enviar al servidor (/sync/push).
class Outbox extends Table {
  /// UUIDv7 generado en el cliente: idempotente en el servidor.
  TextColumn get id => text()();
  TextColumn get modulo => text()();
  TextColumn get entidad => text()();
  TextColumn get entidadId => text()();

  /// 'upsert' | 'delete'
  TextColumn get operacion => text()();
  IntColumn get versionBase => integer().nullable()();

  /// JSON de los datos (nunca se registra en logs).
  TextColumn get datos => text().nullable()();
  DateTimeColumn get creado => dateTime()();

  /// 'pendiente' | 'rechazada'
  TextColumn get estado => text().withDefault(const Constant('pendiente'))();
  TextColumn get motivo => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Copia local de las entidades sincronizadas (la versión del servidor manda).
class EntidadesSync extends Table {
  TextColumn get modulo => text()();
  TextColumn get entidad => text()();
  TextColumn get entidadId => text()();
  IntColumn get version => integer()();
  TextColumn get datos => text().nullable()();
  BoolColumn get eliminado => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {modulo, entidad, entidadId};
}

/// Pares clave-valor internos (ej. cursor de sync).
class Ajustes extends Table {
  TextColumn get clave => text()();
  TextColumn get valor => text()();

  @override
  Set<Column<Object>> get primaryKey => {clave};
}

/// Base local cifrada (SQLCipher). Se abre siempre a través de [BovedaLocal].
@DriftDatabase(tables: [Outbox, EntidadesSync, Ajustes])
class BaseLocal extends _$BaseLocal {
  BaseLocal(super.e);

  @override
  int get schemaVersion => 1;

  Future<String?> ajuste(String clave) async =>
      (await (select(ajustes)..where((a) => a.clave.equals(clave))).getSingleOrNull())?.valor;

  Future<void> guardarAjuste(String clave, String valor) =>
      into(ajustes).insertOnConflictUpdate(AjustesCompanion.insert(clave: clave, valor: valor));
}
