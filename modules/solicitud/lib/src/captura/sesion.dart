
import 'package:cobro_core/cobro_core.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../extraccion/extractor.dart';
import '../preparacion/geometria.dart' show ImagenNoLegible;
import '../preparacion/preparacion.dart';
import '../servicio.dart';
import 'captura.dart';
import 'imagen.dart' show ImagenInvalida;

/// Etapa de una imagen del documento. Las de preparación y lectura son las reales del pipeline
/// (se muestran mientras ocurren, sin tiempos inventados).
enum EtapaImagen { bordes, recorte, orientacion, lectura, lista, sinDocumento, ilegible, sinConexion }

/// Una imagen del documento recién capturada. La original vive solo en memoria mientras dura la
/// vista previa (P5): no se guarda en ningún lado.
class ImagenDocumento {
  ImagenDocumento(this.captura) : id = const Uuid().v7(), ladoFijo = null, aviso = null, guardada = false;

  /// Imagen ya guardada (procesada) que se vuelve a mostrar desde el paso 1. [aviso]: el problema
  /// que el paso 1 encontró en ella.
  ImagenDocumento.guardada({required this.id, required Uint8List jpeg, required this.ladoFijo, this.aviso})
    : captura = Captura(bytes: jpeg, origen: 'galeria', capturadoAt: DateTime.now().toUtc()),
      guardada = true {
    preparada = DocumentoPreparado(jpeg: jpeg, metodo: 'guardada', rotacion: 0);
    etapa = EtapaImagen.lista;
  }

  final String id;
  final Captura captura;
  final LadoDocumento? ladoFijo;
  final String? aviso;
  final bool guardada;
  EtapaImagen etapa = EtapaImagen.bordes;
  DocumentoPreparado? preparada;

  /// Null si no se pudo leer (los datos se escriben a mano en el paso 1).
  LecturaDocumento? lectura;
  ResultadoExtraccion? resultado;

  bool get analizando => etapa.index < EtapaImagen.lista.index;
  bool get fallida => etapa.index > EtapaImagen.lista.index;
  LadoDocumento? get lado =>
      ladoFijo ?? (lectura == null || resultado == null ? null : ladoPorContenido(lectura!, resultado!));

  /// Lo que se ve mientras se analiza: la foto tal como se subió (nunca la de una guardada).
  Uint8List? get original => guardada ? null : captura.bytes;
}

/// Imágenes del documento de una captura: se preparan y se leen una tras otra.
class SesionCaptura extends ChangeNotifier {
  SesionCaptura({required this.cfg, required this.preparador, required this.lector, this.tipoFijo});
  final ConfigSolicitud cfg;

  /// Tipo de identificación ya conocido (imágenes guardadas, que no se vuelven a leer).
  final String? tipoFijo;
  final PreparadorDocumento preparador;
  final LectorDocumento lector;
  final List<ImagenDocumento> imagenes = [];
  Future<void> _cola = Future.value();
  bool _cerrada = false;

  void agregar(List<Captura> capturas) {
    for (final c in capturas) {
      final i = ImagenDocumento(c);
      imagenes.add(i);
      _cola = _cola.then((_) => _analizar(i));
    }
    notifyListeners();
  }

  /// Imágenes ya preparadas y leídas (las del escaneo, ADR-026): no se vuelven a analizar.
  void agregarProcesadas(List<ImagenDocumento> listas) {
    imagenes.addAll(listas);
    notifyListeners();
  }

  /// Imágenes ya guardadas: se muestran sin volver a analizarlas.
  void agregarGuardadas(List<ImagenDocumento> guardadas) {
    imagenes.addAll(guardadas);
    notifyListeners();
  }

  /// Cambia una imagen por otra captura (repetir la foto).
  ImagenDocumento reemplazar(ImagenDocumento vieja, Captura captura) {
    final nueva = ImagenDocumento(captura);
    final i = imagenes.indexOf(vieja);
    imagenes[i < 0 ? imagenes.length - 1 : i] = nueva;
    _cola = _cola.then((_) => _analizar(nueva));
    notifyListeners();
    return nueva;
  }

  void _etapa(ImagenDocumento i, EtapaImagen e) {
    i.etapa = e;
    if (!_cerrada) notifyListeners();
  }

  Future<void> _analizar(ImagenDocumento i) async {
    if (_cerrada || !imagenes.contains(i)) return;
    try {
      i.preparada = await preparador.preparar(
        i.captura.bytes,
        alEtapa: (e) => _etapa(i, switch (e) {
          EtapaPreparacion.bordes => EtapaImagen.bordes,
          EtapaPreparacion.recorte => EtapaImagen.recorte,
          EtapaPreparacion.orientacion => EtapaImagen.orientacion,
        }),
      );
    } on DocumentoNoDetectado {
      return _etapa(i, EtapaImagen.sinDocumento);
    } on ImagenNoLegible {
      return _etapa(i, EtapaImagen.ilegible);
    } on ImagenInvalida {
      return _etapa(i, EtapaImagen.ilegible);
    } on ErrorConexion {
      return _etapa(i, EtapaImagen.sinConexion);
    } on ErrorApi {
      return _etapa(i, EtapaImagen.sinConexion);
    }
    if (_cerrada) return;
    // La procesada reemplaza a la original mientras se leen los datos.
    _etapa(i, EtapaImagen.lectura);
    try {
      final l = await lector.leer(i.preparada!.jpeg);
      i.lectura = l;
      i.resultado = extractorPara(cfg.paisDocumento).extraer(l);
    } on Exception {
      // Lectura fallida: la imagen sirve igual y los datos se escriben a mano.
    }
    _etapa(i, EtapaImagen.lista);
  }

  /// Tipo de identificación reconocido (si la config lo admite); si no, el primero de la config.
  String get tipoId {
    if (tipoFijo != null) return tipoFijo!;
    for (final i in imagenes) {
      final t = i.resultado?.identificacion;
      if (t != null && cfg.identificaciones.containsKey(t)) return t;
    }
    return cfg.identificaciones.keys.first;
  }

  /// Imágenes de identificación que pide el tipo reconocido (2 con cédula, 1 con DIMEX).
  int get requeridas => cfg.requeridos(tipoId).where((t) => t.startsWith('cedula')).length;

  bool get completa => imagenes.length >= requeridas && imagenes.every((i) => !i.analizando && i.preparada != null);

  /// Lado de cada imagen: el leído; si no se reconoció, el que ninguna otra tiene (como en el
  /// paso 1) y, si ninguna se reconoció, por orden.
  String lado(ImagenDocumento i) {
    if (i.lado != null) return i.lado!.name;
    final tomados = {for (final o in imagenes) if (!identical(o, i) && o.lado != null) o.lado!};
    if (tomados.length == 1) {
      return (tomados.first == LadoDocumento.frente ? LadoDocumento.reverso : LadoDocumento.frente).name;
    }
    return (imagenes.indexOf(i) == 0 ? LadoDocumento.frente : LadoDocumento.reverso).name;
  }

  @override
  void dispose() {
    _cerrada = true;
    super.dispose();
  }
}
