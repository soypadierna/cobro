import 'dart:async';
import 'dart:math' as math;

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Widget;

import '../extraccion/extractor.dart';
import '../formato.dart';
import '../preparacion/geometria.dart' show ImagenNoLegible;
import '../preparacion/preparacion.dart';
import '../servicio.dart';
import '../textos.dart';
import 'captura.dart';
import 'imagen.dart' show ImagenInvalida;
import 'sesion.dart';

/// Escaneo del documento (pantalla 13, ADR-026): captura automática con la cámara propia y
/// lectura de la galería, sin pasos de confirmación. Esta parte no depende de la cámara real: la
/// cámara entrega medidas de cada fotograma ([MedidaFotograma]) y fotos; aquí se decide qué
/// mostrar, cuándo capturar y qué recapturar.

/// Lo que se mide en un fotograma de la cámara.
@immutable
class MedidaFotograma {
  const MedidaFotograma({
    required this.documento,
    this.area = 0,
    this.nitidez = 0,
    this.reflejo = 0,
    this.brillo = 0,
    this.inclinacion = 0,
    this.esquinas = const [],
  });

  /// Hay una tarjeta completa (cuadrilátero con la proporción ID-1 que no toca los bordes).
  final bool documento;

  /// Fracción del fotograma que ocupa la tarjeta (0..1).
  final double area;

  /// Varianza del laplaciano dentro de la tarjeta (más alto = más nítido).
  final double nitidez;

  /// Fracción de píxeles quemados (reflejo) dentro de la tarjeta.
  final double reflejo;

  /// Brillo medio dentro de la tarjeta (0..255).
  final double brillo;

  /// Grados que se aparta del eje más cercano (0 = derecha).
  final double inclinacion;

  /// Esquinas normalizadas (x0, y0, x1, y1…) para medir si la tarjeta se mueve.
  final List<double> esquinas;
}

/// Qué le falta a la imagen en vivo para capturarla.
enum GuiaCamara { acercar, alejar, luz, enderezar, quieto, lista }

/// Umbrales de la captura automática. Valores iniciales: se ajustan probando en el teléfono.
@immutable
class UmbralesEscaneo {
  const UmbralesEscaneo({
    this.areaMinima = 0.25,
    this.areaMaxima = 0.9,
    this.nitidezMinima = 40,
    this.reflejoMaximo = 0.02,
    this.brilloMinimo = 60,
    this.inclinacionMaxima = 10,
    this.estables = 3,
    this.movimientoMaximo = 0.03,
  });
  final double areaMinima;
  final double areaMaxima;
  final double nitidezMinima;
  final double reflejoMaximo;
  final double brilloMinimo;
  final double inclinacionMaxima;

  /// Fotogramas seguidos sin moverse para capturar.
  final int estables;

  /// Desplazamiento máximo de las esquinas entre fotogramas (fracción del fotograma).
  final double movimientoMaximo;
}

/// Decide la guía de cada fotograma y cuándo la tarjeta está lista: completa, nítida, derecha, sin
/// reflejos y quieta durante [UmbralesEscaneo.estables] fotogramas.
class AnalizadorEscaneo {
  AnalizadorEscaneo([this.u = const UmbralesEscaneo()]);
  final UmbralesEscaneo u;
  MedidaFotograma? _anterior;
  int _estables = 0;

  void reiniciar() {
    _anterior = null;
    _estables = 0;
  }

  GuiaCamara evaluar(MedidaFotograma m) {
    GuiaCamara no(GuiaCamara g) {
      reiniciar();
      return g;
    }

    if (!m.documento || m.area < u.areaMinima) return no(GuiaCamara.acercar);
    if (m.area > u.areaMaxima) return no(GuiaCamara.alejar);
    if (m.brillo < u.brilloMinimo || m.reflejo > u.reflejoMaximo) return no(GuiaCamara.luz);
    if (m.inclinacion > u.inclinacionMaxima) return no(GuiaCamara.enderezar);
    if (m.nitidez < u.nitidezMinima) return no(GuiaCamara.quieto);
    final a = _anterior;
    _estables = a != null && _movimiento(a, m) <= u.movimientoMaximo ? _estables + 1 : 1;
    _anterior = m;
    return _estables >= u.estables ? GuiaCamara.lista : GuiaCamara.quieto;
  }

