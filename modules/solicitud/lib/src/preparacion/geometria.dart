import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dartcv4/dartcv.dart' as cv;

/// Detección y recorte del documento (tarjeta ID-1, 85,6 × 54 mm) con OpenCV. Mismo algoritmo y
/// mismos umbrales que `infra/ocr/preparacion.py` (ADR-021): si se cambia uno, se cambia el otro y
/// se vuelve a medir (`tool/precision`).
///
/// Corre en un isolate: sin Flutter ni plugins. La orientación (0° o 180°) la decide después quien
/// llama, por el texto que lea (ML Kit en el teléfono).

const razonId1 = 85.6 / 54.0;
const _ladoDeteccion = 800;
const _anchoMaximo = 2000;

/// Documento recortado y enderezado (lado largo horizontal), aún sin orientar.
class Recorte {
  const Recorte(this.jpeg, this.metodo);

  /// JPEG calidad 92, sin metadatos, lado largo ≤ 2000. Solo en memoria.
  final Uint8List jpeg;

  /// 'contorno' | 'completa' | 'contenido'
  final String metodo;
}

class ImagenNoLegible implements Exception {
  @override
  String toString() => 'ImagenNoLegible';
}

typedef _P = ({double x, double y});

/// Esquinas en orden: arriba-izquierda, arriba-derecha, abajo-derecha, abajo-izquierda.
List<_P> _ordenar(List<_P> p) {
  _P por(double Function(_P) f, bool mayor) => p.reduce((a, b) => (mayor ? f(b) > f(a) : f(b) < f(a)) ? b : a);
  return [
    por((q) => q.x + q.y, false),
    por((q) => q.y - q.x, false),
    por((q) => q.x + q.y, true),
    por((q) => q.y - q.x, true),
  ];
}

List<_P> _puntos2f(cv.VecPoint2f v) => [for (final q in v) (x: q.x, y: q.y)];

cv.VecPoint _casco(cv.VecPoint c) => cv.VecPoint.fromMat(cv.convexHull(c));

Iterable<cv.Mat> _mapas(cv.Mat red) sync* {
  final gris = cv.cvtColor(red, cv.COLOR_BGR2GRAY);
  final suave = cv.gaussianBlur(gris, (5, 5), 0);
  final k = cv.getStructuringElement(cv.MORPH_RECT, (5, 5));
  final k3 = cv.getStructuringElement(cv.MORPH_RECT, (3, 3));
  for (final (bajo, alto) in [(20.0, 60.0), (40.0, 120.0), (75.0, 200.0)]) {
    yield cv.morphologyEx(cv.dilate(cv.canny(suave, bajo, alto), k3), cv.MORPH_CLOSE, k, iterations: 2);
  }
  final hsv = cv.cvtColor(red, cv.COLOR_BGR2HSV);
  final lab = cv.cvtColor(red, cv.COLOR_BGR2Lab);
  final canalesHsv = cv.split(hsv);
  final canalesLab = cv.split(lab);
  for (final canal in [suave, canalesHsv[1], canalesLab[0], canalesLab[2]]) {
    final (_, umbral) = cv.threshold(cv.gaussianBlur(canal, (7, 7), 0), 0, 255, cv.THRESH_BINARY + cv.THRESH_OTSU);
    for (final mapa in [umbral, cv.bitwiseNOT(umbral)]) {
      yield cv.morphologyEx(mapa, cv.MORPH_OPEN, k, iterations: 2);
    }
  }
}

