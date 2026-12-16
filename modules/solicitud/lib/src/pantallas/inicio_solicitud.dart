import 'dart:async';
import 'dart:typed_data';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../captura/captura.dart';
import '../captura/imagen.dart' show ImagenInvalida;
import '../extraccion/extractor.dart';
import '../preparacion/geometria.dart' show ImagenNoLegible;
import '../preparacion/preparacion.dart';
import '../servicio.dart';
import '../textos.dart';
import 'nueva_solicitud.dart' show PantallaNuevaSolicitud;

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

/// Abre la pantalla de inicio (8) sobre la actual y devuelve la sesión si el usuario confirma las
/// imágenes; null si vuelve. (Desde la lista, la ruta `/solicitudes/nueva` la muestra sola.)
Future<SesionCaptura?> mostrarInicioSolicitud(
  BuildContext context, {
  required ConfigSolicitud cfg,
  required FuenteCaptura fuente,
  required PreparadorDocumento preparador,
  required LectorDocumento lector,
}) => Navigator.of(context).push<SesionCaptura>(
  MaterialPageRoute(
    builder: (c) => PantallaInicioSolicitud(
      cfg: cfg,
      fuente: fuente,
      preparador: preparador,
      lector: lector,
      alConfirmar: (sesion) => Navigator.of(c).pop(sesion),
    ),
  ),
);

/// Entrada de `/solicitudes/nueva` sin sesión: la pantalla de inicio (8). Al confirmar las imágenes
/// reemplaza esta ruta por la misma con la sesión (el paso 1, que entra con fundido). Sin config,
/// la pantalla de la solicitud muestra el error.
class EntradaNuevaSolicitud extends ConsumerWidget {
  const EntradaNuevaSolicitud({super.key, required this.ruta});
  final String ruta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(configSolicitudProvider);
    if (cfg == null) return const PantallaNuevaSolicitud();
    return PantallaInicioSolicitud(
      cfg: cfg,
      fuente: ref.watch(fuenteCapturaProvider),
      preparador: ref.watch(preparadorDocumentoProvider),
      lector: ref.watch(lectorDocumentoProvider),
      alConfirmar: (sesion) => GoRouter.of(context).pushReplacement(ruta, extra: sesion),
    );
  }
}

/// Pantalla de inicio de una solicitud (8): tomar o seleccionar las fotos del documento. Abre la
/// vista previa (13); si el usuario usa las imágenes, entrega la sesión a [alConfirmar] (que pasa
/// a ser su dueño).
class PantallaInicioSolicitud extends StatefulWidget {
  const PantallaInicioSolicitud({
    super.key,
    required this.cfg,
    required this.fuente,
    required this.preparador,
    required this.lector,
    required this.alConfirmar,
  });
  final ConfigSolicitud cfg;
  final FuenteCaptura fuente;
  final PreparadorDocumento preparador;
  final LectorDocumento lector;
  final void Function(SesionCaptura sesion) alConfirmar;

  @override
  State<PantallaInicioSolicitud> createState() => _EstadoInicio();
}

class _EstadoInicio extends State<PantallaInicioSolicitud> {
  /// La fila tocada mientras se preparan las imágenes (muestra el spinner).
  bool? _preparandoCamara;
  String? _error;

  /// De la galería, hasta las imágenes del primer tipo de identificación (2 con cédula).
  int get _maximo =>
      widget.cfg.requeridos(widget.cfg.identificaciones.keys.first).where((t) => t.startsWith('cedula')).length;

