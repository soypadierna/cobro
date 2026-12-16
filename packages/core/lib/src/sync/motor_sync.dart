import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../auth/cliente_api.dart';
import '../storage/base_local.dart';

/// Un módulo sin supportsOffline intentó encolar una operación.
class ModuloSinOffline implements Exception {
  ModuloSinOffline(this.modulo);
  final String modulo;
  @override
  String toString() => 'El módulo "$modulo" no declara supportsOffline';
}

/// Un módulo con tablas propias (p. ej. documentos como BLOB) participa del sync:
/// - [prepararEnvio] arma los datos de una operación justo antes de enviarla, desde sus tablas
///   (así el outbox genérico no guarda datos sensibles) y sube lo que haga falta antes (archivos).
/// - [alResolver] recibe el resultado del servidor para sus operaciones.
/// - [alRecibir] recibe los cambios de /sync/pull de su módulo.
/// Para estos módulos, la copia local genérica (EntidadesSync) guarda solo la versión y lo que
/// llega por /sync/pull, nunca los datos enviados.
abstract class ParticipanteSync {
  String get modulo;
  Future<Map<String, Object?>?> prepararEnvio(BaseLocal base, ClienteApi api, OutboxData op);
  Future<void> alResolver(BaseLocal base, OutboxData op, Map<String, dynamic> resultado);
  Future<void> alRecibir(BaseLocal base, Map<String, dynamic> cambio);
}

/// Resumen de una sincronización.
class ResultadoSync {
  ResultadoSync({this.aplicadas = 0, this.conflictos = 0, this.rechazadas = 0, this.recibidos = 0});
  int aplicadas;
  int conflictos;
  int rechazadas;
  int recibidos;
}

/// Outbox + /sync/push + /sync/pull. Solo participan los módulos con supportsOffline.
/// Los ids de operación son UUIDv7 generados aquí: reenviar es idempotente en el servidor.
/// En conflictos, el servidor tiene la última palabra: se adopta su versión.
class MotorSync {
  MotorSync({
    required this.base,
    required this.api,
    required Set<String> modulosOffline,
    Map<String, ParticipanteSync> participantes = const {},
    this.alTerminar,
  })  : modulosOffline = Set.unmodifiable(modulosOffline),
        participantes = Map.unmodifiable(participantes);

  final BaseLocal base;
  final ClienteApi api;
  final Set<String> modulosOffline;
  final Map<String, ParticipanteSync> participantes;

  /// Después de cada sync completo (p. ej. volver a leer la config de los módulos, ADR-022).
  final Future<void> Function()? alTerminar;

  static const _claveCursor = 'sync.cursor';
  static const _lote = 200;

  /// Encola un cambio local. Devuelve el id (UUIDv7) de la operación.
  Future<String> encolar({
    required String modulo,
    required String entidad,
    required String entidadId,
    required String operacion,
    Map<String, Object?>? datos,
  }) async {
    if (!modulosOffline.contains(modulo)) throw ModuloSinOffline(modulo);
    if (operacion != 'upsert' && operacion != 'delete') throw ArgumentError.value(operacion, 'operacion');
    final previa = await (base.select(base.entidadesSync)
          ..where((e) => e.modulo.equals(modulo) & e.entidad.equals(entidad) & e.entidadId.equals(entidadId)))
        .getSingleOrNull();
    final id = const Uuid().v7();
    await base.into(base.outbox).insert(OutboxCompanion.insert(
          id: id,
          modulo: modulo,
          entidad: entidad,
          entidadId: entidadId,
          operacion: operacion,
          versionBase: Value(previa?.version),
          datos: Value(datos == null ? null : jsonEncode(datos)),
          creado: DateTime.now().toUtc(),
        ));
    return id;
  }

  Future<List<OutboxData>> pendientes() => (base.select(base.outbox)
        ..where((o) => o.estado.equals('pendiente') & o.modulo.isIn(modulosOffline))
        ..orderBy([(o) => OrderingTerm.asc(o.id)]))
      .get();

