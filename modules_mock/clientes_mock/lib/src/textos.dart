/// Textos del módulo clientes (mock), centralizados.
abstract final class TextosClientes {
  static const menu = 'Clientes (prueba)';
  static const titulo = 'Buscar cliente';
  static const cedula = 'Cédula';
  static const buscar = 'Buscar';
  static const noEncontrado = 'No existe un cliente con esa cédula';
  static const evaluacion = 'Evaluación como fiador';
  static const enMora = 'En mora';
  static const alDia = 'Al día';
  static const apto = 'Apto como fiador';
  static const noApto = 'No apto como fiador';
  static const ayuda = 'Datos de prueba: 1000000001 (normal), 1000000002 (en mora), 1000000003 (máximo de fiadurías).';
  static String fiadurias(int n) => 'Fiadurías activas: $n';
}
