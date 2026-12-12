import 'package:flutter/foundation.dart';

/// Decisión sobre una solicitud de crédito.
@immutable
sealed class DecisionRevision {
  const DecisionRevision();
}

/// Aprobada por [montoAprobado], entero en la unidad mínima de la moneda del país.
final class Aprobada extends DecisionRevision {
  const Aprobada(this.montoAprobado) : assert(montoAprobado > 0);
  final int montoAprobado;
  @override
  bool operator ==(Object other) => other is Aprobada && other.montoAprobado == montoAprobado;
  @override
  int get hashCode => montoAprobado.hashCode;
}

final class Rechazada extends DecisionRevision {
  const Rechazada(this.motivo);
  final String motivo;
  @override
  bool operator ==(Object other) => other is Rechazada && other.motivo == motivo;
  @override
  int get hashCode => motivo.hashCode;
}

/// Devuelta al solicitante para corregir.
final class Devuelta extends DecisionRevision {
  const Devuelta(this.motivo);
  final String motivo;
  @override
  bool operator ==(Object other) => other is Devuelta && other.motivo == motivo;
  @override
  int get hashCode => motivo.hashCode;
}

/// La solicitud no fue recibida por revisión.
class SolicitudNoEncontrada implements Exception {
  SolicitudNoEncontrada(this.solicitudId);
  final String solicitudId;
  @override
  String toString() => 'SolicitudNoEncontrada';
}

/// Contrato del módulo de revisión. Proveedor: módulo `revision` (hoy revision_mock).
abstract class RevisionContract {
  /// Entrega una solicitud para revisión. Es idempotente.
  Future<void> recibirSolicitud(String solicitudId);

  /// Decisiones sobre la solicitud, en orden. Emite error [SolicitudNoEncontrada]
  /// si la solicitud no fue recibida.
  Stream<DecisionRevision> decisiones(String solicitudId);
}