  static double _movimiento(MedidaFotograma a, MedidaFotograma b) {
    if (a.esquinas.length != b.esquinas.length || a.esquinas.isEmpty) return 0;
    var mayor = 0.0;
    for (var i = 0; i < a.esquinas.length; i++) {
      mayor = math.max(mayor, (a.esquinas[i] - b.esquinas[i]).abs());
    }
    return mayor;
  }
}

/// Cámara en vivo dentro del modal. La implementación de Android usa el plugin `camera` y mide
/// cada fotograma con OpenCV ([CamaraAndroid]); las pruebas usan una falsa.
abstract class CamaraEnVivo {
  /// Lanza [CamaraNoDisponible] si no hay cámara o no hay permiso.
  Future<void> iniciar();

  /// Medidas de los fotogramas (como mucho una a la vez: se descartan las que llegan mientras se mide).
  Stream<MedidaFotograma> get medidas;

  /// Foto a resolución completa (JPEG, solo en memoria).
  Future<Uint8List> capturar();

  /// Zoom relativo (1 = sin zoom); se limita al máximo de la cámara.
  Future<void> zoom(double factor);

  /// La imagen en vivo, llenando el área que le den.
  Widget vista();
  Future<void> cerrar();
}

class CamaraNoDisponible implements Exception {
  @override
  String toString() => 'CamaraNoDisponible';
}

/// Lo que está pasando en el escaneo (lo que muestra la pantalla 13).
enum FaseEscaneo {
  /// Cámara en vivo, esperando la tarjeta.
  camara,

  /// Preparando una foto (recorte y enderezado).
  procesando,

  /// Leyendo y comparando los datos.
  leyendo,

  /// Hace falta que el usuario elija otra imagen (único momento con el botón activo).
  accion,

  /// Listo: [ControladorEscaneo.resultado] tiene las imágenes.
  terminado,
}

/// Máximo de recapturas automáticas por dato dudoso.
const maxRecapturas = 2;

/// Zoom de la cámara al recapturar un dato.
const zoomRecaptura = 1.5;

/// Lleva el escaneo: con cámara, guía en vivo, captura sola, pide el reverso (salvo DIMEX), lee y
/// recaptura sola cada dato dudoso (máximo [maxRecapturas] veces); con galería, clasifica frente y
/// reverso y, si una imagen no sirve, pide otra. Los datos que siguen dudosos llegan vacíos al
/// paso 1. Nada queda pendiente de confirmación.
class ControladorEscaneo extends ChangeNotifier {
  ControladorEscaneo({
    required this.cfg,
    required this.preparador,
    required this.lector,
    required this.fuente,
    this.camara,
    UmbralesEscaneo umbrales = const UmbralesEscaneo(),
    this.pausaVoltear = const Duration(milliseconds: 1500),
  }) : _analizador = AnalizadorEscaneo(umbrales);

  final ConfigSolicitud cfg;
  final PreparadorDocumento preparador;
  final LectorDocumento lector;
  final FuenteCaptura fuente;
  final CamaraEnVivo? camara;

  /// Tras capturar un lado, cuánto se ignoran los fotogramas (el usuario voltea la tarjeta).
  final Duration pausaVoltear;
  final AnalizadorEscaneo _analizador;

  // ------------------------------------------------------------------ lo que se muestra
  FaseEscaneo fase = FaseEscaneo.procesando;
  String titulo = '';
  String subtitulo = '';

  /// El subtítulo es un aviso (en ámbar): qué falta o por qué una imagen no sirve.
  bool aviso = false;