  /// Envía el outbox y luego trae los cambios del servidor.
  Future<ResultadoSync> sincronizar() async {
    final r = ResultadoSync();
    if (modulosOffline.isEmpty) return r;
    await _push(r);
    await _pull(r);
    await alTerminar?.call();
    return r;
  }

  Future<void> _push(ResultadoSync r) async {
    while (true) {
      final ops = (await pendientes()).take(_lote).toList();
      if (ops.isEmpty) return;
      final cuerpo = <Map<String, Object?>>[];
      for (final o in ops) {
        final p = participantes[o.modulo];
        cuerpo.add({
          'id': o.id,
          'modulo': o.modulo,
          'entidad': o.entidad,
          'entidad_id': o.entidadId,
          'operacion': o.operacion,
          'version_base': o.versionBase,
          'datos': p != null ? await p.prepararEnvio(base, api, o) : (o.datos == null ? null : jsonDecode(o.datos!)),
        });
      }
      final resp = await api.post('/sync/push', {'ops': cuerpo});
      final porId = {for (final o in ops) o.id: o};
      await base.transaction(() async {
        for (final res in (resp['resultados'] as List<dynamic>).cast<Map<String, dynamic>>()) {
          final op = porId[res['id']];
          if (op == null) continue;
          final participante = participantes[op.modulo];
          if (participante != null) await participante.alResolver(base, op, res);
          switch (res['estado']) {
            case 'aplicada':
              r.aplicadas++;
              await _guardarEntidad(op.modulo, op.entidad, op.entidadId, res['version'] as int,
                  op.operacion == 'delete' || participante != null ? null : op.datos, op.operacion == 'delete');
              await (base.delete(base.outbox)..where((o) => o.id.equals(op.id))).go();
            case 'conflicto':
              r.conflictos++;
              final s = res['servidor'] as Map<String, dynamic>;
              await _guardarEntidad(op.modulo, op.entidad, op.entidadId, s['version'] as int,
                  s['datos'] == null ? null : jsonEncode(s['datos']), s['eliminado'] as bool);
              await (base.delete(base.outbox)..where((o) => o.id.equals(op.id))).go();
            default:
              r.rechazadas++;
              await (base.update(base.outbox)..where((o) => o.id.equals(op.id))).write(
                OutboxCompanion(estado: const Value('rechazada'), motivo: Value(res['motivo'] as String?)),
              );
          }
        }
      });
    }
  }

  Future<void> _pull(ResultadoSync r) async {
    var cursor = int.tryParse(await base.ajuste(_claveCursor) ?? '') ?? 0;
    while (true) {
      final resp = await api.get('/sync/pull', query: {'cursor': '$cursor'});
      final cambios = (resp['cambios'] as List<dynamic>).cast<Map<String, dynamic>>();
      await base.transaction(() async {
        for (final c in cambios) {
          if (!modulosOffline.contains(c['modulo'])) continue;
          r.recibidos++;
          await participantes[c['modulo']]?.alRecibir(base, c);
          await _guardarEntidad(c['modulo'] as String, c['entidad'] as String, c['entidad_id'] as String,
              c['version'] as int, c['datos'] == null ? null : jsonEncode(c['datos']), c['operacion'] == 'delete');
        }
        cursor = resp['cursor'] as int;
        await base.guardarAjuste(_claveCursor, '$cursor');
      });
      if (resp['hay_mas'] != true) return;
    }
  }

  Future<void> _guardarEntidad(
      String modulo, String entidad, String entidadId, int version, String? datos, bool eliminado) async {
    final actual = await (base.select(base.entidadesSync)
          ..where((e) => e.modulo.equals(modulo) & e.entidad.equals(entidad) & e.entidadId.equals(entidadId)))
        .getSingleOrNull();
    if (actual != null && actual.version >= version) return;
    await base.into(base.entidadesSync).insertOnConflictUpdate(EntidadesSyncCompanion.insert(
          modulo: modulo,
          entidad: entidad,
          entidadId: entidadId,
          version: version,
          datos: Value(datos),
          eliminado: Value(eliminado),
        ));
  }
}
