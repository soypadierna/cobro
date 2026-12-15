// Precisión de la lectura en el equipo (ML Kit) con el set de prueba local (ADR-021). Solo
// desarrollo, en un emulador propio: las imágenes reales van a /data/local/tmp/cobro_set (junto
// con esperado.json) y se borran al terminar. El reporte (sin valores) queda en
// /sdcard/Download/cobro_precision/mlkit_<etiqueta>.md.
//   flutter test integration_test/precision_mlkit_test.dart -d <emulador> --dart-define=PRECISION_ETIQUETA=antes
import 'dart:convert';
import 'dart:io';

import 'package:cobro_app/build_config.g.dart';
import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solicitud/precision.dart';
import 'package:solicitud/solicitud.dart';

const _set = '/data/local/tmp/cobro_set';
const _etiqueta = String.fromEnvironment('PRECISION_ETIQUETA', defaultValue: 'medicion');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('precisión por campo (ML Kit)', (tester) async {
    final reporte = await tester.runAsync(
      () async => medirPrecision(
        esperado: jsonDecode(await File('$_set/esperado.json').readAsString()) as Map<String, dynamic>,
        imagen: (id) => File('$_set/$id.jpg').readAsBytes(),
        lector: lectorPlataforma(ClienteApi(config: buildConfig)),
        etiqueta: _etiqueta,
        camino: 'Android (versión de lectura -> ML Kit en el equipo -> extractor)',
      ),
    );
    // ignore: avoid_print
    print(reporte);
    final dir = Directory('/sdcard/Download/cobro_precision')..createSync(recursive: true);
    File('${dir.path}/mlkit_$_etiqueta.md').writeAsStringSync(reporte!);
  }, timeout: const Timeout(Duration(minutes: 15)));
}