List<_P>? _porContorno(cv.Mat red) {
  final h = red.rows, w = red.cols;
  final areaImg = (h * w).toDouble();
  (double, List<_P>)? mejor;
  for (final mapa in _mapas(red)) {
    final (contornos, _) = cv.findContours(mapa, cv.RETR_LIST, cv.CHAIN_APPROX_SIMPLE);
    for (final c in contornos) {
      final area = cv.contourArea(c);
      if (area < 0.06 * areaImg || area > 0.97 * areaImg) continue;
      final casco = _casco(c);
      final rect = cv.minAreaRect(casco);
      final rw = rect.size.width, rh = rect.size.height;
      if (math.min(rw, rh) < 1) continue;
      final razon = math.max(rw, rh) / math.min(rw, rh);
      final rectangularidad = cv.contourArea(casco) / (rw * rh);
      if (rectangularidad < 0.85 || razon <= 1.35 || razon >= 1.85) continue;
      // El marco de la foto (o una mesa que llena la imagen) toca dos o más bordes: no es la tarjeta.
      final b = cv.boundingRect(casco);
      final margen = 0.015 * math.max(w, h);
      final toca = [b.x <= margen, b.y <= margen, b.x + b.width >= w - margen, b.y + b.height >= h - margen]
          .where((t) => t)
          .length;
      if (toca >= 2) continue;
      final puntaje = 2 * rectangularidad - 3 * (razon - razonId1).abs() + area / areaImg;
      if (mejor != null && puntaje <= mejor.$1) continue;
      final perimetro = cv.arcLength(casco, true);
      final areaCasco = cv.contourArea(casco);
      // Candidatos: las aproximaciones de 4 lados y el rectángulo mínimo. Gana el que mejor calza con
      // el casco (IoU): una esquina mal puesta deja fuera un trozo de la tarjeta, y el rectángulo
      // mínimo de una tarjeta en perspectiva agrega fondo y la deforma.
      final candidatos = <cv.VecPoint>[
        for (final eps in [0.015, 0.02, 0.03, 0.04, 0.06])
          if (cv.approxPolyDP(casco, eps * perimetro, true) case final a when a.length == 4) a,
        cv.VecPoint.fromList([for (final q in cv.boxPoints(rect)) cv.Point(q.x.round(), q.y.round())]),
      ];
      (double, cv.VecPoint)? elegido;
      for (final q in candidatos) {
        final (interseccion, _) = cv.intersectConvexConvex(q, casco);
        final iou = interseccion / (cv.contourArea(q) + areaCasco - interseccion);
        if (elegido == null || iou > elegido.$1) elegido = (iou, q);
      }
      mejor = (puntaje, _ordenar([for (final q in elegido!.$2) (x: q.x.toDouble(), y: q.y.toDouble())]));
    }
  }
  return mejor?.$2;
}

/// Plan B sin borde visible: el rectángulo mínimo del bloque de contenido (texto, foto) más grande.
List<_P>? _porContenido(cv.Mat red) {
  final h = red.rows, w = red.cols;
  final bordes = cv.canny(cv.gaussianBlur(cv.cvtColor(red, cv.COLOR_BGR2GRAY), (3, 3), 0), 30, 90);
  // Fuera: trazos finos y largos (rayas del papel, bordes de la mesa) y lo que toca el marco de la
  // foto. Una apertura con un elemento largo borraría también las líneas de texto.
  final etiquetas = cv.Mat.empty(), datos = cv.Mat.empty(), centros = cv.Mat.empty();
  final n = cv.connectedComponentsWithStats(bordes, etiquetas, datos, centros, 8, cv.MatType.CV_32S, -1);
  final fuera = List<bool>.filled(n, false);
  for (var i = 1; i < n; i++) {
    final x = datos.at<int>(i, 0), y = datos.at<int>(i, 1), bw = datos.at<int>(i, 2), bh = datos.at<int>(i, 3);
    final fino = (bh <= 4 && bw >= 0.04 * w) || (bw <= 4 && bh >= 0.04 * h);
    if (fino || x <= 1 || y <= 1 || x + bw >= w - 1 || y + bh >= h - 1) fuera[i] = true;
  }
  final px = bordes.data;
  final et = Int32List.view(etiquetas.data.buffer, etiquetas.data.offsetInBytes, h * w);
  for (var i = 0; i < px.length; i++) {
    if (px[i] != 0 && fuera[et[i]]) px[i] = 0;
  }
  final k = math.max(9, (math.max(h, w) * 0.03).toInt());
  final masa = cv.morphologyEx(bordes, cv.MORPH_CLOSE, cv.getStructuringElement(cv.MORPH_RECT, (k, k)), iterations: 2);
  final (todos, _) = cv.findContours(masa, cv.RETR_EXTERNAL, cv.CHAIN_APPROX_SIMPLE);
  final contornos = [
    for (final c in todos)
      if (cv.contourArea(c) > 0.003 * h * w) c,
  ]..sort((a, b) => cv.contourArea(b).compareTo(cv.contourArea(a)));
  if (contornos.isEmpty) return null;
  // El bloque mayor más los que quedan a menos de 2k de él (la tarjeta), no los restos sueltos.
  final union = [contornos.first];
  final b0 = cv.boundingRect(contornos.first);
  var x0 = b0.x, y0 = b0.y, x1 = b0.x + b0.width, y1 = b0.y + b0.height;
  final resto = contornos.sublist(1);
  var cambio = true;
  while (cambio) {
    cambio = false;
    for (final c in [...resto]) {
      final b = cv.boundingRect(c);
      if (b.x <= x1 + 2 * k && b.x + b.width >= x0 - 2 * k && b.y <= y1 + 2 * k && b.y + b.height >= y0 - 2 * k) {
        union.add(c);
        resto.remove(c);
        cambio = true;
        x0 = math.min(x0, b.x);
        y0 = math.min(y0, b.y);
        x1 = math.max(x1, b.x + b.width);
        y1 = math.max(y1, b.y + b.height);
      }
    }
  }
  final puntos = cv.VecPoint.fromList([
    for (final c in union) ...c,
  ]);
  if (cv.contourArea(_casco(puntos)) < 0.08 * h * w) return null;
  final r = cv.minAreaRect(puntos);
  var rw = r.size.width, rh = r.size.height, angulo = r.angle;
  if (rw < rh) (rw, rh, angulo) = (rh, rw, angulo + 90);
  rw *= 1.06; // el contenido no llega al borde de la tarjeta
  rh *= 1.06;
  if (rw / rh < razonId1) {
    rw = rh * razonId1;
  } else {
    rh = rw / razonId1;
  }
  return _ordenar(_puntos2f(cv.boxPoints(cv.RotatedRect(r.center, (rw, rh), angulo))));
}

