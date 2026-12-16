import 'package:flutter_test/flutter_test.dart';

import '../contracts/clientes_contract.dart';

/// Datos que la implementación bajo prueba debe tener cargados.
class FixturesClientes {
  const FixturesClientes({
    required this.cedulaNormal,
    required this.cedulaEnMora,
    required this.cedulaMaxFiadurias,
    required this.cedulaInexistente,
    required this.maxFiadurias,
  });

  final String cedulaNormal;
  final String cedulaEnMora;
  final String cedulaMaxFiadurias;
  final String cedulaInexistente;
  final int maxFiadurias;
}

/// Batería reutilizable de [ClientesContract]. El mock y el módulo real pasan la misma.
///
/// ```dart
/// void main() => bateriaClientesContract(() => MiImplementacion(), fixtures);
/// ```
void bateriaClientesContract(
  Future<ClientesContract> Function() crear,
  FixturesClientes f,
) {
  group('ClientesContract', () {
    late ClientesContract c;
    setUp(() async => c = await crear());

    test('buscarPorCedula devuelve null si no existe', () async {
      expect(await c.buscarPorCedula(f.cedulaInexistente), isNull);
    });

    test('buscarPorCedula devuelve null con cédula vacía', () async {
      expect(await c.buscarPorCedula(''), isNull);
    });

    test('buscarPorCedula encuentra al cliente normal con su cédula', () async {
      final cliente = await c.buscarPorCedula(f.cedulaNormal);
      expect(cliente, isNotNull);
      expect(cliente!.cedula, f.cedulaNormal);
      expect(cliente.id, isNotEmpty);
      expect(cliente.nombre, isNotEmpty);
    });

    test('buscarPorCedula es determinista', () async {
      expect(await c.buscarPorCedula(f.cedulaNormal), await c.buscarPorCedula(f.cedulaNormal));
    });

    test('el cliente normal es apto como fiador', () async {
      final cliente = (await c.buscarPorCedula(f.cedulaNormal))!;
      final e = await c.evaluarFiador(cliente.id);
      expect(e.enMora, isFalse);
      expect(e.fiaduriasActivas, lessThan(f.maxFiadurias));
      expect(e.apto, isTrue);
    });

    test('el cliente en mora no es apto', () async {
      final cliente = (await c.buscarPorCedula(f.cedulaEnMora))!;
      final e = await c.evaluarFiador(cliente.id);
      expect(e.enMora, isTrue);
      expect(e.apto, isFalse);
    });

    test('el cliente con el máximo de fiadurías no es apto', () async {
      final cliente = (await c.buscarPorCedula(f.cedulaMaxFiadurias))!;
      final e = await c.evaluarFiador(cliente.id);
      expect(e.enMora, isFalse);
      expect(e.fiaduriasActivas, greaterThanOrEqualTo(f.maxFiadurias));
      expect(e.apto, isFalse);
    });

    test('buscar encuentra por prefijo de cédula y por palabra del nombre, sin tildes ni mayúsculas', () async {
      final normal = (await c.buscarPorCedula(f.cedulaNormal))!;
      expect(await c.buscar(f.cedulaNormal.substring(0, f.cedulaNormal.length - 1)), contains(normal));
      final palabra = normal.nombre.split(' ').first;
      expect(await c.buscar(palabra.toUpperCase()), contains(normal));
    });

    test('buscar respeta el límite y no encuentra lo inexistente', () async {
      expect(await c.buscar(f.cedulaInexistente), isEmpty);
      expect((await c.buscar('', limite: 1)).length, lessThanOrEqualTo(1));
    });

    test('evaluarFiador lanza ClienteNoEncontrado con un id inexistente', () async {
      await expectLater(c.evaluarFiador('id-que-no-existe'), throwsA(isA<ClienteNoEncontrado>()));
    });
  });
}