  /// Luz que barre la imagen mientras se leen los datos.
  bool get barriendo => fase == FaseEscaneo.leyendo;

  /// Con cámara: true mientras se ve la vista en vivo.
  bool get enVivo => fase == FaseEscaneo.camara && imagen == null;

  /// Imagen preparada que se muestra (llena el área); null con la cámara en vivo.
  Uint8List? imagen;

  /// Galería: la foto tal como se subió, mientras se prepara.
  Uint8List? original;

  /// Sube con cada captura (destello).
  int destellos = 0;

  /// Las imágenes del documento al terminar.
  SesionCaptura? resultado;

  /// Si el escaneo usa la cámara (false: galería).
  bool get conCamara => _conCamara;

  // ------------------------------------------------------------------ estado interno
  bool _conCamara = false;
  final Map<LadoDocumento, ImagenDocumento> _lados = {};
  LadoDocumento _esperado = LadoDocumento.frente;
  LadoDocumento? _ultimoLado;
  bool _capturando = false;
  bool _cerrado = false;
  DateTime _pausaHasta = DateTime.fromMillisecondsSinceEpoch(0);
  StreamSubscription<MedidaFotograma>? _sub;
  Future<void>? _lecturaFrente;

  /// Recapturas hechas por dato y el que se está recapturando.
  final Map<CampoDocumento, int> recapturas = {};
  CampoDocumento? _campo;
  LadoDocumento? _objetivo;

  /// Galería: la imagen que no sirve (o el lado que falta) y que "Elegir otra imagen" reemplaza.
  ImagenDocumento? _mala;
  final List<ImagenDocumento> _galeria = [];

  String get _tipoId {
    for (final i in [..._lados.values, ..._galeria]) {
      final t = i.resultado?.identificacion;
      if (t != null && cfg.identificaciones.containsKey(t)) return t;
    }
    return cfg.identificaciones.keys.first;
  }

  /// Imágenes que pide el tipo reconocido (2 con cédula, 1 con DIMEX).
  int get _requeridas => cfg.requeridos(_tipoId).where((t) => t.startsWith('cedula')).length;

  static String _listo(LadoDocumento l) =>
      l == LadoDocumento.frente ? TextosSolicitud.frenteListo : TextosSolicitud.reversoListo;

  String _nombreLado(LadoDocumento l) => TextosSolicitud.ladosNombre[l.name]!;
  static LadoDocumento _otro(LadoDocumento l) => l == LadoDocumento.frente ? LadoDocumento.reverso : LadoDocumento.frente;

  void _mostrar({String? t, String? s, bool? a}) {
    if (t != null) titulo = t;
    if (s != null) subtitulo = s;
    if (a != null) aviso = a;
    if (!_cerrado) notifyListeners();
  }

  // ------------------------------------------------------------------ cámara

  /// Abre la cámara y empieza a guiar. Sin cámara (o sin permiso) ofrece elegir imágenes.
  Future<void> iniciarCamara() async {
    _conCamara = true;
    final c = camara;
    try {
      if (c == null) throw CamaraNoDisponible();
      await c.iniciar();
    } on Object {
      // TODO(diseño): sin diseño para la cámara que no abre (sin permiso o sin cámara).
      _conCamara = false;
      fase = FaseEscaneo.accion;
      _mostrar(t: TextosSolicitud.sinCamara, s: TextosSolicitud.usaGaleria, a: true);
      return;
    }
    if (_cerrado) return;
    _sub = c.medidas.listen(_alMedir);
    _esperarLado(LadoDocumento.frente);
  }

  void _esperarLado(LadoDocumento lado) {
    _esperado = lado;
    _analizador.reiniciar();
    imagen = null;
    fase = FaseEscaneo.camara;
    _mostrar(t: TextosSolicitud.tituloLado(_tipoId, lado.name), s: TextosSolicitud.acercaCedula, a: false);
  }

