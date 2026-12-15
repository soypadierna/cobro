import 'dart:io';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../extraccion/extractor.dart';
import '../preparacion/preparacion.dart';

/// Imagen recién capturada (bytes en memoria; nunca queda en la galería ni en carpetas públicas).
@immutable
class Captura {
  const Captura({required this.bytes, required this.origen, required this.capturadoAt});
  final Uint8List bytes;

  /// 'camara' | 'galeria'
  final String origen;
  final DateTime capturadoAt;
}

@immutable
class Gps {
  const Gps(this.lat, this.lon, this.precisionM);
  final double lat;
  final double lon;
  final double? precisionM;
}

/// De dónde salen las imágenes. Android: escáner de documentos de ML Kit (o cámara) y galería.
/// Windows: solo elegir un archivo.
abstract class FuenteCaptura {
  bool get puedeUsarCamara;
  Future<Captura?> tomarFoto();

  /// Hasta [maximo] imágenes de la galería o de archivos (vacío si se cancela).
  Future<List<Captura>> elegirImagenes(int maximo);
}

/// Copia temporal de image_picker: se lee y se borra si es de la app (Android/iOS).
Future<List<Captura>> _leerElegidas(List<XFile> f, int maximo, {required bool borrar}) async {
  final r = <Captura>[];
  for (final x in f.take(maximo)) {
    r.add(Captura(bytes: await x.readAsBytes(), origen: 'galeria', capturadoAt: DateTime.now().toUtc()));
  }
  if (borrar) {
    for (final x in f) {
      await _borrar(x.path);
    }
  }
  return r;
}

Future<List<XFile>> _elegir(int maximo, {bool metadatos = true}) async {
  final picker = ImagePicker();
  // pickMultiImage exige un límite de 2 o más.
  if (maximo <= 1) {
    final f = await picker.pickImage(source: ImageSource.gallery, requestFullMetadata: metadatos);
    return [?f];
  }
  return picker.pickMultiImage(limit: maximo, requestFullMetadata: metadatos);
}

/// Lee códigos y texto. Android: ML Kit en el equipo (sin conexión). Windows: servicio OCR del
/// servidor (Tesseract + zxing) a través de la API.
abstract class LectorDocumento {
  /// [alPaso] avisa cada paso real cuando empieza (para mostrarlo mientras se analiza).
  Future<LecturaDocumento> leer(Uint8List jpeg, {void Function(PasoLectura paso)? alPaso});
}

/// Pasos reales de una lectura. En el servidor códigos y texto van en una sola llamada.
enum PasoLectura { codigos, texto, codigosYTexto, rostro }

/// Carpeta privada de la app para temporales (se borran enseguida).
Future<Directory> _temporalPrivado() async {
  final d = Directory(p.join((await getApplicationCacheDirectory()).path, 'solicitud_tmp'));
  return d.create(recursive: true);
}

Future<void> _borrar(String? ruta) async {
  if (ruta == null) return;
  try {
    await File(ruta).delete();
  } on FileSystemException {
    // ya no existe
  }
}

class FuenteCapturaAndroid implements FuenteCaptura {
  @override
  bool get puedeUsarCamara => true;

  @override
  Future<Captura?> tomarFoto() async {
    // El escáner de documentos de ML Kit solo existe en Android: en iOS, la cámara del sistema.
    if (!Platform.isAndroid) return _camaraSimple();
    try {
      final escaner = DocumentScanner(
        options: DocumentScannerOptions(
          documentFormats: const {DocumentFormat.jpeg},
          mode: ScannerMode.full,
          pageLimit: 1,
          isGalleryImport: false,
        ),
      );
      try {
        final r = await escaner.scanDocument();
        final ruta = r.images?.firstOrNull;
        if (ruta == null) return null;
        final bytes = await File(ruta).readAsBytes();
        await _borrar(ruta);
        return Captura(bytes: bytes, origen: 'camara', capturadoAt: DateTime.now().toUtc());
      } finally {
        await escaner.close();
      }
    } on PlatformException catch (e) {
      // El usuario canceló, o el escáner no está disponible: cámara simple.
      if (e.code.toLowerCase().contains('cancel')) return null;
      return _camaraSimple();
    } on MissingPluginException {
      return _camaraSimple();
    }
  }

