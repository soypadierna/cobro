import 'dart:async';

import 'package:cobro_core/cobro_core.dart';

/// Implementación en memoria de [RevisionContract] con simulación de decisiones.
class RevisionMock implements RevisionContract {
  final Map<String, StreamController<DecisionRevision>> _solicitudes = {};

  bool fueRecibida(String solicitudId) => _solicitudes.containsKey(solicitudId);

  @override
  Future<void> recibirSolicitud(String solicitudId) async {
    _solicitudes.putIfAbsent(solicitudId, StreamController<DecisionRevision>.broadcast);
  }

  @override
  Stream<DecisionRevision> decisiones(String solicitudId) {
    final c = _solicitudes[solicitudId];
    if (c == null) return Stream.error(SolicitudNoEncontrada(solicitudId));
    return c.stream;
  }

  /// Simula la decisión de un analista: aprobada, rechazada o devuelta.
  Future<void> simular(String solicitudId, DecisionRevision decision) async {
    final c = _solicitudes[solicitudId];
    if (c == null) throw SolicitudNoEncontrada(solicitudId);
    c.add(decision);
  }
}
