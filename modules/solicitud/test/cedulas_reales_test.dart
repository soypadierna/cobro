// Extracción sobre lecturas reales del OCR del servidor (cédulas de CR y un DIMEX).
// Las imágenes y sus lecturas son datos personales: viven en test/cedulas_reales/, que git
// ignora, y esta prueba se salta si no están. Para regenerar las lecturas, ver
// docs/modules/solicitud.md ("Pruebas con documentos reales").
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:solicitud/src/extraccion/extractor.dart';

LecturaDocumento _lectura(Map<String, dynamic> j) {
  List<LineaOcr> lineas(Object? v) => [
        for (final l in (v as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
          LineaOcr(l['texto'] as String, (l['confianza'] as num?)?.toDouble()),
      ];
  return LecturaDocumento(
    lineas: lineas(j['lineas']),
    confianza: (j['confianza'] as num?)?.toDouble(),
    pasadas: [
      for (final p in (j['pasadas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
        PasadaOcr(p['nombre'] as String, lineas(p['lineas']), (p['confianza'] as num?)?.toDouble()),
    ],
  );
}

void main() {
  final dir = Directory('test/cedulas_reales');
  final esperadoArchivo = File('${dir.path}/esperado.json');
  final hay = esperadoArchivo.existsSync();
  final esperado = hay ? jsonDecode(esperadoArchivo.readAsStringSync()) as Map<String, dynamic> : const <String, dynamic>{};

  group('documentos reales (servidor)', skip: hay ? false : 'sin test/cedulas_reales', () {
    for (final e in esperado.entries) {
      test(e.key, () {
        final archivo = File('${dir.path}/${e.key}.servidor.json');
        final r = ExtractorCostaRica().extraer(_lectura(jsonDecode(archivo.readAsStringSync()) as Map<String, dynamic>));
        final v = e.value as Map<String, dynamic>;
        // Solo campos y confianzas: los valores son datos personales y no van a ningún registro.
        final campos = {for (final c in r.campos.entries) c.key.name: c.value.confianza.toStringAsFixed(2)};
        // ignore: avoid_print
        print('${e.key}: ${r.identificacion} ${r.lado?.name} $campos');
        expect(r.identificacion, v['identificacion']);
        expect(r.lado?.name, v['lado']);
        for (final c in CampoDocumento.values) {
          if (v[c.name] == null) continue;
          expect(r.campos[c]?.valor, v[c.name], reason: c.name);
        }
      });
    }
  });
}
