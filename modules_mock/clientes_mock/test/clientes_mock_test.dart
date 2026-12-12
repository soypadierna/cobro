import 'package:clientes_mock/clientes_mock.dart';
import 'package:cobro_core/cobro_core.dart';
import 'package:cobro_core/testing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // La misma batería que pasará el módulo real de clientes.
  bateriaClientesContract(
    () async => ClientesMock(),
    const FixturesClientes(
      cedulaNormal: DatosPrueba.cedulaNormal,
      cedulaEnMora: DatosPrueba.cedulaEnMora,
      cedulaMaxFiadurias: DatosPrueba.cedulaMaxFiadurias,
      cedulaInexistente: DatosPrueba.cedulaInexistente,
      maxFiadurias: DatosPrueba.maxFiadurias,
    ),
  );

  test('module.yaml coincide con la clase del módulo', () {
    expect(ManifiestoModulo.leer('module.yaml').diferenciasCon(ClientesMockModule()), isEmpty);
  });

  test('registra ClientesContract', () {
    final r = RegistroModulos.crear([ClientesMockModule()]);
    expect(r.errores, isEmpty);
    expect(r.contrato<ClientesContract>(), isA<ClientesMock>());
  });
}
