// Mide el acierto por campo de la lectura de documentos con el set de prueba local (ADR-021).
//
//   COBRO_SET_PRUEBA=<carpeta> [COBRO_ETIQUETA=antes] flutter test tool/precision/medir_precision_test.dart
//
// La carpeta vive FUERA del repo y nunca se sube: son documentos reales. Contiene <id>.jpg y
// esperado.json (formato en lib/src/precision/medicion.dart). Recorre el camino de Windows:
// versión de lectura -> servicio `ocr` (docker exec, sin puertos publicados) -> extractor. El
// reporte (sin valores) queda en <carpeta>/resultados/<etiqueta>.md.
@Timeout(Duration(minutes: 20))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:solicitud/precision.dart';
import 'package:solicitud/solicitud.dart';

const _contenedorOcr = 'cobro-ocr-1';

/// Lector que llama al servicio `ocr` local por `docker exec` (la imagen entra por stdin: no
/// queda copia en el contenedor).
class _LectorDocker implements LectorDocumento {
  @override
  Future<LecturaDocumento> leer(Uint8List jpeg) async {
    const script =
        'import sys,urllib.request as u;'
        "print(u.urlopen(u.Request('http://localhost:8080/procesar', sys.stdin.buffer.read()), timeout=180)"
        '.read().decode())';
    final p = await Process.start('docker', ['exec', '-i', _contenedorOcr, 'python3', '-c', script]);
    p.stdin.add(jpeg);
    await p.stdin.close();
    final salida = await p.stdout.transform(utf8.decoder).join();
    final codigo = await p.exitCode;
    if (codigo != 0) throw StateError('docker exec terminó con $codigo');
    return lecturaDesdeJson(jsonDecode(salida) as Map<String, dynamic>);
  }
}

void main() {
  final ruta = Platform.environment['COBRO_SET_PRUEBA'];
  final etiqueta = Platform.environment['COBRO_ETIQUETA'] ?? 'medicion';

  test('precisión por campo (servidor)', skip: ruta == null ? 'sin COBRO_SET_PRUEBA' : false, () async {
    final dir = Directory(ruta!);
    final reporte = await medirPrecision(
      esperado: jsonDecode(File('${dir.path}/esperado.json').readAsStringSync()) as Map<String, dynamic>,
      imagen: (id) => File('${dir.path}/$id.jpg').readAsBytes(),
      lector: _LectorDocker(),
      etiqueta: etiqueta,
      camino: 'Windows (versión de lectura -> servicio `ocr` -> extractor)',
    );
    // ignore: avoid_print
    print(reporte);
    final salida = Directory('${dir.path}/resultados')..createSync();
    File('${salida.path}/servidor_$etiqueta.md').writeAsStringSync(reporte);
  });
}