  Future<Captura?> _camaraSimple() async {
    final f = await ImagePicker().pickImage(source: ImageSource.camera, requestFullMetadata: false);
    if (f == null) return null;
    final bytes = await f.readAsBytes();
    await _borrar(f.path); // copia temporal en la caché de la app
    return Captura(bytes: bytes, origen: 'camara', capturadoAt: DateTime.now().toUtc());
  }

  @override
  Future<List<Captura>> elegirImagenes(int maximo) async =>
      // En Android/iOS son copias en la caché de la app: se borran.
      _leerElegidas(await _elegir(maximo, metadatos: false), maximo, borrar: true);
}

class FuenteCapturaEscritorio implements FuenteCaptura {
  @override
  bool get puedeUsarCamara => false;

  @override
  Future<Captura?> tomarFoto() async => null;

  @override
  Future<List<Captura>> elegirImagenes(int maximo) async =>
      // En escritorio los archivos son del usuario: se leen y no se tocan.
      _leerElegidas(await _elegir(maximo), maximo, borrar: false);
}

FuenteCaptura fuenteCapturaPlataforma() =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS) ? FuenteCapturaAndroid() : FuenteCapturaEscritorio();

/// De dónde salen las imágenes. Las pruebas de integración lo reemplazan (sin diálogo nativo).
final fuenteCapturaProvider = Provider<FuenteCaptura>((ref) => fuenteCapturaPlataforma());

class LectorMlKit implements LectorDocumento {
  @override
  Future<LecturaDocumento> leer(Uint8List jpeg, {void Function(PasoLectura paso)? alPaso}) async {
    final dir = await _temporalPrivado();
    final ruta = p.join(dir.path, '${const Uuid().v4()}.jpg');
    await File(ruta).writeAsBytes(jpeg, flush: true);
    final codigos = BarcodeScanner(formats: [BarcodeFormat.pdf417, BarcodeFormat.qrCode]);
    final texto = TextRecognizer(script: TextRecognitionScript.latin);
    // Solo la caja del rostro (para el avatar): sin puntos de referencia ni clasificación.
    final rostros = FaceDetector(options: FaceDetectorOptions(minFaceSize: 0.05));
    try {
      final imagen = InputImage.fromFilePath(ruta);
      alPaso?.call(PasoLectura.codigos);
      final barras = await codigos.processImage(imagen);
      alPaso?.call(PasoLectura.texto);
      final reconocido = await texto.processImage(imagen);
      alPaso?.call(PasoLectura.rostro);
      final caras = await rostros.processImage(imagen);
      final cara = caras.isEmpty
          ? null
          : caras.reduce((a, b) => a.boundingBox.width * a.boundingBox.height >= b.boundingBox.width * b.boundingBox.height ? a : b).boundingBox;
      final lineas = [
        for (final b in reconocido.blocks)
          for (final l in b.lines) LineaOcr(l.text, l.confidence),
      ];
      final confs = [for (final l in lineas) ?l.confianza];
      return LecturaDocumento(
        codigos: [
          for (final b in barras)
            if (b.rawValue != null) CodigoLeido(b.format.name, b.rawValue!),
        ],
        lineas: lineas,
        confianza: confs.isEmpty ? null : confs.reduce((a, b) => a + b) / confs.length,
        rostro: cara == null
            ? null
            : RectanguloRostro(cara.left.round(), cara.top.round(), cara.width.round(), cara.height.round()),
      );
    } finally {
      await codigos.close();
      await texto.close();
      await rostros.close();
      await _borrar(ruta);
    }
  }
}