  String _textoGuia(GuiaCamara g) => switch (g) {
    GuiaCamara.acercar => TextosSolicitud.acercaCedula,
    GuiaCamara.alejar => TextosSolicitud.alejaCedula,
    GuiaCamara.luz => TextosSolicitud.masLuz,
    GuiaCamara.enderezar => TextosSolicitud.enderezaCedula,
    GuiaCamara.quieto || GuiaCamara.lista => TextosSolicitud.mantenQuieto,
  };

  void _alMedir(MedidaFotograma m) {
    if (_cerrado || fase != FaseEscaneo.camara || _capturando || DateTime.now().isBefore(_pausaHasta)) return;
    final g = _analizador.evaluar(m);
    // Al recapturar, el subtítulo dice qué dato falta; esperando el otro lado, "Ahora voltea la
    // cédula" se queda hasta que aparece la tarjeta.
    final volteando = _lados.isNotEmpty && g == GuiaCamara.acercar;
    if (_campo == null && !volteando) {
      final s = _textoGuia(g);
      if (s != subtitulo || aviso) _mostrar(s: s, a: false);
    }
    if (g == GuiaCamara.lista) unawaited(_capturar());
  }

  Future<ImagenDocumento?> _tomar() async {
    _capturando = true;
    destellos++;
    _mostrar();
    try {
      final bytes = await camara!.capturar();
      return ImagenDocumento(Captura(bytes: bytes, origen: 'camara', capturadoAt: DateTime.now().toUtc()));
    } on Object {
      return null;
    } finally {
      _capturando = false;
    }
  }

  /// Prepara (recorta y endereza) la foto; false si no se encontró la tarjeta.
  Future<bool> _preparar(ImagenDocumento i) async {
    try {
      i.preparada = await preparador.preparar(i.captura.bytes);
      return true;
    } on DocumentoNoDetectado {
      i.etapa = EtapaImagen.sinDocumento;
    } on ImagenNoLegible {
      i.etapa = EtapaImagen.ilegible;
    } on ImagenInvalida {
      i.etapa = EtapaImagen.ilegible;
    } on ErrorConexion {
      i.etapa = EtapaImagen.sinConexion;
    } on ErrorApi {
      i.etapa = EtapaImagen.sinConexion;
    }
    return false;
  }

  Future<void> _leer(ImagenDocumento i) async {
    try {
      final l = await lector.leer(i.preparada!.jpeg);
      i.lectura = l;
      i.resultado = extractorPara(cfg.paisDocumento).extraer(l);
    } on Exception {
      // Sin lectura: la imagen no sirve (se vuelve a capturar o se pide otra).
    }
    i.etapa = EtapaImagen.lista;
  }

  /// Algo se leyó: datos o, al menos, el lado.
  static bool _leida(ImagenDocumento i) => i.lectura != null && (i.resultado!.campos.isNotEmpty || i.lado != null);

  Future<void> _capturar() async {
    final i = await _tomar();
    if (i == null || _cerrado) return;
    fase = FaseEscaneo.procesando;
    _mostrar();
    if (!await _preparar(i) || _cerrado) {
      _esperarDeNuevo();
      return;
    }
    imagen = i.preparada!.jpeg;
    _mostrar();
    if (_campo != null) return _recapturado(i);
    if (_lados.isEmpty) return _primerLado(i);
    return _segundoLado(i);
  }

  /// Vuelve a la cámara sin cambiar lo que se pide.
  void _esperarDeNuevo() {
    _analizador.reiniciar();
    imagen = null;
    fase = FaseEscaneo.camara;
    _mostrar();
  }

