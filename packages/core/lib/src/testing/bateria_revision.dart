import 'package:flutter_test/flutter_test.dart';

import '../contracts/revision_contract.dart';

/// Implementación bajo prueba + un medio para producir decisiones.
/// En el mock es un método de simulación; en el módulo real, el arnés de pruebas que
/// registra la decisión de un analista.
class SujetoRevision {
  SujetoRevision(this.contrato, this.decidir);
  final RevisionContract contrato;
  final Future<void> Function(String solicitudId, DecisionRevision decision) decidir;
}

/// Batería reutilizable de [RevisionContract]. El mock y el módulo real pasan la misma.
void bateriaRevisionContract(Future<SujetoRevision> Function() crear) {
  group('RevisionContract', () {
    late SujetoRevision s;
    setUp(() async => s = await crear());

    Future<DecisionRevision> siguiente(String id, DecisionRevision d) async {
      final futura = s.contrato.decisiones(id).first.timeout(const Duration(seconds: 5));
      await s.decidir(id, d);
      return futura;
    }

    test('emite aprobada con el monto', () async {
      await s.contrato.recibirSolicitud('sol-a');
      expect(await siguiente('sol-a', const Aprobada(1500000)), const Aprobada(1500000));
    });

    test('emite rechazada con el motivo', () async {
      await s.contrato.recibirSolicitud('sol-r');
      expect(await siguiente('sol-r', const Rechazada('capacidad de pago')), const Rechazada('capacidad de pago'));
    });

    test('emite devuelta con el motivo', () async {
      await s.contrato.recibirSolicitud('sol-d');
      expect(await siguiente('sol-d', const Devuelta('falta documento')), const Devuelta('falta documento'));
    });

    test('recibirSolicitud es idempotente', () async {
      await s.contrato.recibirSolicitud('sol-i');
      await s.contrato.recibirSolicitud('sol-i');
      expect(await siguiente('sol-i', const Aprobada(1)), const Aprobada(1));
    });

    test('cada solicitud recibe solo sus decisiones', () async {
      await s.contrato.recibirSolicitud('sol-1');
      await s.contrato.recibirSolicitud('sol-2');
      final recibidas = <DecisionRevision>[];
      final sub = s.contrato.decisiones('sol-1').listen(recibidas.add);
      await s.decidir('sol-2', const Rechazada('otra'));
      await s.decidir('sol-1', const Devuelta('esta'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      expect(recibidas, [const Devuelta('esta')]);
    });

    test('una devuelta puede seguirse de otra decisión', () async {
      await s.contrato.recibirSolicitud('sol-x');
      final recibidas = <DecisionRevision>[];
      final sub = s.contrato.decisiones('sol-x').listen(recibidas.add);
      await s.decidir('sol-x', const Devuelta('corregir'));
      await s.decidir('sol-x', const Aprobada(200));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      expect(recibidas, [const Devuelta('corregir'), const Aprobada(200)]);
    });

    test('decisiones de una solicitud no recibida emite SolicitudNoEncontrada', () async {
      await expectLater(s.contrato.decisiones('no-recibida'), emitsError(isA<SolicitudNoEncontrada>()));
    });
  });
}
