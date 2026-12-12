import 'package:cobro_core/cobro_core.dart';
import 'package:cobro_core/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:revision_mock/revision_mock.dart';

void main() {
  // La misma batería que pasará el módulo real de revisión.
  bateriaRevisionContract(() async {
    final mock = RevisionMock();
    return SujetoRevision(mock, mock.simular);
  });

  test('module.yaml coincide con la clase del módulo', () {
    expect(ManifiestoModulo.leer('module.yaml').diferenciasCon(RevisionMockModule()), isEmpty);
  });

  test('sin el proveedor de ClientesContract el registro es inválido (no crashea)', () {
    final r = RegistroModulos.crear([RevisionMockModule()]);
    expect(r.valido, isFalse);
    expect(r.errores.join('\n'), contains('depende de "clientes"'));
  });

  test('simular una solicitud no recibida falla con SolicitudNoEncontrada', () async {
    await expectLater(RevisionMock().simular('x', const Aprobada(1)), throwsA(isA<SolicitudNoEncontrada>()));
  });
}