/// Respuesta del servicio `ocr` (POST /m/solicitud/ocr) como [LecturaDocumento].
LecturaDocumento lecturaDesdeJson(Map<String, dynamic> r) {
  List<LineaOcr> lineas(Object? v) => [
    for (final l in (v as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
      LineaOcr(l['texto'] as String, (l['confianza'] as num?)?.toDouble()),
  ];
  return LecturaDocumento(
    codigos: [
      for (final c in (r['codigos'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
        CodigoLeido(c['formato'] as String, c['texto'] as String),
    ],
    lineas: lineas(r['lineas']),
    confianza: (r['confianza'] as num?)?.toDouble(),
    pasadas: [
      for (final p in (r['pasadas'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
        PasadaOcr(p['nombre'] as String? ?? '', lineas(p['lineas']), (p['confianza'] as num?)?.toDouble()),
    ],
    rostro: RectanguloRostro.desdeJson(r['rostro']),
  );
}

class LectorServidor implements LectorDocumento {
  LectorServidor(this.api);
  final ClienteApi api;

  @override
  Future<LecturaDocumento> leer(Uint8List jpeg, {void Function(PasoLectura paso)? alPaso}) async {
    alPaso?.call(PasoLectura.codigosYTexto);
    return lecturaDesdeJson(await api.enviarArchivo('POST', '/m/solicitud/ocr', jpeg, nombre: 'documento.jpg', mime: 'image/jpeg'));
  }
}

LectorDocumento lectorPlataforma(ClienteApi api) =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS) ? LectorMlKit() : LectorServidor(api);

/// Puntaje de texto legible con ML Kit (para orientar el documento): suma de la confianza de las
/// palabras de 3 o más letras o dígitos. El texto al revés casi no se lee, así que gana el derecho.
/// Mismo criterio que `_puntaje_texto` del servidor.
Future<double> puntajeTextoMlKit(Uint8List jpeg) async {
  final dir = await _temporalPrivado();
  final ruta = p.join(dir.path, '${const Uuid().v4()}.jpg');
  await File(ruta).writeAsBytes(jpeg, flush: true);
  final texto = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final r = await texto.processImage(InputImage.fromFilePath(ruta));
    var total = 0.0;
    for (final b in r.blocks) {
      for (final l in b.lines) {
        for (final e in l.elements) {
          if (e.text.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '').length < 3) continue;
          // iOS no da confianza por palabra: cuenta 1. El ángulo descarta el texto que ML Kit lee
          // aunque esté al revés.
          final angulo = (e.angle ?? 0).abs();
          if (angulo > 90) continue;
          total += e.confidence ?? 1;
        }
      }
    }
    return total;
  } finally {
    await texto.close();
    await _borrar(ruta);
  }
}

PreparadorDocumento preparadorPlataforma(ClienteApi api) =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS) ? PreparadorLocal(puntajeTextoMlKit) : PreparadorServidor(api);

/// Lector y preparador de la plataforma. Las pruebas los reemplazan.
final lectorDocumentoProvider = Provider<LectorDocumento>((ref) => lectorPlataforma(ref.read(clienteApiProvider)));
final preparadorDocumentoProvider = Provider<PreparadorDocumento>(
  (ref) => preparadorPlataforma(ref.read(clienteApiProvider)),
);

/// Ubicación actual si el usuario lo permite; null si no (nunca bloquea la captura).
Future<Gps?> ubicacionActual() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permiso = await Geolocator.checkPermission();
    if (permiso == LocationPermission.denied) permiso = await Geolocator.requestPermission();
    if (permiso == LocationPermission.denied || permiso == LocationPermission.deniedForever) return null;
    // En Android se usa el LocationManager del sistema: el proveedor de Play services abre en
    // cada captura el diálogo de "Precisión de la ubicación" de Google si está apagada.
    const limite = Duration(seconds: 10);
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: Platform.isAndroid
          ? AndroidSettings(accuracy: LocationAccuracy.high, timeLimit: limite, forceLocationManager: true)
          : const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: limite),
    );
    return Gps(pos.latitude, pos.longitude, pos.accuracy);
  } on Exception {
    return null;
  }
}
