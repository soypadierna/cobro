// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'base_local.dart';

// ignore_for_file: type=lint
class $OutboxTable extends Outbox with TableInfo<$OutboxTable, OutboxData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _moduloMeta = const VerificationMeta('modulo');
  @override
  late final GeneratedColumn<String> modulo = GeneratedColumn<String>(
    'modulo',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entidadMeta = const VerificationMeta(
    'entidad',
  );
  @override
  late final GeneratedColumn<String> entidad = GeneratedColumn<String>(
    'entidad',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entidadIdMeta = const VerificationMeta(
    'entidadId',
  );
  @override
  late final GeneratedColumn<String> entidadId = GeneratedColumn<String>(
    'entidad_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _operacionMeta = const VerificationMeta(
    'operacion',
  );
  @override
  late final GeneratedColumn<String> operacion = GeneratedColumn<String>(
    'operacion',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _versionBaseMeta = const VerificationMeta(
    'versionBase',
  );
  @override
  late final GeneratedColumn<int> versionBase = GeneratedColumn<int>(
    'version_base',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _datosMeta = const VerificationMeta('datos');
  @override
  late final GeneratedColumn<String> datos = GeneratedColumn<String>(
    'datos',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _creadoMeta = const VerificationMeta('creado');
  @override
  late final GeneratedColumn<DateTime> creado = GeneratedColumn<DateTime>(
    'creado',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _estadoMeta = const VerificationMeta('estado');
  @override
  late final GeneratedColumn<String> estado = GeneratedColumn<String>(
    'estado',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pendiente'),
  );
  static const VerificationMeta _motivoMeta = const VerificationMeta('motivo');
  @override
  late final GeneratedColumn<String> motivo = GeneratedColumn<String>(
    'motivo',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    modulo,
    entidad,
    entidadId,
    operacion,
    versionBase,
    datos,
    creado,
    estado,
    motivo,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<OutboxData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('modulo')) {
      context.handle(
        _moduloMeta,
        modulo.isAcceptableOrUnknown(data['modulo']!, _moduloMeta),
      );
    } else if (isInserting) {
      context.missing(_moduloMeta);
    }
    if (data.containsKey('entidad')) {
      context.handle(
        _entidadMeta,
        entidad.isAcceptableOrUnknown(data['entidad']!, _entidadMeta),
      );
    } else if (isInserting) {
      context.missing(_entidadMeta);
    }
    if (data.containsKey('entidad_id')) {
      context.handle(
        _entidadIdMeta,
        entidadId.isAcceptableOrUnknown(data['entidad_id']!, _entidadIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entidadIdMeta);
    }
    if (data.containsKey('operacion')) {
      context.handle(
        _operacionMeta,
        operacion.isAcceptableOrUnknown(data['operacion']!, _operacionMeta),
      );
    } else if (isInserting) {
      context.missing(_operacionMeta);
    }
    if (data.containsKey('version_base')) {
      context.handle(
        _versionBaseMeta,
        versionBase.isAcceptableOrUnknown(
          data['version_base']!,
          _versionBaseMeta,
        ),
      );
    }
    if (data.containsKey('datos')) {
      context.handle(
        _datosMeta,
        datos.isAcceptableOrUnknown(data['datos']!, _datosMeta),
      );
    }
    if (data.containsKey('creado')) {
      context.handle(
        _creadoMeta,
        creado.isAcceptableOrUnknown(data['creado']!, _creadoMeta),
      );
    } else if (isInserting) {
      context.missing(_creadoMeta);
    }
    if (data.containsKey('estado')) {
      context.handle(
        _estadoMeta,
        estado.isAcceptableOrUnknown(data['estado']!, _estadoMeta),
      );
    }
    if (data.containsKey('motivo')) {
      context.handle(
        _motivoMeta,
        motivo.isAcceptableOrUnknown(data['motivo']!, _motivoMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  OutboxData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OutboxData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      modulo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}modulo'],
      )!,
      entidad: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entidad'],
      )!,
      entidadId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entidad_id'],
      )!,
      operacion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operacion'],
      )!,
      versionBase: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version_base'],
      ),
      datos: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}datos'],
      ),
      creado: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}creado'],
      )!,
      estado: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}estado'],
      )!,
      motivo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}motivo'],
      ),
    );
  }

  @override
  $OutboxTable createAlias(String alias) {
    return $OutboxTable(attachedDatabase, alias);
  }
}

class OutboxData extends DataClass implements Insertable<OutboxData> {
  /// UUIDv7 generado en el cliente: idempotente en el servidor.
  final String id;
  final String modulo;
  final String entidad;
  final String entidadId;

  /// 'upsert' | 'delete'
  final String operacion;
  final int? versionBase;

  /// JSON de los datos (nunca se registra en logs).
  final String? datos;
  final DateTime creado;

