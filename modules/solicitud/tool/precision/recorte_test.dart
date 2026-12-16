// Recorta las fotos del set de precisión (fuera del repo) con la versión Dart de la preparación y
// deja el resultado en <set>/resultados/recortes/ para revisarlo a ojo junto al del servidor.
// Uso (en modules/solicitud): COBRO_SET_PRUEBA=C:/ruta/al/set flutter test tool/precision/recorte_test.dart
// No imprime valores del documento: solo el método y el tamaño.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:solicitud/src/preparacion/geometria.dart';

void main() {
  final set = Platform.environment['COBRO_SET_PRUEBA'];
  test('recorte de las fotos del set', () {
    final salida = Directory(p.join(set!, 'resultados', 'recortes'))..createSync(recursive: true);
    final fotos = Directory(set).listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.jpg'));
    for (final f in fotos) {
      final inicio = DateTime.now();
      final r = recortarDocumento(f.readAsBytesSync());
      final ms = DateTime.now().difference(inicio).inMilliseconds;
      // ignore: avoid_print
      print('${p.basename(f.path)}: ${r?.metodo ?? 'no detectado'} (${ms}ms)');
      if (r != null) File(p.join(salida.path, p.basename(f.path))).writeAsBytesSync(r.jpeg);
    }
  }, skip: set == null ? 'Define COBRO_SET_PRUEBA' : null);
}
