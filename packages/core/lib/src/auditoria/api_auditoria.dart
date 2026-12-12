import 'package:flutter/foundation.dart';

import '../auth/cliente_api.dart';

/// Registro de auditoría tal como lo entrega la API (sin datos sensibles).
@immutable
class RegistroAuditoria {
  const RegistroAuditoria({
    required this.id,
    required this.fecha,
    required this.accion,
    required this.entidad,
    this.entidadId,
    this.usuarioId,
    this.campos = const [],
  });

  final int id;
  final DateTime fecha;
  final String accion;
  final String entidad;
  final String? entidadId;
  final String? usuarioId;
  final List<String> campos;

  factory RegistroAuditoria.desdeJson(Map<String, dynamic> j) => RegistroAuditoria(
        id: int.parse(j['id'].toString()),
        fecha: DateTime.parse(j['fecha'] as String),
        accion: j['accion'] as String,
        entidad: j['entidad'] as String,
        entidadId: j['entidad_id'] as String?,
        usuarioId: j['usuario_id'] as String?,
        campos: [for (final c in ((j['diff'] as Map?)?['campos'] as List?) ?? const <Object>[]) c.toString()],
      );
}

/// Lectura de la auditoría (permiso 'auditoria.ver'). La escritura la hace el servidor:
/// triggers para cambios y registro explícito para lecturas sensibles.
class ApiAuditoria {
  ApiAuditoria(this.api);
  final ClienteApi api;

  Future<List<RegistroAuditoria>> listar({int desde = 0, int limite = 100}) async {
    final r = await api.get('/auditoria', query: {'desde': '$desde', 'limite': '$limite'});
    return [for (final j in (r['registros'] as List<dynamic>).cast<Map<String, dynamic>>()) RegistroAuditoria.desdeJson(j)];
  }
}