  /// 'pendiente' | 'rechazada'
  final String estado;
  final String? motivo;
  const OutboxData({
    required this.id,
    required this.modulo,
    required this.entidad,
    required this.entidadId,
    required this.operacion,
    this.versionBase,
    this.datos,
    required this.creado,
    required this.estado,
    this.motivo,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['modulo'] = Variable<String>(modulo);
    map['entidad'] = Variable<String>(entidad);
    map['entidad_id'] = Variable<String>(entidadId);
    map['operacion'] = Variable<String>(operacion);
    if (!nullToAbsent || versionBase != null) {
      map['version_base'] = Variable<int>(versionBase);
    }
    if (!nullToAbsent || datos != null) {
      map['datos'] = Variable<String>(datos);
    }
    map['creado'] = Variable<DateTime>(creado);
    map['estado'] = Variable<String>(estado);
    if (!nullToAbsent || motivo != null) {
      map['motivo'] = Variable<String>(motivo);
    }
    return map;
  }

  OutboxCompanion toCompanion(bool nullToAbsent) {
    return OutboxCompanion(
      id: Value(id),
      modulo: Value(modulo),
      entidad: Value(entidad),
      entidadId: Value(entidadId),
      operacion: Value(operacion),
      versionBase: versionBase == null && nullToAbsent
          ? const Value.absent()
          : Value(versionBase),
      datos: datos == null && nullToAbsent
          ? const Value.absent()
          : Value(datos),
      creado: Value(creado),
      estado: Value(estado),
      motivo: motivo == null && nullToAbsent
          ? const Value.absent()
          : Value(motivo),
    );
  }

  factory OutboxData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OutboxData(
      id: serializer.fromJson<String>(json['id']),
      modulo: serializer.fromJson<String>(json['modulo']),
      entidad: serializer.fromJson<String>(json['entidad']),
      entidadId: serializer.fromJson<String>(json['entidadId']),
      operacion: serializer.fromJson<String>(json['operacion']),
      versionBase: serializer.fromJson<int?>(json['versionBase']),
      datos: serializer.fromJson<String?>(json['datos']),
      creado: serializer.fromJson<DateTime>(json['creado']),
      estado: serializer.fromJson<String>(json['estado']),
      motivo: serializer.fromJson<String?>(json['motivo']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'modulo': serializer.toJson<String>(modulo),
      'entidad': serializer.toJson<String>(entidad),
      'entidadId': serializer.toJson<String>(entidadId),
      'operacion': serializer.toJson<String>(operacion),
      'versionBase': serializer.toJson<int?>(versionBase),
      'datos': serializer.toJson<String?>(datos),
      'creado': serializer.toJson<DateTime>(creado),
      'estado': serializer.toJson<String>(estado),
      'motivo': serializer.toJson<String?>(motivo),
    };
  }

  OutboxData copyWith({
    String? id,
    String? modulo,
    String? entidad,
    String? entidadId,
    String? operacion,
    Value<int?> versionBase = const Value.absent(),
    Value<String?> datos = const Value.absent(),
    DateTime? creado,
    String? estado,
    Value<String?> motivo = const Value.absent(),
  }) => OutboxData(
    id: id ?? this.id,
    modulo: modulo ?? this.modulo,
    entidad: entidad ?? this.entidad,
    entidadId: entidadId ?? this.entidadId,
    operacion: operacion ?? this.operacion,
    versionBase: versionBase.present ? versionBase.value : this.versionBase,
    datos: datos.present ? datos.value : this.datos,
    creado: creado ?? this.creado,
    estado: estado ?? this.estado,
    motivo: motivo.present ? motivo.value : this.motivo,
  );
  OutboxData copyWithCompanion(OutboxCompanion data) {
    return OutboxData(
      id: data.id.present ? data.id.value : this.id,
      modulo: data.modulo.present ? data.modulo.value : this.modulo,
      entidad: data.entidad.present ? data.entidad.value : this.entidad,
      entidadId: data.entidadId.present ? data.entidadId.value : this.entidadId,
      operacion: data.operacion.present ? data.operacion.value : this.operacion,
      versionBase: data.versionBase.present
          ? data.versionBase.value
          : this.versionBase,
      datos: data.datos.present ? data.datos.value : this.datos,
      creado: data.creado.present ? data.creado.value : this.creado,
      estado: data.estado.present ? data.estado.value : this.estado,
      motivo: data.motivo.present ? data.motivo.value : this.motivo,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OutboxData(')
          ..write('id: $id, ')
          ..write('modulo: $modulo, ')
          ..write('entidad: $entidad, ')
          ..write('entidadId: $entidadId, ')
          ..write('operacion: $operacion, ')
          ..write('versionBase: $versionBase, ')
          ..write('datos: $datos, ')
          ..write('creado: $creado, ')
          ..write('estado: $estado, ')
          ..write('motivo: $motivo')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    modulo,
    entidad,
    entidadId,
    operacion,
    versionBase,
    datos,
    creado,
    estado,
    motivo,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OutboxData &&
          other.id == this.id &&
          other.modulo == this.modulo &&
          other.entidad == this.entidad &&
          other.entidadId == this.entidadId &&
          other.operacion == this.operacion &&
          other.versionBase == this.versionBase &&
          other.datos == this.datos &&
          other.creado == this.creado &&
          other.estado == this.estado &&
          other.motivo == this.motivo);
}

class OutboxCompanion extends UpdateCompanion<OutboxData> {
  final Value<String> id;
  final Value<String> modulo;
  final Value<String> entidad;
  final Value<String> entidadId;
  final Value<String> operacion;
  final Value<int?> versionBase;
  final Value<String?> datos;
  final Value<DateTime> creado;
  final Value<String> estado;
  final Value<String?> motivo;
  final Value<int> rowid;
  const OutboxCompanion({
    this.id = const Value.absent(),
    this.modulo = const Value.absent(),
    this.entidad = const Value.absent(),
    this.entidadId = const Value.absent(),
    this.operacion = const Value.absent(),
    this.versionBase = const Value.absent(),
    this.datos = const Value.absent(),
    this.creado = const Value.absent(),
    this.estado = const Value.absent(),
    this.motivo = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  OutboxCompanion.insert({
    required String id,
    required String modulo,
    required String entidad,
    required String entidadId,
    required String operacion,
    this.versionBase = const Value.absent(),
    this.datos = const Value.absent(),
    required DateTime creado,
    this.estado = const Value.absent(),
    this.motivo = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       modulo = Value(modulo),
       entidad = Value(entidad),
       entidadId = Value(entidadId),
       operacion = Value(operacion),
       creado = Value(creado);
  static Insertable<OutboxData> custom({
    Expression<String>? id,
    Expression<String>? modulo,
    Expression<String>? entidad,
    Expression<String>? entidadId,
    Expression<String>? operacion,
    Expression<int>? versionBase,
    Expression<String>? datos,
    Expression<DateTime>? creado,
    Expression<String>? estado,
    Expression<String>? motivo,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (modulo != null) 'modulo': modulo,
      if (entidad != null) 'entidad': entidad,
      if (entidadId != null) 'entidad_id': entidadId,
      if (operacion != null) 'operacion': operacion,
      if (versionBase != null) 'version_base': versionBase,
      if (datos != null) 'datos': datos,
      if (creado != null) 'creado': creado,
      if (estado != null) 'estado': estado,
      if (motivo != null) 'motivo': motivo,
      if (rowid != null) 'rowid': rowid,
    });
  }

  OutboxCompanion copyWith({
    Value<String>? id,
    Value<String>? modulo,
    Value<String>? entidad,
    Value<String>? entidadId,
    Value<String>? operacion,
    Value<int?>? versionBase,
    Value<String?>? datos,
    Value<DateTime>? creado,
    Value<String>? estado,
    Value<String?>? motivo,
    Value<int>? rowid,
  }) {
    return OutboxCompanion(
      id: id ?? this.id,
      modulo: modulo ?? this.modulo,
      entidad: entidad ?? this.entidad,
      entidadId: entidadId ?? this.entidadId,
      operacion: operacion ?? this.operacion,
      versionBase: versionBase ?? this.versionBase,
      datos: datos ?? this.datos,
      creado: creado ?? this.creado,
      estado: estado ?? this.estado,
      motivo: motivo ?? this.motivo,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (modulo.present) {
      map['modulo'] = Variable<String>(modulo.value);
    }
    if (entidad.present) {
      map['entidad'] = Variable<String>(entidad.value);
    }
    if (entidadId.present) {
      map['entidad_id'] = Variable<String>(entidadId.value);
    }
    if (operacion.present) {
      map['operacion'] = Variable<String>(operacion.value);
    }
    if (versionBase.present) {
      map['version_base'] = Variable<int>(versionBase.value);
    }
    if (datos.present) {
      map['datos'] = Variable<String>(datos.value);
    }
    if (creado.present) {
      map['creado'] = Variable<DateTime>(creado.value);
    }
    if (estado.present) {
      map['estado'] = Variable<String>(estado.value);
    }
    if (motivo.present) {
      map['motivo'] = Variable<String>(motivo.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OutboxCompanion(')
          ..write('id: $id, ')
          ..write('modulo: $modulo, ')
          ..write('entidad: $entidad, ')
          ..write('entidadId: $entidadId, ')
          ..write('operacion: $operacion, ')
          ..write('versionBase: $versionBase, ')
          ..write('datos: $datos, ')
          ..write('creado: $creado, ')
          ..write('estado: $estado, ')
          ..write('motivo: $motivo, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $EntidadesSyncTable extends EntidadesSync
    with TableInfo<$EntidadesSyncTable, EntidadesSyncData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $EntidadesSyncTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _moduloMeta = const VerificationMeta('modulo');
  @override
  late final GeneratedColumn<String> modulo = GeneratedColumn<String>(
    'modulo',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entidadMeta = const VerificationMeta(
    'entidad',
  );
  @override
  late final GeneratedColumn<String> entidad = GeneratedColumn<String>(
    'entidad',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entidadIdMeta = const VerificationMeta(
    'entidadId',
  );
  @override
  late final GeneratedColumn<String> entidadId = GeneratedColumn<String>(
    'entidad_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _datosMeta = const VerificationMeta('datos');
  @override
  late final GeneratedColumn<String> datos = GeneratedColumn<String>(
    'datos',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _eliminadoMeta = const VerificationMeta(
    'eliminado',
  );
  @override
  late final GeneratedColumn<bool> eliminado = GeneratedColumn<bool>(
    'eliminado',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("eliminado" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    modulo,
    entidad,
    entidadId,
    version,
    datos,
    eliminado,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'entidades_sync';
  @override
  VerificationContext validateIntegrity(
    Insertable<EntidadesSyncData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('modulo')) {
      context.handle(
        _moduloMeta,
        modulo.isAcceptableOrUnknown(data['modulo']!, _moduloMeta),
      );
    } else if (isInserting) {
      context.missing(_moduloMeta);
    }
    if (data.containsKey('entidad')) {
      context.handle(
        _entidadMeta,
        entidad.isAcceptableOrUnknown(data['entidad']!, _entidadMeta),
      );
    } else if (isInserting) {
      context.missing(_entidadMeta);
    }
    if (data.containsKey('entidad_id')) {
      context.handle(
        _entidadIdMeta,
        entidadId.isAcceptableOrUnknown(data['entidad_id']!, _entidadIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entidadIdMeta);
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    } else if (isInserting) {
      context.missing(_versionMeta);
    }
    if (data.containsKey('datos')) {
      context.handle(
        _datosMeta,
        datos.isAcceptableOrUnknown(data['datos']!, _datosMeta),
      );
    }
    if (data.containsKey('eliminado')) {
      context.handle(
        _eliminadoMeta,
        eliminado.isAcceptableOrUnknown(data['eliminado']!, _eliminadoMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {modulo, entidad, entidadId};
  @override
  EntidadesSyncData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EntidadesSyncData(
      modulo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}modulo'],
      )!,
      entidad: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entidad'],
      )!,
      entidadId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entidad_id'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
      datos: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}datos'],
      ),
      eliminado: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}eliminado'],
      )!,
    );
  }

  @override
  $EntidadesSyncTable createAlias(String alias) {
    return $EntidadesSyncTable(attachedDatabase, alias);
  }
}

class EntidadesSyncData extends DataClass
    implements Insertable<EntidadesSyncData> {
  final String modulo;
  final String entidad;
  final String entidadId;
  final int version;
  final String? datos;
  final bool eliminado;
  const EntidadesSyncData({
    required this.modulo,
    required this.entidad,
    required this.entidadId,
    required this.version,
    this.datos,
    required this.eliminado,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['modulo'] = Variable<String>(modulo);
    map['entidad'] = Variable<String>(entidad);
    map['entidad_id'] = Variable<String>(entidadId);
    map['version'] = Variable<int>(version);
    if (!nullToAbsent || datos != null) {
      map['datos'] = Variable<String>(datos);
    }
    map['eliminado'] = Variable<bool>(eliminado);
    return map;
  }

  EntidadesSyncCompanion toCompanion(bool nullToAbsent) {
    return EntidadesSyncCompanion(
      modulo: Value(modulo),
      entidad: Value(entidad),
      entidadId: Value(entidadId),
      version: Value(version),
      datos: datos == null && nullToAbsent
          ? const Value.absent()
          : Value(datos),
      eliminado: Value(eliminado),
    );
  }

  factory EntidadesSyncData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EntidadesSyncData(
      modulo: serializer.fromJson<String>(json['modulo']),
      entidad: serializer.fromJson<String>(json['entidad']),
      entidadId: serializer.fromJson<String>(json['entidadId']),
      version: serializer.fromJson<int>(json['version']),
      datos: serializer.fromJson<String?>(json['datos']),
      eliminado: serializer.fromJson<bool>(json['eliminado']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'modulo': serializer.toJson<String>(modulo),
      'entidad': serializer.toJson<String>(entidad),
      'entidadId': serializer.toJson<String>(entidadId),
      'version': serializer.toJson<int>(version),
      'datos': serializer.toJson<String?>(datos),
      'eliminado': serializer.toJson<bool>(eliminado),
    };
  }

  EntidadesSyncData copyWith({
    String? modulo,
    String? entidad,
    String? entidadId,
    int? version,
    Value<String?> datos = const Value.absent(),
    bool? eliminado,
  }) => EntidadesSyncData(
    modulo: modulo ?? this.modulo,
    entidad: entidad ?? this.entidad,
    entidadId: entidadId ?? this.entidadId,
    version: version ?? this.version,
    datos: datos.present ? datos.value : this.datos,
    eliminado: eliminado ?? this.eliminado,
  );
  EntidadesSyncData copyWithCompanion(EntidadesSyncCompanion data) {
    return EntidadesSyncData(
      modulo: data.modulo.present ? data.modulo.value : this.modulo,
      entidad: data.entidad.present ? data.entidad.value : this.entidad,
      entidadId: data.entidadId.present ? data.entidadId.value : this.entidadId,
      version: data.version.present ? data.version.value : this.version,
      datos: data.datos.present ? data.datos.value : this.datos,
      eliminado: data.eliminado.present ? data.eliminado.value : this.eliminado,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EntidadesSyncData(')
          ..write('modulo: $modulo, ')
          ..write('entidad: $entidad, ')
          ..write('entidadId: $entidadId, ')
          ..write('version: $version, ')
          ..write('datos: $datos, ')
          ..write('eliminado: $eliminado')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(modulo, entidad, entidadId, version, datos, eliminado);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EntidadesSyncData &&
          other.modulo == this.modulo &&
          other.entidad == this.entidad &&
          other.entidadId == this.entidadId &&
          other.version == this.version &&
          other.datos == this.datos &&
          other.eliminado == this.eliminado);
}

class EntidadesSyncCompanion extends UpdateCompanion<EntidadesSyncData> {
  final Value<String> modulo;
  final Value<String> entidad;
  final Value<String> entidadId;
  final Value<int> version;
  final Value<String?> datos;
  final Value<bool> eliminado;
  final Value<int> rowid;
  const EntidadesSyncCompanion({
    this.modulo = const Value.absent(),
    this.entidad = const Value.absent(),
    this.entidadId = const Value.absent(),
    this.version = const Value.absent(),
    this.datos = const Value.absent(),
    this.eliminado = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  EntidadesSyncCompanion.insert({
    required String modulo,
    required String entidad,
    required String entidadId,
    required int version,
    this.datos = const Value.absent(),
    this.eliminado = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : modulo = Value(modulo),
       entidad = Value(entidad),
       entidadId = Value(entidadId),
       version = Value(version);
  static Insertable<EntidadesSyncData> custom({
    Expression<String>? modulo,
    Expression<String>? entidad,
    Expression<String>? entidadId,
    Expression<int>? version,
    Expression<String>? datos,
    Expression<bool>? eliminado,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (modulo != null) 'modulo': modulo,
      if (entidad != null) 'entidad': entidad,
      if (entidadId != null) 'entidad_id': entidadId,
      if (version != null) 'version': version,
      if (datos != null) 'datos': datos,
      if (eliminado != null) 'eliminado': eliminado,
      if (rowid != null) 'rowid': rowid,
    });
  }

  EntidadesSyncCompanion copyWith({
    Value<String>? modulo,
    Value<String>? entidad,
    Value<String>? entidadId,
    Value<int>? version,
    Value<String?>? datos,
    Value<bool>? eliminado,
    Value<int>? rowid,
  }) {
    return EntidadesSyncCompanion(
      modulo: modulo ?? this.modulo,
      entidad: entidad ?? this.entidad,
      entidadId: entidadId ?? this.entidadId,
      version: version ?? this.version,
      datos: datos ?? this.datos,
      eliminado: eliminado ?? this.eliminado,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (modulo.present) {
      map['modulo'] = Variable<String>(modulo.value);
    }
    if (entidad.present) {
      map['entidad'] = Variable<String>(entidad.value);
    }
    if (entidadId.present) {
      map['entidad_id'] = Variable<String>(entidadId.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (datos.present) {
      map['datos'] = Variable<String>(datos.value);
    }
    if (eliminado.present) {
      map['eliminado'] = Variable<bool>(eliminado.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EntidadesSyncCompanion(')
          ..write('modulo: $modulo, ')
          ..write('entidad: $entidad, ')
          ..write('entidadId: $entidadId, ')
          ..write('version: $version, ')
          ..write('datos: $datos, ')
          ..write('eliminado: $eliminado, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AjustesTable extends Ajustes with TableInfo<$AjustesTable, Ajuste> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AjustesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _claveMeta = const VerificationMeta('clave');
  @override
  late final GeneratedColumn<String> clave = GeneratedColumn<String>(
    'clave',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valorMeta = const VerificationMeta('valor');
  @override
  late final GeneratedColumn<String> valor = GeneratedColumn<String>(
    'valor',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [clave, valor];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ajustes';
  @override
  VerificationContext validateIntegrity(
    Insertable<Ajuste> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('clave')) {
      context.handle(
        _claveMeta,
        clave.isAcceptableOrUnknown(data['clave']!, _claveMeta),
      );
    } else if (isInserting) {
      context.missing(_claveMeta);
    }
    if (data.containsKey('valor')) {
      context.handle(
        _valorMeta,
        valor.isAcceptableOrUnknown(data['valor']!, _valorMeta),
      );
    } else if (isInserting) {
      context.missing(_valorMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {clave};
  @override
  Ajuste map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Ajuste(
      clave: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}clave'],
      )!,
      valor: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}valor'],
      )!,
    );
  }

  @override
  $AjustesTable createAlias(String alias) {
    return $AjustesTable(attachedDatabase, alias);
  }
}

class Ajuste extends DataClass implements Insertable<Ajuste> {
  final String clave;
  final String valor;
  const Ajuste({required this.clave, required this.valor});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['clave'] = Variable<String>(clave);
    map['valor'] = Variable<String>(valor);
    return map;
  }

  AjustesCompanion toCompanion(bool nullToAbsent) {
    return AjustesCompanion(clave: Value(clave), valor: Value(valor));
  }

  factory Ajuste.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Ajuste(
      clave: serializer.fromJson<String>(json['clave']),
      valor: serializer.fromJson<String>(json['valor']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'clave': serializer.toJson<String>(clave),
      'valor': serializer.toJson<String>(valor),
    };
  }

  Ajuste copyWith({String? clave, String? valor}) =>
      Ajuste(clave: clave ?? this.clave, valor: valor ?? this.valor);
  Ajuste copyWithCompanion(AjustesCompanion data) {
    return Ajuste(
      clave: data.clave.present ? data.clave.value : this.clave,
      valor: data.valor.present ? data.valor.value : this.valor,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Ajuste(')
          ..write('clave: $clave, ')
          ..write('valor: $valor')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(clave, valor);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Ajuste &&
          other.clave == this.clave &&
          other.valor == this.valor);
}

class AjustesCompanion extends UpdateCompanion<Ajuste> {
  final Value<String> clave;
  final Value<String> valor;
  final Value<int> rowid;
  const AjustesCompanion({
    this.clave = const Value.absent(),
    this.valor = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AjustesCompanion.insert({
    required String clave,
    required String valor,
    this.rowid = const Value.absent(),
  }) : clave = Value(clave),
       valor = Value(valor);
  static Insertable<Ajuste> custom({
    Expression<String>? clave,
    Expression<String>? valor,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (clave != null) 'clave': clave,
      if (valor != null) 'valor': valor,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AjustesCompanion copyWith({
    Value<String>? clave,
    Value<String>? valor,
    Value<int>? rowid,
  }) {
    return AjustesCompanion(
      clave: clave ?? this.clave,
      valor: valor ?? this.valor,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (clave.present) {
      map['clave'] = Variable<String>(clave.value);
    }
    if (valor.present) {
      map['valor'] = Variable<String>(valor.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AjustesCompanion(')
          ..write('clave: $clave, ')
          ..write('valor: $valor, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$BaseLocal extends GeneratedDatabase {
  _$BaseLocal(QueryExecutor e) : super(e);
  $BaseLocalManager get managers => $BaseLocalManager(this);
  late final $OutboxTable outbox = $OutboxTable(this);
  late final $EntidadesSyncTable entidadesSync = $EntidadesSyncTable(this);
  late final $AjustesTable ajustes = $AjustesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    outbox,
    entidadesSync,
    ajustes,
  ];
}

typedef $$OutboxTableCreateCompanionBuilder =
    OutboxCompanion Function({
      required String id,
      required String modulo,
      required String entidad,
      required String entidadId,
      required String operacion,
      Value<int?> versionBase,
      Value<String?> datos,
      required DateTime creado,
      Value<String> estado,
      Value<String?> motivo,
      Value<int> rowid,
    });
typedef $$OutboxTableUpdateCompanionBuilder =
    OutboxCompanion Function({
      Value<String> id,
      Value<String> modulo,
      Value<String> entidad,
      Value<String> entidadId,
      Value<String> operacion,
      Value<int?> versionBase,
      Value<String?> datos,
      Value<DateTime> creado,
      Value<String> estado,
      Value<String?> motivo,
      Value<int> rowid,
    });

class $$OutboxTableFilterComposer extends Composer<_$BaseLocal, $OutboxTable> {
  $$OutboxTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modulo => $composableBuilder(
    column: $table.modulo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entidad => $composableBuilder(
    column: $table.entidad,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entidadId => $composableBuilder(
    column: $table.entidadId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get operacion => $composableBuilder(
    column: $table.operacion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get versionBase => $composableBuilder(
    column: $table.versionBase,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get datos => $composableBuilder(
    column: $table.datos,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get creado => $composableBuilder(
    column: $table.creado,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get estado => $composableBuilder(
    column: $table.estado,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get motivo => $composableBuilder(
    column: $table.motivo,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OutboxTableOrderingComposer
    extends Composer<_$BaseLocal, $OutboxTable> {
  $$OutboxTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modulo => $composableBuilder(
    column: $table.modulo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entidad => $composableBuilder(
    column: $table.entidad,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entidadId => $composableBuilder(
    column: $table.entidadId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get operacion => $composableBuilder(
    column: $table.operacion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get versionBase => $composableBuilder(
    column: $table.versionBase,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get datos => $composableBuilder(
    column: $table.datos,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get creado => $composableBuilder(
    column: $table.creado,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get estado => $composableBuilder(
    column: $table.estado,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get motivo => $composableBuilder(
    column: $table.motivo,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OutboxTableAnnotationComposer
    extends Composer<_$BaseLocal, $OutboxTable> {
  $$OutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get modulo =>
      $composableBuilder(column: $table.modulo, builder: (column) => column);

  GeneratedColumn<String> get entidad =>
      $composableBuilder(column: $table.entidad, builder: (column) => column);

  GeneratedColumn<String> get entidadId =>
      $composableBuilder(column: $table.entidadId, builder: (column) => column);

  GeneratedColumn<String> get operacion =>
      $composableBuilder(column: $table.operacion, builder: (column) => column);

  GeneratedColumn<int> get versionBase => $composableBuilder(
    column: $table.versionBase,
    builder: (column) => column,
  );

  GeneratedColumn<String> get datos =>
      $composableBuilder(column: $table.datos, builder: (column) => column);

  GeneratedColumn<DateTime> get creado =>
      $composableBuilder(column: $table.creado, builder: (column) => column);

  GeneratedColumn<String> get estado =>
      $composableBuilder(column: $table.estado, builder: (column) => column);

  GeneratedColumn<String> get motivo =>
      $composableBuilder(column: $table.motivo, builder: (column) => column);
}

class $$OutboxTableTableManager
    extends
        RootTableManager<
          _$BaseLocal,
          $OutboxTable,
          OutboxData,
          $$OutboxTableFilterComposer,
          $$OutboxTableOrderingComposer,
          $$OutboxTableAnnotationComposer,
          $$OutboxTableCreateCompanionBuilder,
          $$OutboxTableUpdateCompanionBuilder,
          (OutboxData, BaseReferences<_$BaseLocal, $OutboxTable, OutboxData>),
          OutboxData,
          PrefetchHooks Function()
        > {
  $$OutboxTableTableManager(_$BaseLocal db, $OutboxTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$OutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> modulo = const Value.absent(),
                Value<String> entidad = const Value.absent(),
                Value<String> entidadId = const Value.absent(),
                Value<String> operacion = const Value.absent(),
                Value<int?> versionBase = const Value.absent(),
                Value<String?> datos = const Value.absent(),
                Value<DateTime> creado = const Value.absent(),
                Value<String> estado = const Value.absent(),
                Value<String?> motivo = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => OutboxCompanion(
                id: id,
                modulo: modulo,
                entidad: entidad,
                entidadId: entidadId,
                operacion: operacion,
                versionBase: versionBase,
                datos: datos,
                creado: creado,
                estado: estado,
                motivo: motivo,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String modulo,
                required String entidad,
                required String entidadId,
                required String operacion,
                Value<int?> versionBase = const Value.absent(),
                Value<String?> datos = const Value.absent(),
                required DateTime creado,
                Value<String> estado = const Value.absent(),
                Value<String?> motivo = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => OutboxCompanion.insert(
                id: id,
                modulo: modulo,
                entidad: entidad,
                entidadId: entidadId,
                operacion: operacion,
                versionBase: versionBase,
                datos: datos,
                creado: creado,
                estado: estado,
                motivo: motivo,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$OutboxTable, OutboxData>(table),
                  BaseReferences<_$BaseLocal, $OutboxTable, OutboxData>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocal,
      $OutboxTable,
      OutboxData,
      $$OutboxTableFilterComposer,
      $$OutboxTableOrderingComposer,
      $$OutboxTableAnnotationComposer,
      $$OutboxTableCreateCompanionBuilder,
      $$OutboxTableUpdateCompanionBuilder,
      (OutboxData, BaseReferences<_$BaseLocal, $OutboxTable, OutboxData>),
      OutboxData,
      PrefetchHooks Function()
    >;
typedef $$EntidadesSyncTableCreateCompanionBuilder =
    EntidadesSyncCompanion Function({
      required String modulo,
      required String entidad,
      required String entidadId,
      required int version,
      Value<String?> datos,
      Value<bool> eliminado,
      Value<int> rowid,
    });
typedef $$EntidadesSyncTableUpdateCompanionBuilder =
    EntidadesSyncCompanion Function({
      Value<String> modulo,
      Value<String> entidad,
      Value<String> entidadId,
      Value<int> version,
      Value<String?> datos,
      Value<bool> eliminado,
      Value<int> rowid,
    });

class $$EntidadesSyncTableFilterComposer
    extends Composer<_$BaseLocal, $EntidadesSyncTable> {
  $$EntidadesSyncTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get modulo => $composableBuilder(
    column: $table.modulo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entidad => $composableBuilder(
    column: $table.entidad,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entidadId => $composableBuilder(
    column: $table.entidadId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get datos => $composableBuilder(
    column: $table.datos,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get eliminado => $composableBuilder(
    column: $table.eliminado,
    builder: (column) => ColumnFilters(column),
  );
}

class $$EntidadesSyncTableOrderingComposer
    extends Composer<_$BaseLocal, $EntidadesSyncTable> {
  $$EntidadesSyncTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get modulo => $composableBuilder(
    column: $table.modulo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entidad => $composableBuilder(
    column: $table.entidad,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entidadId => $composableBuilder(
    column: $table.entidadId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get datos => $composableBuilder(
    column: $table.datos,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get eliminado => $composableBuilder(
    column: $table.eliminado,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$EntidadesSyncTableAnnotationComposer
    extends Composer<_$BaseLocal, $EntidadesSyncTable> {
  $$EntidadesSyncTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get modulo =>
      $composableBuilder(column: $table.modulo, builder: (column) => column);

  GeneratedColumn<String> get entidad =>
      $composableBuilder(column: $table.entidad, builder: (column) => column);

  GeneratedColumn<String> get entidadId =>
      $composableBuilder(column: $table.entidadId, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<String> get datos =>
      $composableBuilder(column: $table.datos, builder: (column) => column);

  GeneratedColumn<bool> get eliminado =>
      $composableBuilder(column: $table.eliminado, builder: (column) => column);
}

class $$EntidadesSyncTableTableManager
    extends
        RootTableManager<
          _$BaseLocal,
          $EntidadesSyncTable,
          EntidadesSyncData,
          $$EntidadesSyncTableFilterComposer,
          $$EntidadesSyncTableOrderingComposer,
          $$EntidadesSyncTableAnnotationComposer,
          $$EntidadesSyncTableCreateCompanionBuilder,
          $$EntidadesSyncTableUpdateCompanionBuilder,
          (
            EntidadesSyncData,
            BaseReferences<_$BaseLocal, $EntidadesSyncTable, EntidadesSyncData>,
          ),
          EntidadesSyncData,
          PrefetchHooks Function()
        > {
  $$EntidadesSyncTableTableManager(_$BaseLocal db, $EntidadesSyncTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$EntidadesSyncTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$EntidadesSyncTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$EntidadesSyncTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> modulo = const Value.absent(),
                Value<String> entidad = const Value.absent(),
                Value<String> entidadId = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<String?> datos = const Value.absent(),
                Value<bool> eliminado = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EntidadesSyncCompanion(
                modulo: modulo,
                entidad: entidad,
                entidadId: entidadId,
                version: version,
                datos: datos,
                eliminado: eliminado,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String modulo,
                required String entidad,
                required String entidadId,
                required int version,
                Value<String?> datos = const Value.absent(),
                Value<bool> eliminado = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EntidadesSyncCompanion.insert(
                modulo: modulo,
                entidad: entidad,
                entidadId: entidadId,
                version: version,
                datos: datos,
                eliminado: eliminado,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$EntidadesSyncTable, EntidadesSyncData>(table),
                  BaseReferences<
                    _$BaseLocal,
                    $EntidadesSyncTable,
                    EntidadesSyncData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$EntidadesSyncTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocal,
      $EntidadesSyncTable,
      EntidadesSyncData,
      $$EntidadesSyncTableFilterComposer,
      $$EntidadesSyncTableOrderingComposer,
      $$EntidadesSyncTableAnnotationComposer,
      $$EntidadesSyncTableCreateCompanionBuilder,
      $$EntidadesSyncTableUpdateCompanionBuilder,
      (
        EntidadesSyncData,
        BaseReferences<_$BaseLocal, $EntidadesSyncTable, EntidadesSyncData>,
      ),
      EntidadesSyncData,
      PrefetchHooks Function()
    >;
typedef $$AjustesTableCreateCompanionBuilder =
    AjustesCompanion Function({
      required String clave,
      required String valor,
      Value<int> rowid,
    });
typedef $$AjustesTableUpdateCompanionBuilder =
    AjustesCompanion Function({
      Value<String> clave,
      Value<String> valor,
      Value<int> rowid,
    });

class $$AjustesTableFilterComposer
    extends Composer<_$BaseLocal, $AjustesTable> {
  $$AjustesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get clave => $composableBuilder(
    column: $table.clave,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get valor => $composableBuilder(
    column: $table.valor,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AjustesTableOrderingComposer
    extends Composer<_$BaseLocal, $AjustesTable> {
  $$AjustesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get clave => $composableBuilder(
    column: $table.clave,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get valor => $composableBuilder(
    column: $table.valor,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AjustesTableAnnotationComposer
    extends Composer<_$BaseLocal, $AjustesTable> {
  $$AjustesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get clave =>
      $composableBuilder(column: $table.clave, builder: (column) => column);

  GeneratedColumn<String> get valor =>
      $composableBuilder(column: $table.valor, builder: (column) => column);
}

class $$AjustesTableTableManager
    extends
        RootTableManager<
          _$BaseLocal,
          $AjustesTable,
          Ajuste,
          $$AjustesTableFilterComposer,
          $$AjustesTableOrderingComposer,
          $$AjustesTableAnnotationComposer,
          $$AjustesTableCreateCompanionBuilder,
          $$AjustesTableUpdateCompanionBuilder,
          (Ajuste, BaseReferences<_$BaseLocal, $AjustesTable, Ajuste>),
          Ajuste,
          PrefetchHooks Function()
        > {
  $$AjustesTableTableManager(_$BaseLocal db, $AjustesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AjustesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AjustesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AjustesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> clave = const Value.absent(),
                Value<String> valor = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AjustesCompanion(clave: clave, valor: valor, rowid: rowid),
          createCompanionCallback:
              ({
                required String clave,
                required String valor,
                Value<int> rowid = const Value.absent(),
              }) => AjustesCompanion.insert(
                clave: clave,
                valor: valor,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AjustesTable, Ajuste>(table),
                  BaseReferences<_$BaseLocal, $AjustesTable, Ajuste>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AjustesTableProcessedTableManager =
    ProcessedTableManager<
      _$BaseLocal,
      $AjustesTable,
      Ajuste,
      $$AjustesTableFilterComposer,
      $$AjustesTableOrderingComposer,
      $$AjustesTableAnnotationComposer,
      $$AjustesTableCreateCompanionBuilder,
      $$AjustesTableUpdateCompanionBuilder,
      (Ajuste, BaseReferences<_$BaseLocal, $AjustesTable, Ajuste>),
      Ajuste,
      PrefetchHooks Function()
    >;

class $BaseLocalManager {
  final _$BaseLocal _db;
  $BaseLocalManager(this._db);
  $$OutboxTableTableManager get outbox =>
      $$OutboxTableTableManager(_db, _db.outbox);
  $$EntidadesSyncTableTableManager get entidadesSync =>
      $$EntidadesSyncTableTableManager(_db, _db.entidadesSync);
  $$AjustesTableTableManager get ajustes =>
      $$AjustesTableTableManager(_db, _db.ajustes);
}
