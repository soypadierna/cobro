// Mide el acierto por campo de la lectura de documentos con el set de prueba local (ADR-021).
//
//   COBRO_SET_PRUEBA=<carpeta> [COBRO_ETIQUETA=antes] [COBRO_PREPARAR=0] flutter test tool/precision/medir_precision_test.dart
//
// La carpeta vive FUERA del repo y nunca se sube: son documentos reales. Contiene <id>.jpg y
// esperado.json (formato en lib/src/precision/medicion.dart). Recorre el camino de Windows:
// preparación (POST /preparar) -> servicio `ocr` (POST /procesar) -> extractor, ambos por
// docker exec (sin puertos publicados). COBRO_PREPARAR=0 lee la foto sin preparar. El reporte (sin
// valores) queda en <carpeta>/resultados/servidor_<etiqueta>.md.
@Timeout(Duration(minutes: 20))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:solicitud/precision.dart';
import 'package:solicitud/solicitud.dart';

/// Contenedor del servicio `ocr` (otro, p. ej., para comparar motores de OCR con el mismo set).
final _contenedorOcr = Platform.environment['COBRO_CONTENEDOR_OCR'] ?? 'cobro-ocr-1';

/// Lector que llama al servicio `ocr` local por `docker exec` (la imagen entra por stdin: no
/// queda copia en el contenedor).
Future<Map<String, dynamic>> _ocr(String ruta, Uint8List imagen) async {
  final script =
      'import sys,json,urllib.request as u,urllib.error as e\n'
      'try: print(u.urlopen(u.Request("http://localhost:8080$ruta", sys.stdin.buffer.read()), timeout=180).read().decode())\n'
      'except e.HTTPError as x: print(json.dumps({"_estado": x.code}))';
  final p = await Process.start('docker', ['exec', '-i', _contenedorOcr, 'python3', '-c', script]);
  p.stdin.add(imagen);
  await p.stdin.close();
  final salida = await p.stdout.transform(utf8.decoder).join();
  final codigo = await p.exitCode;
  if (codigo != 0) throw StateError('docker exec terminó con $codigo');
  return jsonDecode(salida) as Map<String, dynamic>;
}

class _LectorDocker implements LectorDocumento {
  @override
  Future<LecturaDocumento> leer(Uint8List jpeg, {void Function(PasoLectura paso)? alPaso}) async => lecturaDesdeJson(await _ocr('/procesar', jpeg));
}

class _PreparadorDocker implements PreparadorDocumento {
  @override
  Future<DocumentoPreparado> preparar(Uint8List original, {void Function(EtapaPreparacion etapa)? alEtapa}) async {
    final r = await _ocr('/preparar', original);
    if (r['_estado'] == 422) throw DocumentoNoDetectado();
    if (r['_estado'] != null) throw StateError('preparar respondió ${r['_estado']}');
    return DocumentoPreparado(
      jpeg: base64.decode(r['imagen'] as String),
      metodo: r['metodo'] as String,
      rotacion: (r['rotacion'] as num).toInt(),
    );
  }
}

void main() {
  final ruta = Platform.environment['COBRO_SET_PRUEBA'];
  final etiqueta = Platform.environment['COBRO_ETIQUETA'] ?? 'medicion';
  final preparar = Platform.environment['COBRO_PREPARAR'] != '0';

  test('precisión por campo (servidor)', skip: ruta == null ? 'sin COBRO_SET_PRUEBA' : false, () async {
    final dir = Directory(ruta!);
    final reporte = await medirPrecision(
      esperado: jsonDecode(File('${dir.path}/esperado.json').readAsStringSync()) as Map<String, dynamic>,
      imagen: (id) => File('${dir.path}/$id.jpg').readAsBytes(),
      lector: _LectorDocker(),
      preparador: preparar ? _PreparadorDocker() : null,
      etiqueta: etiqueta,
      camino: preparar
          ? 'Windows (preparación -> servicio `ocr` -> extractor)'
          : 'Windows (foto sin preparar -> servicio `ocr` -> extractor)',
    );
    // ignore: avoid_print
    print(reporte);
    final salida = Directory('${dir.path}/resultados')..createSync();
    File('${salida.path}/servidor_$etiqueta.md').writeAsStringSync(reporte);
  });
}
