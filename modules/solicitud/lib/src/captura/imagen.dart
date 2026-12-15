import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../extraccion/extractor.dart';

/// Lado mayor y calidad de las imágenes que se guardan y se envían.
const ladoMaximo = 1600;
const calidadJpeg = 75;
const ladoMiniatura = 400;

/// Versión para leer (OCR, códigos, rostro): más resolución y calidad que la que se guarda, porque
/// la compresión borra las letras pequeñas (MRZ) cuando el carnet ocupa poco de la foto. Vive solo
/// en memoria: nunca se guarda ni se envía para almacenar.
const ladoLectura = 2400;
const calidadLectura = 92;

@immutable
class ImagenProcesada {
  const ImagenProcesada({required this.jpeg, required this.miniatura, required this.sha256, required this.lectura});

  /// JPEG, lado mayor ≤ 1600, calidad 75, sin EXIF ni otros metadatos.
  final Uint8List jpeg;
  final Uint8List miniatura;

  /// JPEG para leer: lado mayor ≤ 2400, calidad 92, orientación aplicada y sin metadatos. Solo en
  /// memoria.
  final Uint8List lectura;

  /// SHA-256 (hex) de [jpeg]: el servidor lo verifica.
  final String sha256;
}

class ImagenInvalida implements Exception {
  @override
  String toString() => 'ImagenInvalida';
}

/// Comprime y limpia una imagen (en un isolate). Usa el paquete `image` (Dart puro): el mismo
/// resultado en Android y Windows. Formato JPEG: `image` no codifica WebP (ADR-016/solicitud.md).
Future<ImagenProcesada> procesarImagen(Uint8List original) => Isolate.run(() => procesarImagenSinc(original));

ImagenProcesada procesarImagenSinc(Uint8List original) {
  final decodificada = img.decodeImage(original);
  if (decodificada == null) throw ImagenInvalida();
  // Aplica la orientación del EXIF antes de descartarlo.
  final orientada = img.bakeOrientation(decodificada)
    ..exif = img.ExifData()
    ..iccProfile = null
    ..textData = null;
  img.Image reducir(img.Image i, int lado) {
    final mayor = i.width > i.height ? i.width : i.height;
    if (mayor <= lado) return i;
    final r = i.width >= i.height
        ? img.copyResize(i, width: lado, interpolation: img.Interpolation.average)
        : img.copyResize(i, height: lado, interpolation: img.Interpolation.average);
    r.exif = img.ExifData();
    return r;
  }

  final lectura = reducir(orientada, ladoLectura);
  final imagen = reducir(lectura, ladoMaximo);
  final jpeg = img.encodeJpg(imagen, quality: calidadJpeg);
  final mini = imagen.width >= imagen.height
      ? img.copyResize(imagen, width: ladoMiniatura)
      : img.copyResize(imagen, height: ladoMiniatura);
  mini.exif = img.ExifData();
  return ImagenProcesada(
    jpeg: jpeg,
    miniatura: img.encodeJpg(mini, quality: 60),
    sha256: sha256.convert(jpeg).toString(),
    lectura: img.encodeJpg(lectura, quality: calidadLectura),
  );
}

/// true si un JPEG trae EXIF, XMP o IPTC (misma regla que el servidor).
bool jpegTieneMetadatos(Uint8List b) {
  if (b.length < 4 || b[0] != 0xff || b[1] != 0xd8) return false;
  var i = 2;
  while (i + 4 <= b.length) {
    if (b[i] != 0xff) return false;
    final marcador = b[i + 1];
    if (marcador == 0xd9 || marcador == 0xda) return false;
    if (marcador >= 0xd0 && marcador <= 0xd7) {
      i += 2;
      continue;
    }
    final largo = (b[i + 2] << 8) | b[i + 3];
    if (marcador == 0xe1) {
      final cab = String.fromCharCodes(b.sublist(i + 4, (i + 4 + 29).clamp(0, b.length)));
      if (cab.startsWith('Exif') || cab.startsWith('http://ns.adobe.com/xap/1.0/')) return true;
    }
    if (marcador == 0xed) return true;
    i += 2 + largo;
  }
  return false;
}

/// Recorta el rostro del carnet para el avatar: un cuadrado centrado en la cara con margen,
/// reducido a [lado] px. Null si la caja no cae dentro de la imagen.
Future<Uint8List?> recortarRostro(Uint8List jpeg, RectanguloRostro r, {int lado = 192}) =>
    Isolate.run(() => recortarRostroSinc(jpeg, r, lado: lado));

Uint8List? recortarRostroSinc(Uint8List jpeg, RectanguloRostro r, {int lado = 192}) {
  final imagen = img.decodeJpg(jpeg);
  if (imagen == null || r.ancho <= 0 || r.alto <= 0) return null;
  final cx = r.x + r.ancho / 2;
  final cy = r.y + r.alto / 2;
  var mitad = (r.ancho > r.alto ? r.ancho : r.alto) * 0.7;
  mitad = [mitad, cx, cy, imagen.width - cx, imagen.height - cy].reduce((a, b) => a < b ? a : b);
  if (mitad < 8) return null;
  final recorte = img.copyCrop(
    imagen,
    x: (cx - mitad).round(),
    y: (cy - mitad).round(),
    width: (2 * mitad).round(),
    height: (2 * mitad).round(),
  );
  return img.encodeJpg(img.copyResize(recorte, width: lado, height: lado), quality: 85);
}
