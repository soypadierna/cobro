import 'package:cobro_core/cobro_core.dart';

/// Datos de prueba deterministas (ficticios): un cliente normal, uno en mora, uno con el
/// máximo de fiadurías y un segundo fiador apto.
abstract final class DatosPrueba {
  static const maxFiadurias = 3;

  static const cedulaNormal = '1000000001';
  static const cedulaEnMora = '1000000002';
  static const cedulaMaxFiadurias = '1000000003';
  static const cedulaSegundoFiador = '1000000004';
  static const cedulaInexistente = '9999999999';

  static const clientes = <ClienteMock>[
    ClienteMock(Cliente(id: 'cli-001', cedula: cedulaNormal, nombre: 'Cliente Normal Prueba'), enMora: false, fiadurias: 1),
    ClienteMock(Cliente(id: 'cli-002', cedula: cedulaEnMora, nombre: 'Cliente En Mora Prueba'), enMora: true, fiadurias: 0),
    ClienteMock(Cliente(id: 'cli-003', cedula: cedulaMaxFiadurias, nombre: 'Cliente Fiador Máximo Prueba'),
        enMora: false, fiadurias: maxFiadurias),
    ClienteMock(Cliente(id: 'cli-004', cedula: cedulaSegundoFiador, nombre: 'Cliente Segundo Fiador Prueba'),
        enMora: false, fiadurias: 0),
  ];
}

class ClienteMock {
  const ClienteMock(this.cliente, {required this.enMora, required this.fiadurias});
  final Cliente cliente;
  final bool enMora;
  final int fiadurias;
}
