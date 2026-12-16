import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:dartcv4/dartcv.dart' as cv;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../preparacion/geometria.dart' show razonId1;
import 'escaneo.dart';

/// Cámara trasera en vivo para el escaneo (ADR-026), con el plugin `camera` (CameraX en Android).
/// Sin audio. Cada fotograma se reduce y se mide con OpenCV en un isolate; mientras se mide uno,
/// los demás se descartan. Las fotos se leen en memoria y el archivo temporal se borra enseguida
/// (P5: nada queda en el equipo).
class CamaraAndroid implements CamaraEnVivo {
  CameraController? _c;
  final _medidas = StreamController<MedidaFotograma>.broadcast();
  bool _midiendo = false;
  bool _transmitiendo = false;
  double _zoomMaximo = 1;

  @override
  Stream<MedidaFotograma> get medidas => _medidas.stream;

  @override
  Future<void> iniciar() async {
    try {
      final camaras = await availableCameras();
      final trasera = camaras.where((c) => c.lensDirection == CameraLensDirection.back).firstOrNull ?? camaras.firstOrNull;
      if (trasera == null) throw CamaraNoDisponible();
      final c = CameraController(
        trasera,
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await c.initialize();
      await c.setFlashMode(FlashMode.off);
      _zoomMaximo = await c.getMaxZoomLevel();
      _c = c;
      await _transmitir();
    } on CameraException {
      throw CamaraNoDisponible();
    }
  }

  Future<void> _transmitir() async {
    final c = _c;
    if (c == null || _transmitiendo) return;
    _transmitiendo = true;
    await c.startImageStream(_alFotograma);
  }

  void _alFotograma(CameraImage img) {
    if (_midiendo || _medidas.isClosed) return;
    _midiendo = true;
    final plano = img.planes.first;
    final datos = (y: Uint8List.fromList(plano.bytes), ancho: img.width, alto: img.height, fila: plano.bytesPerRow);
    unawaited(
      Isolate.run(() => medirFotograma(datos.y, datos.ancho, datos.alto, datos.fila))
          .then((m) {
            if (!_medidas.isClosed) _medidas.add(m);
          })
          .catchError((Object _) {})
          .whenComplete(() => _midiendo = false),
    );
  }

  @override
  Future<Uint8List> capturar() async {
    final c = _c!;
    if (_transmitiendo) {
      await c.stopImageStream();
      _transmitiendo = false;
    }
    try {
      final f = await c.takePicture();
      final bytes = await f.readAsBytes();
      try {
        await File(f.path).delete();
      } on FileSystemException {
        // ya no existe
      }
      return bytes;
    } finally {
      await _transmitir();
    }
  }

  @override
  Future<void> zoom(double factor) async {
    final c = _c;
    if (c == null) return;
    await c.setZoomLevel(math.min(factor, _zoomMaximo).clamp(1, _zoomMaximo).toDouble());
  }

  @override
  Widget vista() {
    final c = _c;
    if (c == null || !c.value.isInitialized) return const SizedBox.expand();
    // Llena el área (recorta lo que sobra), como la vista de cámara del sistema.
    final tam = c.value.previewSize;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          // previewSize viene en horizontal: en vertical se invierte.
          width: tam?.height ?? 1,
          height: tam?.width ?? 1,
          child: CameraPreview(c),
        ),
      ),
    );
  }

  @override
  Future<void> cerrar() async {
    final c = _c;
    _c = null;
    await _medidas.close();
    if (c == null) return;
    if (_transmitiendo) {
      try {
        await c.stopImageStream();
      } on CameraException {
        // ya detenida
      }
    }
    await c.dispose();
  }
}

/// Lado largo de la imagen reducida que se mide.
const _ladoMedida = 320;

/// Mide un fotograma (plano Y de YUV420: gris). Corre en un isolate: sin Flutter ni plugins.
/// Busca la tarjeta (cuadrilátero con la proporción ID-1 que no toque los bordes) y, dentro de
/// ella, la nitidez (varianza del laplaciano), el reflejo (píxeles quemados) y el brillo.
MedidaFotograma medirFotograma(Uint8List y, int ancho, int alto, int fila) {
  final paso = math.max(1, (math.max(ancho, alto) / _ladoMedida).ceil());
  final w = ancho ~/ paso, h = alto ~/ paso;
  final reducida = Uint8List(w * h);
  for (var j = 0; j < h; j++) {
    final base = j * paso * fila;
    for (var i = 0; i < w; i++) {
      reducida[j * w + i] = y[base + i * paso];
    }
  }
  final gris = cv.Mat.fromList(h, w, cv.MatType.CV_8UC1, reducida);
  final bordes = cv.dilate(
    cv.canny(cv.gaussianBlur(gris, (5, 5), 0), 40, 120),
    cv.getStructuringElement(cv.MORPH_RECT, (3, 3)),
  );
  final (contornos, _) = cv.findContours(bordes, cv.RETR_EXTERNAL, cv.CHAIN_APPROX_SIMPLE);
  final areaImg = (w * h).toDouble();
  (double, cv.RotatedRect, cv.Rect)? mejor;
  for (final c in contornos) {
    final casco = cv.VecPoint.fromMat(cv.convexHull(c));
    final area = cv.contourArea(casco);
    if (area < 0.08 * areaImg) continue;
    final rect = cv.minAreaRect(casco);
    final rw = rect.size.width, rh = rect.size.height;
    if (math.min(rw, rh) < 1) continue;
    final razon = math.max(rw, rh) / math.min(rw, rh);
    if (area / (rw * rh) < 0.85 || (razon - razonId1).abs() > 0.3) continue;
    final b = cv.boundingRect(casco);
    // Completa: no toca ningún borde del fotograma.
    if (b.x <= 1 || b.y <= 1 || b.x + b.width >= w - 1 || b.y + b.height >= h - 1) continue;
    if (mejor == null || area > mejor.$1) mejor = (area, rect, b);
  }
  if (mejor == null) return const MedidaFotograma(documento: false);
  final (area, rect, b) = mejor;
  final zona = gris.region(b);
  final (_, desviacion) = cv.meanStdDev(cv.laplacian(zona, cv.MatType.CV_64F));
  final brillo = cv.mean(zona).val1;
  final (_, quemados) = cv.threshold(zona, 245, 255, cv.THRESH_BINARY);
  final reflejo = cv.countNonZero(quemados) / (b.width * b.height);
  // Inclinación respecto del eje más cercano (la tarjeta puede estar a lo largo o a lo ancho).
  final angulo = rect.angle.abs() % 90;
  final inclinacion = math.min(angulo, 90 - angulo);
  final esquinas = [b.x / w, b.y / h, (b.x + b.width) / w, (b.y + b.height) / h];
  return MedidaFotograma(
    documento: true,
    area: area / areaImg,
    nitidez: desviacion.val1 * desviacion.val1,
    reflejo: reflejo,
    brillo: brillo,
    inclinacion: inclinacion,
    esquinas: esquinas,
  );
}