double _dist(_P a, _P b) => math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));

/// Etapas de la preparación, en el orden en que ocurren (la vista previa las muestra).
enum EtapaPreparacion { bordes, recorte, orientacion }

/// Detecta, recorta y endereza el documento. Null si no hay nada con forma de tarjeta.
/// La orientación de la foto se ignora (EXIF incluido): la decide el contenido.
/// [alEtapa] avisa al empezar la detección de bordes y el recorte.
Recorte? recortarDocumento(Uint8List original, {void Function(EtapaPreparacion etapa)? alEtapa}) {
  alEtapa?.call(EtapaPreparacion.bordes);
  final img = cv.imdecode(original, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
  if (img.isEmpty) throw ImagenNoLegible();
  final altoImg = img.rows, anchoImg = img.cols;
  final escala = _ladoDeteccion / math.max(altoImg, anchoImg);
  final red = cv.resize(img, ((anchoImg * escala).toInt(), (altoImg * escala).toInt()), interpolation: cv.INTER_AREA);

  var metodo = 'contorno';
  var cuad = _porContorno(red);
  if (cuad == null) {
    // Ya recortada (escáner de documentos del sistema): toda la imagen tiene la proporción ID-1.
    final razon = math.max(anchoImg, altoImg) / math.min(anchoImg, altoImg);
    if ((razon - razonId1).abs() < 0.035) {
      metodo = 'completa';
      final w = (red.cols - 1).toDouble(), h = (red.rows - 1).toDouble();
      cuad = [(x: 0, y: 0), (x: w, y: 0), (x: w, y: h), (x: 0, y: h)];
    } else {
      metodo = 'contenido';
      cuad = _porContenido(red);
    }
  }
  if (cuad == null) return null;
  alEtapa?.call(EtapaPreparacion.recorte);

  var q = [for (final p in cuad) (x: p.x / escala, y: p.y / escala)];
  final anchoQ = math.max(_dist(q[1], q[0]), _dist(q[2], q[3]));
  final altoQ = math.max(_dist(q[3], q[0]), _dist(q[2], q[1]));
  if (altoQ > anchoQ) q = [...q.sublist(1), q.first]; // lado largo horizontal
  final ancho = math.min(_anchoMaximo, math.max(anchoQ, altoQ)).toInt();
  final alto = (ancho / razonId1).round();
  final origen = cv.VecPoint2f.fromList([for (final p in q) cv.Point2f(p.x, p.y)]);
  final destino = cv.VecPoint2f.fromList([
    cv.Point2f(0, 0),
    cv.Point2f(ancho - 1.0, 0),
    cv.Point2f(ancho - 1.0, alto - 1.0),
    cv.Point2f(0, alto - 1.0),
  ]);
  final m = cv.getPerspectiveTransform2f(origen, destino);
  final plano = cv.warpPerspective(img, m, (ancho, alto), flags: cv.INTER_CUBIC);
  final (ok, jpeg) = cv.imencode('.jpg', plano, params: cv.VecI32.fromList([cv.IMWRITE_JPEG_QUALITY, 92]));
  if (!ok) throw ImagenNoLegible();
  return Recorte(jpeg, metodo);
}

/// Gira 180° un JPEG (calidad 92).
Uint8List girar180(Uint8List jpeg) {
  final img = cv.imdecode(jpeg, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
  final (_, r) = cv.imencode('.jpg', cv.rotate(img, cv.ROTATE_180), params: cv.VecI32.fromList([cv.IMWRITE_JPEG_QUALITY, 92]));
  return r;
}
