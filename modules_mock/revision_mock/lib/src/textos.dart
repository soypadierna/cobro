/// Textos del módulo revisión (mock), centralizados.
abstract final class TextosRevision {
  static const menu = 'Revisión (prueba)';
  static const titulo = 'Simular revisión';
  static const solicitud = 'Id de la solicitud';
  static const cedulaSolicitante = 'Cédula del solicitante';
  static const recibir = 'Recibir solicitud';
  static const monto = 'Monto aprobado';
  static const motivo = 'Motivo';
  static const aprobar = 'Aprobar';
  static const rechazar = 'Rechazar';
  static const devolver = 'Devolver';
  static const decidir = 'Decidir';
  static const decisiones = 'Decisiones recibidas';
  static const sinDecisiones = 'Aún no hay decisiones';
  static const solicitanteNoEncontrado = 'Solicitante no encontrado';
  static const montoInvalido = 'Ingresa un monto mayor que cero';
  static const motivoObligatorio = 'Ingresa un motivo';
  static String aprobada(int monto) => 'Aprobada por $monto';
  static String rechazada(String motivo) => 'Rechazada: $motivo';
  static String devuelta(String motivo) => 'Devuelta: $motivo';
  static String solicitante(String nombre, bool apto) => '$nombre — ${apto ? 'apto' : 'no apto'} como fiador';
}