  /// El primer lado se lee mientras el usuario voltea la tarjeta: si es un DIMEX (solo frente), no
  /// se pide el reverso.
  Future<void> _primerLado(ImagenDocumento i) async {
    final lado = _esperado;
    _lados[lado] = i;
    _ultimoLado = lado;
    _lecturaFrente = _leer(i).then((_) async {
      if (_cerrado) return;
      if (!_leida(i)) {
        // No se leyó nada: se vuelve a capturar ese lado.
        _lados.remove(lado);
        _esperarLado(lado);
        return;
      }
      final leido = i.lado ?? lado;
      if (leido != lado) {
        _lados
          ..remove(lado)
          ..[leido] = i;
        _ultimoLado = leido;
        if (_lados.length < _requeridas) titulo = _listo(leido);
        if (_lados.length < _requeridas && fase == FaseEscaneo.camara) _esperarLado(_otro(leido));
      }
      if (_lados.length >= _requeridas) await _comparar();
    });
    if (_requeridas > 1) {
      // Mientras tanto se pide el otro lado.
      titulo = _listo(lado);
      _mostrar(s: TextosSolicitud.volteaCedula, a: false);
      _pausaHasta = DateTime.now().add(pausaVoltear);
      await Future<void>.delayed(pausaVoltear);
      if (_cerrado || _lados.length >= _requeridas || fase != FaseEscaneo.procesando) return;
      _esperado = _otro(_ultimoLado ?? lado);
      _analizador.reiniciar();
      imagen = null;
      fase = FaseEscaneo.camara;
      _mostrar();
    }
  }

  Future<void> _segundoLado(ImagenDocumento i) async {
    fase = FaseEscaneo.leyendo;
    _mostrar(t: TextosSolicitud.leyendoDatosTitulo, s: TextosSolicitud.comparando, a: false);
    await (_leer(i), _lecturaFrente ?? Future.value()).wait;
    if (_cerrado) return;
    final lado = i.lado ?? _esperado;
    if (!_leida(i) || _lados.containsKey(lado)) {
      // No se leyó, o es el mismo lado otra vez (no se volteó): se sigue esperando el otro.
      _esperarLado(_esperado);
      titulo = _listo(_lados.keys.first);
      _mostrar(s: TextosSolicitud.volteaCedula);
      return;
    }
    if (!_mismoDocumento(i)) {
      // TODO(diseño): sin diseño para un reverso de otro documento en la cámara.
      _esperarLado(lado);
      _mostrar(s: TextosSolicitud.noEsMismoDocumento, a: true);
      return;
    }
    _lados[lado] = i;
    _ultimoLado = lado;
    await _comparar();
  }

  /// Tipo y número leídos de [i] coinciden con los de las otras imágenes.
  bool _mismoDocumento(ImagenDocumento i, [Iterable<ImagenDocumento>? otras]) {
    final r = i.resultado;
    for (final o in otras ?? _lados.values) {
      if (identical(o, i)) continue;
      final (a, b) = (o.resultado?.identificacion, r?.identificacion);
      if (a != null && b != null && a != b) return false;
      final (n1, n2) = (o.resultado?.campos[CampoDocumento.cedula]?.valor, r?.campos[CampoDocumento.cedula]?.valor);
      final tipo = b ?? a ?? _tipoId;
      if (n1 != null &&
          n2 != null &&
          identificacionValida(n1, pais: cfg.paisDocumento, tipo: tipo) &&
          identificacionValida(n2, pais: cfg.paisDocumento, tipo: tipo) &&
          cedulaLimpia(n1) != cedulaLimpia(n2)) {
        return false;
      }
    }
    return true;
  }

  /// Mejor lectura de cada dato entre las imágenes, con el lado de donde salió.
  Map<CampoDocumento, ({double confianza, LadoDocumento lado})> _mejores() {
    final r = <CampoDocumento, ({double confianza, LadoDocumento lado})>{};
    for (final MapEntry(key: lado, value: i) in _lados.entries) {
      for (final MapEntry(key: campo, value: v) in (i.resultado?.campos ?? const <CampoDocumento, ValorExtraido>{}).entries) {
        final previo = r[campo];
        if (previo == null || v.confianza > previo.confianza) r[campo] = (confianza: v.confianza, lado: lado);
      }
    }
    return r;
  }