  Future<void> _elegir({required bool camara}) async {
    setState(() {
      _preparandoCamara = camara;
      _error = null;
    });
    SesionCaptura? sesion;
    try {
      final capturas = camara ? [?await widget.fuente.tomarFoto()] : await widget.fuente.elegirImagenes(_maximo);
      if (capturas.isEmpty || !mounted) return;
      sesion = SesionCaptura(cfg: widget.cfg, preparador: widget.preparador, lector: widget.lector)..agregar(capturas);
      final usar = await mostrarVistaPreviaDocumento(context, sesion: sesion, fuente: widget.fuente, camara: camara);
      if (usar == true && mounted) {
        widget.alConfirmar(sesion);
        sesion = null; // ahora es de quien la recibe
      }
    } on Exception {
      // TODO(diseño): sin diseño para un error al leer la foto elegida.
      if (mounted) setState(() => _error = TextosSolicitud.errorImagen);
    } finally {
      sesion?.dispose();
      if (mounted) setState(() => _preparandoCamara = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ocupada = _preparandoCamara != null;
    return CobroPantalla(
      claveVolver: const Key('inicio.volver'),
      titulo: TextosSolicitud.nueva,
      subtitulo: TextosSolicitud.inicioSubtitulo,
      hijos: [
        CobroGrupo(
          sangria: CobroGrupo.sangriaConIcono(t),
          hijos: [
            if (widget.fuente.puedeUsarCamara)
              CobroFilaAccion(
                key: const Key('inicio.camara'),
                forma: CobroForma.camara,
                texto: TextosSolicitud.tomarFoto,
                cargando: _preparandoCamara == true,
                alTocar: ocupada ? null : () => _elegir(camara: true),
              ),
            CobroFilaAccion(
              key: const Key('inicio.galeria'),
              forma: CobroForma.imagen,
              texto: TextosSolicitud.seleccionarFotos,
              valor: TextosSolicitud.hasta(_maximo),
              cargando: _preparandoCamara == false,
              alTocar: ocupada ? null : () => _elegir(camara: false),
            ),
          ],
        ),
        SizedBox(height: t.espacios.ayudaArriba),
        const CobroTextoAyuda(TextosSolicitud.inicioLegal),
        if (_error != null) ...[
          SizedBox(height: t.espacios.s),
          CobroTextoAyuda(_error!, color: t.colores.error),
        ],
      ],
    );
  }
}

/// Vista previa de las imágenes del documento (13): la original mientras se prepara, la procesada
/// después (enderezándose), y el avance real debajo. Devuelve true si el usuario usa las imágenes.
/// [inicial] abre directo en esa imagen; [soloVer] es la vista desde el paso 1 (sin repetir lados
/// ni pedir los que faltan).
Future<bool?> mostrarVistaPreviaDocumento(
  BuildContext context, {
  required SesionCaptura sesion,
  required FuenteCaptura fuente,
  required bool camara,
  int inicial = 0,
}) async =>
    await CobroModal.mostrarImagen<Object>(
          context,
          builder: (_) => _VistaPrevia(sesion: sesion, fuente: fuente, camara: camara, inicial: inicial),
        )
        as bool?;

/// Vista previa de las imágenes ya guardadas (desde el paso 1). Devuelve el índice de la imagen
/// que el usuario quiere repetir, o null.
Future<int?> mostrarVistaDocumentos(BuildContext context, {required SesionCaptura sesion, int inicial = 0}) async {
  final r = await CobroModal.mostrarImagen<Object>(
    context,
    builder: (_) => _VistaPrevia(sesion: sesion, fuente: null, camara: false, inicial: inicial),
  );
  return r is int ? r : null;
}

class _VistaPrevia extends StatefulWidget {
  const _VistaPrevia({required this.sesion, required this.fuente, required this.camara, required this.inicial});
  final SesionCaptura sesion;

  /// Null: solo se ven imágenes guardadas (repetir devuelve su índice a quien abrió la vista).
  final FuenteCaptura? fuente;
  final bool camara;
  final int inicial;

  @override
  State<_VistaPrevia> createState() => _EstadoVistaPrevia();
}

class _EstadoVistaPrevia extends State<_VistaPrevia> {
  late int _actual = widget.inicial.clamp(0, widget.sesion.imagenes.length - 1);
  bool _capturando = false;

  SesionCaptura get _s => widget.sesion;

  @override
  void initState() {
    super.initState();
    _s.addListener(_cambio);
  }

  @override
  void dispose() {
    _s.removeListener(_cambio);
    super.dispose();
  }

  void _cambio() {
    if (mounted) setState(() {});
  }

  /// Captura otra foto: para repetir la actual o para el lado que falta.
  Future<void> _capturar({ImagenDocumento? reemplazo}) async {
    final fuente = widget.fuente;
    if (fuente == null) {
      Navigator.of(context).pop(_actual);
      return;
    }
    setState(() => _capturando = true);
    try {
      final c = widget.camara ? await fuente.tomarFoto() : (await fuente.elegirImagenes(1)).firstOrNull;
      if (c == null || !mounted) return;
      if (reemplazo != null) {
        _s.reemplazar(reemplazo, c);
      } else {
        _s.agregar([c]);
        _actual = _s.imagenes.length - 1;
      }
    } on Exception {
      // Se queda la imagen que había.
    } finally {
      if (mounted) setState(() => _capturando = false);
    }
  }

  String _subtitulo(ImagenDocumento i) => switch (i.etapa) {
    EtapaImagen.bordes => TextosSolicitud.detectandoBordes,
    EtapaImagen.recorte => TextosSolicitud.recortando,
    EtapaImagen.orientacion => TextosSolicitud.enderezando,
    EtapaImagen.lectura => TextosSolicitud.leyendoDatos,
    EtapaImagen.sinDocumento => TextosSolicitud.documentoNoDetectado,
    EtapaImagen.ilegible => TextosSolicitud.errorImagen,
    EtapaImagen.sinConexion => TextosSolicitud.errorPreparar,
    EtapaImagen.lista when i.guardada => i.aviso ?? TextosSolicitud.listaRevisa,
    EtapaImagen.lista when i.lectura == null => TextosSolicitud.noSeLeyeron,
    EtapaImagen.lista when _problema(i) != null => _problema(i)!,
    EtapaImagen.lista =>
      _actual < _s.imagenes.length - 1 || _s.imagenes.length < _s.requeridas
          ? (_s.lado(i) == 'reverso' ? TextosSolicitud.listaFaltaFrente : TextosSolicitud.listaFaltaReverso)
          : TextosSolicitud.listaRevisa,
  };

  /// Las dos imágenes del mismo lado, o de documentos distintos (el paso 1 también lo marca).
  String? _problema(ImagenDocumento i) {
    for (final o in _s.imagenes) {
      if (identical(o, i) || o.lectura == null || i.lectura == null) continue;
      if (o.lado != null && o.lado == i.lado) return TextosSolicitud.ladoRepetido(TextosSolicitud.ladosNombre[i.lado!.name]!);
      final (a, b) = (o.resultado?.identificacion, i.resultado?.identificacion);
      if (a != null && b != null && a != b) return TextosSolicitud.noCoinciden;
    }
    return null;
  }

  Widget _boton(ImagenDocumento i) {
    const k = Key('vista.boton');
    if (i.analizando || _capturando) {
      return const CobroBotonPrincipal(key: k, etiqueta: TextosSolicitud.leyendoDatos, alPresionar: null, cargando: true);
    }
    if (i.fallida || i.aviso != null) {
      return CobroBotonPrincipal(key: k, etiqueta: TextosSolicitud.repetirFoto, alPresionar: () => _capturar(reemplazo: i));
    }
    if (_actual < _s.imagenes.length - 1) {
      final siguiente = _s.lado(_s.imagenes[_actual + 1]);
      return CobroBotonPrincipal(
        key: k,
        etiqueta: siguiente == 'frente' ? TextosSolicitud.verFrente : TextosSolicitud.verReverso,
        alPresionar: () => setState(() => _actual++),
      );
    }
    if (_s.imagenes.length < _s.requeridas && widget.fuente != null) {
      return CobroBotonPrincipal(
        key: k,
        etiqueta: widget.camara ? TextosSolicitud.tomarReverso : TextosSolicitud.elegirReverso,
        alPresionar: _capturar,
      );
    }
    return CobroBotonPrincipal(
      key: k,
      etiqueta: _s.imagenes.length > 1 ? TextosSolicitud.usarImagenes : TextosSolicitud.usarImagen,
      alPresionar: _s.completa ? () => Navigator.of(context).pop(true) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final i = _s.imagenes[_actual];
    final titulo = TextosSolicitud.tituloLado(_s.tipoId, _s.lado(i));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            AspectRatio(
              aspectRatio: CobroImagenPrevia.razon,
              child: CobroImagenPrevia(
                key: ValueKey('vista.imagen.${i.id}'),
                original: i.original,
                procesada: i.preparada?.jpeg,
                variante: _actual,
                etiquetaOriginal: TextosSolicitud.fotoOriginal,
                etiquetaProcesada: TextosSolicitud.fotoPreparada,
              ),
            ),
            Positioned(
              top: e.fila,
              left: e.fila,
              child: CobroBotonNav(
                key: const Key('vista.salir'),
                forma: CobroForma.cruz,
                etiqueta: TextosSolicitud.salirVistaPrevia,
                sobreImagen: true,
                alPresionar: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.only(left: e.bloqueTexto, top: e.l, right: e.bloqueTexto),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(titulo, key: const Key('vista.titulo'), style: t.tipografia.tituloModal.copyWith(color: c.texto)),
              ),
              SizedBox(height: e.xs),
              Semantics(
                liveRegion: true,
                child: Text(
                  _subtitulo(i),
                  key: const Key('vista.estado'),
                  style: t.tipografia.subtituloModal.copyWith(
                    color: i.fallida || i.aviso != null ? c.error : c.textoSecundario,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        Padding(
          padding: EdgeInsets.fromLTRB(e.m, e.m, e.m, e.l + MediaQuery.paddingOf(context).bottom),
          child: _boton(i),
        ),
      ],
    );
  }
}
