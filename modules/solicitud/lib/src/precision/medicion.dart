// Medición de acierto por campo con un set de documentos reales (ADR-021). Solo para desarrollo:
// no la exporta package:solicitud/solicitud.dart. El reporte trae nombres de campo, conteos y
// porcentajes; nunca valores.
import 'dart:typed_data';

import '../captura/captura.dart';
import '../extraccion/extractor.dart';
import '../preparacion/preparacion.dart';

const _campos = ['cedula', 'nombres', 'apellidos', 'fechaNacimiento'];

String _normal(String campo, String v) {
  final t = v.trim().replaceAll(RegExp(r'\s+'), ' ');
  return campo == 'cedula' ? t.replaceAll(RegExp(r'[^0-9A-Za-z]'), '') : t.toUpperCase();
}

/// Forma de un fallo sin mostrar valores: palabras o caracteres leídos frente a los esperados y
/// cuántas palabras esperadas aparecen en lo leído.
String _forma(String campo, String leido, String esperado) {
  if (campo == 'cedula' || campo == 'fechaNacimiento') {
    return '${_normal(campo, leido).length}/${_normal(campo, esperado).length} caracteres';
  }
  final l = _normal(campo, leido).split(' '), e = _normal(campo, esperado).split(' ');
  return '${l.length}/${e.length} palabras, ${e.where(l.contains).length} coinciden';
}

/// Conteo de un campo: acierto (valor igual), aceptado sin revisar (acierto y confianza ≥ umbral)
/// y "falso seguro" (valor distinto con confianza ≥ umbral: el peor caso).
class _Conteo {
  int total = 0;
  int aciertos = 0;
  int sinRevisar = 0;
  int falsoSeguro = 0;
  void sumar({required bool acierto, required bool seguro}) {
    total++;
    if (acierto) aciertos++;
    if (acierto && seguro) sinRevisar++;
    if (!acierto && seguro) falsoSeguro++;
  }

  String pct(int n) => total == 0 ? '-' : '${(100 * n / total).toStringAsFixed(0)} %';
}

/// Lee cada imagen de [esperado] con [lector] por el mismo camino que la app y devuelve el
/// reporte en Markdown. [esperado] va de id de imagen a lo esperado: documento (agrupa frente y
/// reverso), identificacion, lado, cedula, nombres, apellidos, fechaNacimiento y pais (opcional).
/// Con [preparador], cada imagen se prepara antes de leerla (como en la app desde ADR-021); sin él
/// se lee la foto tal cual.
Future<String> medirPrecision({
  required Map<String, dynamic> esperado,
  required Future<Uint8List> Function(String id) imagen,
  required LectorDocumento lector,
  PreparadorDocumento? preparador,
  required String etiqueta,
  required String camino,
}) async {
  final porImagen = {
    for (final c in [..._campos, 'identificacion', 'lado']) c: _Conteo(),
  };
  final porDocumento = {
    for (final c in [..._campos, 'identificacion']) c: _Conteo(),
  };
  final fallos = <String>[];
  final resultados = <String, ResultadoExtraccion>{};

  for (final e in esperado.entries) {
    final v = e.value as Map<String, dynamic>;
    final original = await imagen(e.key);
    Uint8List? analisis = original;
    if (preparador != null) {
      try {
        analisis = (await preparador.preparar(original)).jpeg;
      } on DocumentoNoDetectado {
        analisis = null;
      }
    }
    final r = analisis == null
        ? const ResultadoExtraccion()
        : extractorPara(v['pais'] as String? ?? 'CR').extraer(await lector.leer(analisis));
    if (analisis == null) fallos.add('${e.key}: documento no detectado');
    resultados[e.key] = r;
    final malos = <String>[];
    for (final c in _campos) {
      final x = r.campos[CampoDocumento.values.byName(c)];
      final ok = x != null && _normal(c, x.valor) == _normal(c, v[c] as String);
      porImagen[c]!.sumar(acierto: ok, seguro: x != null && x.confianza >= umbralConfianza);
      if (!ok) malos.add(x == null ? '$c (vacío)' : '$c (${_forma(c, x.valor, v[c] as String)})');
    }
    final okId = r.identificacion == v['identificacion'];
    porImagen['identificacion']!.sumar(acierto: okId, seguro: r.identificacion != null);
    if (!okId) malos.add('identificacion');
    final okLado = r.lado?.name == v['lado'];
    porImagen['lado']!.sumar(acierto: okLado, seguro: r.lado != null);
    if (!okLado) malos.add('lado');
    if (malos.isNotEmpty) fallos.add('${e.key}: ${malos.join(', ')}');
  }

  // Por documento: se combinan sus imágenes como en la pantalla (gana la mayor confianza).
  final documentos = <String, List<String>>{};
  for (final e in esperado.entries) {
    documentos.putIfAbsent((e.value as Map<String, dynamic>)['documento'] as String, () => []).add(e.key);
  }
  for (final d in documentos.entries) {
    final v = esperado[d.value.first] as Map<String, dynamic>;
    for (final c in _campos) {
      ValorExtraido? mejor;
      for (final id in d.value) {
        final x = resultados[id]!.campos[CampoDocumento.values.byName(c)];
        if (x != null && (mejor == null || x.confianza > mejor.confianza)) mejor = x;
      }
      // Frente y reverso con números distintos: la pantalla no deja seguir (P8), nunca es seguro.
      final numeros = {
        for (final id in d.value) ?resultados[id]!.campos[CampoDocumento.cedula]?.valor.replaceAll(RegExp(r'\D'), ''),
      };
      final cruzado = c != 'cedula' || numeros.length <= 1;
      final ok = mejor != null && _normal(c, mejor.valor) == _normal(c, v[c] as String);
      porDocumento[c]!.sumar(acierto: ok, seguro: cruzado && mejor != null && mejor.confianza >= umbralConfianza);
      if (!ok) fallos.add('documento ${d.key}: $c');
    }
    final ids = {for (final id in d.value) ?resultados[id]!.identificacion};
    final okId = ids.length == 1 && ids.single == v['identificacion'];
    porDocumento['identificacion']!.sumar(acierto: okId, seguro: ids.length == 1);
    if (!okId) fallos.add('documento ${d.key}: identificacion');
  }

  String tabla(String titulo, Map<String, _Conteo> m) {
    final b = StringBuffer(
      '### $titulo\n\n| Campo | Acierto | Sin revisar | Falso seguro | n |\n|---|---|---|---|---|\n',
    );
    for (final e in m.entries) {
      final c = e.value;
      b.writeln('| ${e.key} | ${c.pct(c.aciertos)} | ${c.pct(c.sinRevisar)} | ${c.pct(c.falsoSeguro)} | ${c.total} |');
    }
    return b.toString();
  }

  return (StringBuffer()
        ..writeln('# Precisión — $etiqueta (${DateTime.now().toIso8601String()})\n')
        ..writeln('Camino: $camino.\n')
        ..writeln(tabla('Por documento (frente + reverso combinados)', porDocumento))
        ..writeln(tabla('Por imagen', porImagen))
        ..writeln('### Fallos (solo campos)\n')
        ..writeln(fallos.isEmpty ? '- ninguno' : fallos.map((f) => '- $f').join('\n')))
      .toString();
}