  /// Datos que faltan o quedaron por debajo del umbral.
  List<CampoDocumento> dudosos() {
    final m = _mejores();
    return [
      for (final c in CampoDocumento.values)
        if ((m[c]?.confianza ?? 0) < umbralConfianza) c,
    ];
  }

  /// Con los lados completos: recaptura sola cada dato dudoso o termina.
  Future<void> _comparar() async {
    if (_cerrado) return;
    final pendientes = dudosos().where((c) => (recapturas[c] ?? 0) < maxRecapturas).toList();
    if (pendientes.isEmpty) return _terminar();
    final campo = pendientes.first;
    _campo = campo;
    _objetivo = _mejores()[campo]?.lado ?? _ultimoLado ?? LadoDocumento.frente;
    final voltear = _objetivo != _ultimoLado && _requeridas > 1;
    // TODO(diseño): la zona exacta del dato no se conoce (el OCR no da posiciones): el zoom va al centro.
    await camara?.zoom(zoomRecaptura);
    _esperarLado(_objetivo!);
    _mostrar(
      t: TextosSolicitud.acercaCamara,
      // TODO(diseño): sin diseño para pedir que se voltee la tarjeta al recapturar un dato del otro lado.
      s: voltear
          ? TextosSolicitud.faltaLeerDel(campo.name, _nombreLado(_objetivo!))
          : TextosSolicitud.faltaLeer(campo.name),
      a: true,
    );
  }

  Future<void> _recapturado(ImagenDocumento i) async {
    final campo = _campo!;
    recapturas[campo] = (recapturas[campo] ?? 0) + 1;
    fase = FaseEscaneo.leyendo;
    _mostrar(t: TextosSolicitud.leyendoDatosTitulo, s: TextosSolicitud.leyendoDatos, a: false);
    await _leer(i);
    if (_cerrado) return;
    final lado = i.lado ?? _objetivo!;
    final previa = _lados[lado];
    if (_leida(i) && lado == _objetivo && _mismoDocumento(i, [for (final o in _lados.values) if (!identical(o, previa)) o])) {
      final antes = previa?.resultado?.campos[campo]?.confianza ?? -1;
      final ahora = i.resultado?.campos[campo]?.confianza ?? -1;
      // Se queda la imagen que mejor leyó el dato: los datos siempre salen de una imagen guardada.
      if (ahora > antes) {
        _lados[lado] = i;
        _ultimoLado = lado;
      }
    }
    _campo = null;
    await _comparar();
  }

  void _terminar() {
    _campo = null;
    unawaited(camara?.zoom(1));
    final orden = [LadoDocumento.frente, LadoDocumento.reverso];
    final imagenes = [for (final l in orden) ?_lados[l], ..._galeria.where((g) => !_lados.containsValue(g))];
    resultado = SesionCaptura(cfg: cfg, preparador: preparador, lector: lector)..agregarProcesadas(imagenes);
    fase = FaseEscaneo.terminado;
    _mostrar();
  }

  // ------------------------------------------------------------------ galería

  /// Lee las imágenes elegidas (hasta 2): las clasifica como frente y reverso solas.
  Future<void> iniciarGaleria(List<Captura> capturas) async {
    _conCamara = false;
    for (final c in capturas) {
      final i = ImagenDocumento(c);
      _galeria.add(i);
      await _procesarGaleria(i);
      if (_cerrado) return;
    }
    _evaluarGaleria();
  }

