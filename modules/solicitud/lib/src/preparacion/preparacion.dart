import 'dart:convert';
import 'dart:isolate';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter/foundation.dart';

import 'geometria.dart';

export 'geometria.dart' show EtapaPreparacion;

/// Foto del documento lista para analizar (ADR-021): recortada al contorno, con la perspectiva
/// corregida y orientada por su contenido. Reemplaza a la original, que no se guarda en ningún lado.
@immutable
class DocumentoPreparado {
  const DocumentoPreparado({required this.jpeg, required this.metodo, required this.rotacion});

  /// JPEG calidad 92, resolución completa (lado largo ≤ 2000), sin metadatos. Solo en memoria
  /// hasta que se analiza; lo que se guarda es su versión comprimida.
  final Uint8List jpeg;

  /// 'contorno' | 'completa' | 'contenido'
  final String metodo;

  /// 0 | 180
  final int rotacion;
}

/// No hay una tarjeta con texto legible en la foto: no se puede usar.
class DocumentoNoDetectado implements Exception {
  @override
  String toString() => 'DocumentoNoDetectado';
}

abstract class PreparadorDocumento {
  /// Lanza [DocumentoNoDetectado] o [ImagenNoLegible]. [alEtapa] avisa cada etapa real al empezar.
  Future<DocumentoPreparado> preparar(Uint8List original, {void Function(EtapaPreparacion etapa)? alEtapa});
}

/// Puntaje de "texto legible" de una imagen: más alto cuanto más texto se lee bien.
typedef PuntajeTexto = Future<double> Function(Uint8List jpeg);

/// Mínimo de puntaje para considerar que hay un documento (mismo valor que el servidor).
const puntajeMinimo = 3.0;

/// Android e iOS: OpenCV en el equipo (sin conexión) y la orientación por el texto que lee ML Kit.
class PreparadorLocal implements PreparadorDocumento {
  PreparadorLocal(this.puntaje);
  final PuntajeTexto puntaje;

  @override
  Future<DocumentoPreparado> preparar(Uint8List original, {void Function(EtapaPreparacion etapa)? alEtapa}) async {
    final recorte = alEtapa == null
        ? await Isolate.run(() => recortarDocumento(original))
        : await _recortarConEtapas(original, alEtapa);
    if (recorte == null) throw DocumentoNoDetectado();
    alEtapa?.call(EtapaPreparacion.orientacion);
    final derecho = await puntaje(recorte.jpeg);
    final volteado = await Isolate.run(() => girar180(recorte.jpeg));
    final girado = await puntaje(volteado);
    if (derecho < puntajeMinimo && girado < puntajeMinimo) throw DocumentoNoDetectado();
    return girado > derecho
        ? DocumentoPreparado(jpeg: volteado, metodo: recorte.metodo, rotacion: 180)
        : DocumentoPreparado(jpeg: recorte.jpeg, metodo: recorte.metodo, rotacion: 0);
  }
}

/// Windows: la preparación corre en el servicio `ocr` del servidor (mismo algoritmo).
class PreparadorServidor implements PreparadorDocumento {
  PreparadorServidor(this.api);
  final ClienteApi api;

  @override
  Future<DocumentoPreparado> preparar(Uint8List original, {void Function(EtapaPreparacion etapa)? alEtapa}) async {
    // El servidor no informa el avance: se muestra la primera etapa mientras responde.
    alEtapa?.call(EtapaPreparacion.bordes);
    final Map<String, dynamic> r;
    try {
      r = await api.enviarArchivo('POST', '/m/solicitud/preparar', original, nombre: 'documento.jpg', mime: mimeImagen(original));
    } on ErrorApi catch (e) {
      if (e.codigo == 'documento_no_detectado') throw DocumentoNoDetectado();
      if (e.codigo == 'tipo_no_permitido') throw ImagenNoLegible();
      rethrow;
    }
    return DocumentoPreparado(
      jpeg: base64.decode(r['imagen'] as String),
      metodo: r['metodo'] as String,
      rotacion: (r['rotacion'] as num).toInt(),
    );
  }
}

/// Recorta en otro isolate y reenvía sus etapas (un solo decodificado de la foto).
Future<Recorte?> _recortarConEtapas(Uint8List original, void Function(EtapaPreparacion etapa) alEtapa) async {
  final puerto = ReceivePort();
  try {
    await Isolate.spawn(_trabajoRecorte, (puerto.sendPort, original), onError: puerto.sendPort, errorsAreFatal: true);
    await for (final m in puerto) {
      switch (m) {
        case int():
          alEtapa(EtapaPreparacion.values[m]);
        case ('ok', final Recorte? r):
          return r;
        case ('ilegible', _):
          throw ImagenNoLegible();
        default:
          throw StateError('recorte: $m');
      }
    }
    throw StateError('recorte sin respuesta');
  } finally {
    puerto.close();
  }
}

void _trabajoRecorte((SendPort, Uint8List) args) {
  final (puerto, original) = args;
  try {
    final r = recortarDocumento(original, alEtapa: (e) => puerto.send(e.index));
    puerto.send(('ok', r));
  } on ImagenNoLegible {
    puerto.send(('ilegible', null));
  }
}

/// MIME por la firma de los bytes (JPEG, PNG o WebP; lo demás se manda como JPEG y el servidor lo
/// rechaza).
String mimeImagen(Uint8List b) {
  if (b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4e && b[3] == 0x47) return 'image/png';
  if (b.length > 12 && b[0] == 0x52 && b[1] == 0x49 && b[8] == 0x57 && b[9] == 0x45) return 'image/webp';
  return 'image/jpeg';
}
