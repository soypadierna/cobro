import 'dart:convert';
import 'dart:io';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'soporte.dart';

void main() {
  late Directory dir;
  late BovedaLocal boveda;
  late ServidorFalso srv;
  late MotorSync motor;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('cobro_sync_');
    boveda = BovedaLocal(secretos: SecretStoreMemoria(), rutaArchivo: '${dir.path}${Platform.pathSeparator}l.db');
    srv = ServidorFalso();
    motor = MotorSync(
      base: await boveda.abrir(),
      api: ClienteApi(config: configPrueba, http: srv.cliente),
      modulosOffline: {'clientes'},
    );
  });
  tearDown(() async {
    await boveda.abierta?.close();
    dir.deleteSync(recursive: true);
  });

  test('después de cada sync completo avisa (la app vuelve a leer la config)', () async {
    var avisos = 0;
    final conAviso = MotorSync(
      base: boveda.abierta!,
      api: ClienteApi(config: configPrueba, http: srv.cliente),
      modulosOffline: {'clientes'},
      alTerminar: () async => avisos++,
    );
    srv.en('GET /sync/pull', (_) => json({'cambios': <Object>[], 'cursor': 0, 'hay_mas': false}));
    await conAviso.sincronizar();
    expect(avisos, 1);
    // Si el sync falla, no hay aviso.
    srv.en('GET /sync/pull', (_) => json({'codigo': 'error_interno'}, 500));
    await expectLater(conAviso.sincronizar(), throwsA(anything));
    expect(avisos, 1);
  });

  test('solo los módulos offline pueden encolar', () async {
    await expectLater(
      motor.encolar(modulo: 'revision', entidad: 'x', entidadId: '1', operacion: 'upsert'),
      throwsA(isA<ModuloSinOffline>()),
    );
  });

  test('ids UUIDv7, push aplica, conflicto adopta la versión del servidor, pull avanza el cursor', () async {
    final id1 = await motor.encolar(modulo: 'clientes', entidad: 'cliente', entidadId: 'c1', operacion: 'upsert', datos: {'n': 1});
    final id2 = await motor.encolar(modulo: 'clientes', entidad: 'cliente', entidadId: 'c2', operacion: 'upsert', datos: {'n': 2});
    final id3 = await motor.encolar(modulo: 'clientes', entidad: 'cliente', entidadId: 'c3', operacion: 'upsert');
    expect(id1[14], '7'); // versión del UUID
    expect(id1.compareTo(id2), lessThan(0));

    srv.en('POST /sync/push', (req) {
      final ops = (jsonDecode(req.body) as Map<String, dynamic>)['ops'] as List<dynamic>;
      expect(ops, hasLength(3));
      return json({
        'resultados': [
          {'id': id1, 'estado': 'aplicada', 'version': 1},
          {'id': id2, 'estado': 'conflicto', 'servidor': {'version': 5, 'datos': {'n': 'servidor'}, 'eliminado': false}},
          {'id': id3, 'estado': 'rechazada', 'motivo': 'modulo_no_sincroniza'},
        ],
      });
    });
    final cursores = <String>[];
    srv.en('GET /sync/pull', (req) {
      cursores.add(req.url.queryParameters['cursor']!);
      if (req.url.queryParameters['cursor'] == '0') {
        return json({
          'cambios': [
            {'cursor': 7, 'modulo': 'clientes', 'entidad': 'cliente', 'entidad_id': 'c9', 'operacion': 'upsert', 'version': 1, 'datos': {'n': 9}},
            {'cursor': 8, 'modulo': 'otro', 'entidad': 'x', 'entidad_id': 'x', 'operacion': 'upsert', 'version': 1, 'datos': null},
          ],
          'cursor': 8,
          'hay_mas': true,
        });
      }
      return json({'cambios': <Object>[], 'cursor': 8, 'hay_mas': false});
    });

    final r = await motor.sincronizar();
    expect([r.aplicadas, r.conflictos, r.rechazadas, r.recibidos], [1, 1, 1, 1]);
    expect(cursores, ['0', '8']);
    expect(await motor.pendientes(), isEmpty);

    final base = boveda.abierta!;
    final c2 = await (base.select(base.entidadesSync)..where((e) => e.entidadId.equals('c2'))).getSingle();
    expect(c2.version, 5);
    expect(jsonDecode(c2.datos!), {'n': 'servidor'});
    expect(await base.ajuste('sync.cursor'), '8');

    // La siguiente edición de c1 parte de la versión 1 del servidor.
    await motor.encolar(modulo: 'clientes', entidad: 'cliente', entidadId: 'c1', operacion: 'upsert');
    expect((await motor.pendientes()).single.versionBase, 1);
  });
}