  /// "Elegir otra imagen": reemplaza la que no sirve, o agrega el lado que falta.
  Future<void> elegirOtra() async {
    if (fase != FaseEscaneo.accion) return;
    // Sin cámara (no abrió) todavía no hay imágenes: se eligen todas.
    final maximo = _galeria.isEmpty ? _maximoGaleria : 1;
    final elegidas = await fuente.elegirImagenes(maximo);
    if (elegidas.isEmpty || _cerrado) return;
    if (_galeria.isEmpty) return iniciarGaleria(elegidas);
    final nueva = ImagenDocumento(elegidas.first);
    final mala = _mala;
    if (mala != null) _galeria.remove(mala);
    _galeria.add(nueva);
    await _procesarGaleria(nueva);
    if (!_cerrado) _evaluarGaleria();
  }

  int get _maximoGaleria =>
      cfg.requeridos(cfg.identificaciones.keys.first).where((t) => t.startsWith('cedula')).length;

  Future<void> _procesarGaleria(ImagenDocumento i) async {
    fase = FaseEscaneo.procesando;
    original = i.captura.bytes;
    imagen = null;
    _mostrar(t: TextosSolicitud.leyendoImagenes, s: TextosSolicitud.recortandoYLeyendo, a: false);
    if (!await _preparar(i) || _cerrado) return;
    imagen = i.preparada!.jpeg;
    fase = FaseEscaneo.leyendo;
    _mostrar();
    await _leer(i);
  }

  /// Decide si las imágenes de la galería sirven; si no, dice qué hacer y por qué.
  void _evaluarGaleria() {
    _lados.clear();
    final validas = <ImagenDocumento>[];
    ImagenDocumento? mala;
    String? porque;
    for (final i in _galeria) {
      if (i.preparada == null) {
        mala = i;
        porque = switch (i.etapa) {
          EtapaImagen.sinDocumento => TextosSolicitud.documentoNoDetectado,
          EtapaImagen.sinConexion => TextosSolicitud.errorPreparar,
          _ => TextosSolicitud.seVeBorroso,
        };
      } else if (!_leida(i)) {
        mala = i;
        porque = TextosSolicitud.seVeBorroso;
      } else {
        validas.add(i);
      }
    }
    // Lados: el leído; si no se reconoció, el que ninguna otra tiene.
    for (final i in validas) {
      final lado = i.lado ?? (_lados.containsKey(LadoDocumento.frente) ? LadoDocumento.reverso : LadoDocumento.frente);
      if (_lados.containsKey(lado)) {
        mala = i;
        porque = TextosSolicitud.sonDelMismoLado(_nombreLado(lado));
        continue;
      }
      if (!_mismoDocumento(i)) {
        mala = i;
        porque = TextosSolicitud.noEsMismoDocumento;
        continue;
      }
      _lados[lado] = i;
    }
    _mala = mala;
    final faltan = [
      for (final l in [LadoDocumento.frente, LadoDocumento.reverso].take(_requeridas))
        if (!_lados.containsKey(l)) l,
    ];
    if (mala != null) {
      final lado = mala.lado != null && !_lados.containsKey(mala.lado) ? mala.lado! : (faltan.firstOrNull ?? LadoDocumento.reverso);
      fase = FaseEscaneo.accion;
      original = mala.captura.bytes;
      imagen = mala.preparada?.jpeg;
      _mostrar(t: TextosSolicitud.subeOtro(_nombreLado(lado)), s: porque, a: true);
      return;
    }
    if (faltan.isNotEmpty) {
      // TODO(diseño): sin diseño para el lado que falta (se eligió una sola imagen de una cédula).
      fase = FaseEscaneo.accion;
      _mostrar(t: TextosSolicitud.subeEl(_nombreLado(faltan.first)), s: TextosSolicitud.falta(_nombreLado(faltan.first)), a: true);
      return;
    }
    _terminar();
  }

  /// Cierra la cámara. Las imágenes viven solo en memoria hasta que el paso 1 las guarda (P5).
  Future<void> cerrar() async {
    if (_cerrado) return;
    _cerrado = true;
    await _sub?.cancel();
    await camara?.cerrar();
  }

  @override
  void dispose() {
    unawaited(cerrar());
    super.dispose();
  }
}
