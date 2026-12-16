import 'dart:async';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../almacen.dart';
import '../captura/captura.dart';
import '../captura/imagen.dart';
import '../extraccion/extractor.dart';
import '../formato.dart';
import '../preparacion/preparacion.dart';
import '../servicio.dart';
import '../telefono.dart';
import '../textos.dart';
import 'inicio_solicitud.dart';

/// Formatea el monto con puntos de miles mientras se escribe.
class FormateadorMiles extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) {
    final t = agruparMiles(nuevo.text);
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

/// Agrupa el número con espacios según el país y el tipo mientras se escribe.
class FormateadorCedula extends TextInputFormatter {
  FormateadorCedula(this.pais, this.tipo);
  final String pais;
  final String tipo;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) {
    final t = formatearCedula(nuevo.text, pais, tipo: tipo);
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

/// ¿Otra solicitud activa con esta cédula? null: no se pudo saber.
typedef VerificarCedulaActiva = Future<bool?> Function(String cedula, {required String propia});

/// Un fiador elegido y su estado (null: no se pudo evaluar todavía).
typedef FiadorElegido = ({FiadorLocal fiador, EstadoFiador? estado});

/// Nueva solicitud (o corrección de una devuelta si [solicitudId] viene), en dos pasos: 1 la
/// identidad (documento, datos y teléfono), 2 el crédito. Solo para un cliente nuevo (ADR-018): si
/// la cédula ya es cliente o tiene otra solicitud activa, no se pasa del paso 1.
///
/// Normalmente llega desde el modal de inicio con [sesion]: las imágenes ya preparadas y leídas.
class PantallaNuevaSolicitud extends ConsumerStatefulWidget {
  const PantallaNuevaSolicitud({
    super.key,
    this.solicitudId,
    this.sesion,
    this.fuente,
    this.lector,
    this.preparador,
    this.cedulaActiva,
  });

  final String? solicitudId;
  final SesionCaptura? sesion;

  /// Para pruebas: reemplazan la cámara/galería, el lector y el preparador de la plataforma.
  final FuenteCaptura? fuente;
  final LectorDocumento? lector;
  final PreparadorDocumento? preparador;
  final VerificarCedulaActiva? cedulaActiva;

  @override
  ConsumerState<PantallaNuevaSolicitud> createState() => _EstadoNuevaSolicitud();
}

class _EstadoNuevaSolicitud extends ConsumerState<PantallaNuevaSolicitud> {
  late final String _id = widget.solicitudId ?? const Uuid().v7();
  late final DateTime _creado = DateTime.now().toUtc();
  bool get _reenvio => widget.solicitudId != null;

  final _cedula = TextEditingController();
  final _nombres = TextEditingController();
  final _apellidos = TextEditingController();
  final _telefono = TextEditingController();
  final _monto = TextEditingController();
  final _nota = TextEditingController();
  late final Map<CampoDocumento, FocusNode> _focos = {
    for (final c in [CampoDocumento.cedula, CampoDocumento.nombres, CampoDocumento.apellidos]) c: FocusNode(),
  };
  final _focoTelefono = FocusNode();

  String? _fechaIso;
  String? _paisTelefono;

  /// Tipo de identificación (cédula, DIMEX…): lo reconoce la lectura (no se elige a mano).
  String? _identificacion;

  /// Confianza de cada campo llenado por la lectura: una lectura peor no pisa una mejor.
  final Map<CampoDocumento, double> _confianzas = {};
  List<DocumentoLocal> _docs = [];
  bool _procesando = false;
  CobroEstadoProceso? _lectura;
  String? _mensajeCaptura;

  /// Lado reconocido por la lectura de cada imagen (id → lado).
  final Map<String, LadoDocumento> _ladosLeidos = {};

  /// Tipo y número (con formato válido) leídos de cada imagen: deben coincidir entre las imágenes.
  final Map<String, ({String? tipo, String? numero})> _identidadLeida = {};

  /// Problema con las imágenes del documento (mismo lado dos veces, documento no reconocido…):
  /// las imágenes se marcan y no se puede continuar hasta repetir una.
  ({String motivo, String titulo, String? detalle, Set<String> docs})? _problema;
  Uint8List? _avatar;
  String? _avatarDe;

  /// Campos leídos con baja confianza: se marcan hasta que el analista los revisa.
  final Set<CampoDocumento> _dudosos = {};
  final Set<CampoDocumento> _autollenados = {};
  bool _esCliente = false;

  /// Otra solicitud activa con la misma cédula (en el servidor o pendiente de envío aquí).
  bool _solicitudActiva = false;

  /// Paso de la pantalla: 1 identidad, 2 crédito.
  int _etapa = 1;
  bool _verificandoCedula = false;
  Timer? _verificacion;
  String? _metodo;
  List<FiadorElegido> _fiadores = [];
  bool _enviando = false;
  String? _error;
  bool _cargado = false;
  Timer? _guardado;

  FuenteCaptura get _fuente => widget.fuente ?? ref.read(fuenteCapturaProvider);
  LectorDocumento get _lector => widget.lector ?? ref.read(lectorDocumentoProvider);
  PreparadorDocumento get _preparador => widget.preparador ?? ref.read(preparadorDocumentoProvider);

  ServicioSolicitudesApp? get _servicio => ref.read(servicioSolicitudesProvider);
  AlmacenSolicitudes? get _almacen => _servicio?.almacen;
  ClientesContract get _clientes => ref.read(registroModulosProvider).contrato<ClientesContract>();

  @override
  void initState() {
    super.initState();
    // Revisar un campo (entrar y salir de él) lo confirma. Al salir también se valida el formato.
    for (final e in _focos.entries) {
      e.value.addListener(() {
        if (e.value.hasFocus || !mounted) return;
        setState(() => _dudosos.remove(e.key));
      });
    }
    _focoTelefono.addListener(() => mounted ? setState(() {}) : null);
    unawaited(_cargar());
  }

  @override
  void dispose() {
    _guardado?.cancel();
    _verificacion?.cancel();
    for (final c in [_cedula, _nombres, _apellidos, _telefono, _monto, _nota]) {
      c.dispose();
    }
    for (final f in [..._focos.values, _focoTelefono]) {
      f.dispose();
    }
    super.dispose();
  }

  ConfigSolicitud? get _cfg => ref.read(configSolicitudProvider);
  // Sin config la pantalla no se usa (muestra el error): '' no elige ningún país.
  String get _paisDocumento => _cfg?.paisDocumento ?? '';
  String get _pais => _paisTelefono ?? _cfg?.paisTelefono ?? '';

  /// El tipo de identificación vigente: el leído si la configuración lo admite; si no, el primero
  /// de la configuración.
  String _tipoId(ConfigSolicitud cfg) {
    final i = _identificacion;
    return i != null && cfg.identificaciones.containsKey(i) ? i : cfg.identificaciones.keys.first;
  }

  Future<void> _cargar() async {
    final almacen = _almacen;
    final previa = almacen == null ? null : await almacen.obtener(_id);
    if (previa != null) {
      _docs = await almacen!.documentos(_id);
      _cedula.text = formatearCedula(previa.cedula, _paisDocumento, tipo: previa.tipoIdentificacion);
      _nombres.text = previa.nombres;
      _apellidos.text = previa.apellidos;
      _fechaIso = previa.fechaNacimiento;
      _identificacion = previa.tipoIdentificacion;
      final tel = previa.telefono == null ? null : telefonoDesdeE164(previa.telefono!);
      if (tel != null) {
        _paisTelefono = tel.$1;
        _telefono.text = tel.$2;
      }
      _monto.text = previa.montoSolicitado == null ? '' : agruparMiles(_montoMayor(previa.montoSolicitado!).toString());
      _metodo = previa.metodo;
      _nota.text = previa.nota ?? '';
      for (final f in previa.fiadores) {
        try {
          _fiadores.add((fiador: f, estado: await _clientes.evaluarFiador(f.id)));
        } on ClienteNoEncontrado {
          // Ya no existe: se quita.
        } on Object {
          _fiadores.add((fiador: f, estado: null)); // sin conexión: el servidor lo vuelve a validar
        }
      }
    }
    // Método por defecto de la config (P9), si el borrador no trae uno.
    _metodo ??= _cfg?.metodoPorDefecto;
    if (mounted) setState(() => _cargado = true);
    if (_cedula.text.isNotEmpty) _verificarCliente();
    unawaited(_rostroDeBorrador());
    final sesion = widget.sesion;
    if (sesion != null) unawaited(_usarSesion(sesion));
  }

  /// El avatar no se guarda: al reabrir un borrador se vuelve a detectar el rostro del frente.
  Future<void> _rostroDeBorrador() async {
    final frente = _docs.where((d) => d.tipo.startsWith('cedula') && d.contenido != null).firstOrNull;
    if (frente == null) return;
    try {
      final r = (await _lector.leer(frente.contenido!)).rostro;
      if (r != null) await _ponerAvatar(frente, frente.contenido!, r);
    } on Object {
      // Sin rostro: queda el ícono de persona.
    }
  }

  Future<void> _ponerAvatar(DocumentoLocal doc, Uint8List jpeg, RectanguloRostro r) async {
    final recorte = await recortarRostro(jpeg, r);
    if (recorte == null || !mounted) return;
    // El frente gana sobre otras imágenes.
    if (_avatar != null && _avatarDe != doc.id && doc.tipo != 'cedula_frente') return;
    setState(() {
      _avatar = recorte;
      _avatarDe = doc.id;
    });
  }

  int get _decimales => ref.read(buildConfigProvider).moneda.decimales;
  BigInt _montoMayor(BigInt minimo) => minimo ~/ BigInt.from(10).pow(_decimales);
  String get _moneda => ref.read(buildConfigProvider).moneda.codigo;
  String _fmt(BigInt m) => formatearMonto(m, moneda: _moneda, decimales: _decimales);

  void _cambio() {
    setState(() {});
    _guardado?.cancel();
    _guardado = Timer(const Duration(milliseconds: 600), () => unawaited(_guardarBorrador()));
  }

  /// [consentir]: al enviar. Sin casilla (ADR-024): enviar acepta el texto que se muestra, con su
  /// versión de la config.
  SolicitudLocal _armar({String estado = EstadoLocal.borrador, bool consentir = false}) => SolicitudLocal(
    id: _id,
    estado: estado,
    tipoIdentificacion: _cfg == null ? (_identificacion ?? TiposIdentificacion.cedula) : _tipoId(_cfg!),
    cedula: cedulaLimpia(_cedula.text),
    telefono: telefonoE164(_pais, _telefono.text) ?? telefonoBorrador(_pais, _telefono.text),
    nombres: _nombres.text.trim(),
    apellidos: _apellidos.text.trim(),
    fechaNacimiento: _fechaIso,
    montoSolicitado: montoDesdeTexto(_monto.text, decimales: _decimales),
    metodo: _metodo,
    fiadores: [for (final f in _fiadores) f.fiador],
    nota: _nota.text,
    consentimientoAt: consentir ? DateTime.now().toUtc() : null,
    consentimientoVersion: consentir ? (_cfg?.consentimientoVersion ?? versionConsentimiento) : null,
    creado: _creado,
    actualizado: DateTime.now().toUtc(),
  );

  Future<void> _guardarBorrador() async {
    final almacen = _almacen;
    if (almacen == null) return;
    final previa = await almacen.obtener(_id);
    // Una solicitud ya enviada se edita como borrador solo al corregirla.
    if (previa != null && previa.estado != EstadoLocal.borrador && !_reenvio) return;
    await almacen.guardar(_armar(estado: previa?.estado ?? EstadoLocal.borrador));
  }

  // ------------------------------------------------------------------ solo cliente nuevo

  /// Consulta (con pausa) si la cédula ya es cliente o ya tiene otra solicitud activa: en los dos
  /// casos no se puede continuar.
  void _verificarCliente() {
    _verificacion?.cancel();
    final cedula = cedulaLimpia(_cedula.text);
    if (cedula.length < 4) {
      setState(() {
        _esCliente = false;
        _solicitudActiva = false;
        _verificandoCedula = false;
      });
      return;
    }
    setState(() => _verificandoCedula = true);
    _verificacion = Timer(const Duration(milliseconds: 400), () async {
      Future<Cliente?> cliente() async {
        try {
          return await _clientes.buscarPorCedula(cedula);
        } on Object {
          return null; // Sin conexión: el servidor vuelve a validar al recibir la solicitud.
        }
      }

      final (c, activa) = await (
        cliente(),
        (widget.cedulaActiva ?? _servicio?.cedulaActiva)?.call(cedula, propia: _id) ?? Future.value(),
      ).wait;
      if (!mounted || cedulaLimpia(_cedula.text) != cedula) return;
      setState(() {
        _esCliente = c != null;
        _solicitudActiva = activa ?? false;
        _verificandoCedula = false;
      });
    });
  }

  // ------------------------------------------------------------------ documentos

  List<String> _faltantes(ConfigSolicitud cfg) =>
      cfg.requeridos(_tipoId(cfg)).where((t) => !_docs.any((d) => d.tipo == t)).toList();

  List<DocumentoLocal> get _docsIdentidad => [
    for (final d in _docs)
      if (d.tipo.startsWith('cedula')) d,
  ]..sort((a, b) => a.tipo.compareTo(b.tipo)); // frente antes que reverso

  /// Abre el modal de inicio (fotos del documento) y usa lo que el usuario confirme.
  Future<void> _capturarDocumento(ConfigSolicitud cfg) async {
    setState(() => _mensajeCaptura = null);
    final sesion = await mostrarInicioSolicitud(
      context,
      cfg: cfg,
      fuente: _fuente,
      preparador: _preparador,
      lector: _lector,
    );
    if (sesion != null && mounted) await _usarSesion(sesion);
  }

  /// Guarda las imágenes que llegan del modal de inicio con su lectura (no se vuelven a leer).
  Future<void> _usarSesion(SesionCaptura sesion) async {
    final cfg = _cfg;
    if (cfg == null) return;
    try {
      // Lado provisional: los que falten, en orden. La lectura lo corrige (frente o reverso).
      final faltan = _faltantes(cfg).where((t) => t.startsWith('cedula')).toList();
      final tipo = faltan.firstOrNull ?? cfg.requeridos(_tipoId(cfg)).first;
      for (var k = 0; k < sesion.imagenes.length; k++) {
        final i = sesion.imagenes[k];
        if (i.preparada == null) continue;
        await _analizarYGuardar(cfg, i.captura, k < faltan.length ? faltan[k] : tipo, i.preparada!, leida: i);
        if (!mounted) return;
      }
    } on ImagenInvalida {
      if (mounted) setState(() => _mensajeCaptura = TextosSolicitud.errorImagen);
    } finally {
      sesion.dispose();
      if (mounted) setState(() => _procesando = false);
    }
    _cambio();
  }

  DocumentoLocal _nuevoDocumento(
    Captura captura,
    String tipo,
    ImagenProcesada imagen,
    Gps? ubicacion, {
    String? id,
    double? confianza,
  }) => DocumentoLocal(
    id: id ?? const Uuid().v7(),
    solicitudId: _id,
    tipo: tipo,
    origen: captura.origen,
    sha256: imagen.sha256,
    capturadoAt: captura.capturadoAt,
    ocrConfianza: confianza,
    gpsLat: ubicacion?.lat,
    gpsLon: ubicacion?.lon,
    gpsPrecision: ubicacion?.precisionM,
    contenido: imagen.jpeg,
    miniatura: imagen.miniatura,
    orden: _docs.length,
  );

  /// Aplica la lectura de la foto preparada; comprime y guarda. [leida]: lectura ya hecha en la
  /// vista previa (si falta, se lee aquí).
  Future<void> _analizarYGuardar(
    ConfigSolicitud cfg,
    Captura captura,
    String tipo,
    DocumentoPreparado preparada, {
    ImagenDocumento? leida,
  }) async {
    setState(() => _procesando = true);
    final gps = ubicacionActual();
    // Mientras se guarda, la miniatura es la foto preparada (en memoria; aún no se guarda nada).
    final id = const Uuid().v7();
    final provisional = DocumentoLocal(
      id: id,
      solicitudId: _id,
      tipo: tipo,
      origen: captura.origen,
      sha256: '',
      capturadoAt: captura.capturadoAt,
      miniatura: preparada.jpeg,
      orden: _docs.length,
    );
    setState(() {
      _docs = [..._docs, provisional];
      _lectura = CobroEstadoProceso.procesando;
    });
    final leido = await _leer(provisional, preparada.jpeg, cfg, leida: leida);
    final imagen = await procesarImagen(preparada.jpeg);
    final lado = leido?.lado;
    final tipoLeido = lado == null ? tipo : 'cedula_${lado.name}';
    var tipoFinal = cfg.tiposDocumento.contains(tipoLeido) ? tipoLeido : tipo;
    final otro = _docs.where((d) => d.id != id && d.tipo == tipoFinal).firstOrNull;
    if (otro != null) {
      // El lado que no tiene ninguna otra imagen.
      final libre =
          cfg
              .requeridos(_tipoId(cfg))
              .where((t) => t.startsWith('cedula') && t != tipoFinal && !_docs.any((d) => d.id != id && d.tipo == t))
              .firstOrNull ??
          tipo;
      if (lado != null && _ladosLeidos[otro.id] == lado) {
        // Las dos son del mismo lado: se avisa y se marcan las dos; la nueva queda en el que falta.
        tipoFinal = libre;
        setState(
          () => _problema = (
            motivo: 'lado_repetido',
            titulo: TextosSolicitud.ladoRepetido(TextosSolicitud.ladosNombre[lado.name]!),
            detalle: TextosSolicitud.reemplazaUna,
            docs: {otro.id, id},
          ),
        );
      } else {
        // Ese lado lo tenía otra imagen que no se pudo leer: pasa al que queda.
        final o = otro.conTipo(tipoFinal == tipo ? libre : tipo);
        await _almacen?.guardarDocumento(o);
        _docs = [for (final d in _docs) d.id == o.id ? o : d];
      }
    }
    if (lado != null) _ladosLeidos[id] = lado;
    final doc = _nuevoDocumento(captura, tipoFinal, imagen, await gps, id: id, confianza: leido?.confianza);
    await _guardarBorrador();
    await _almacen?.guardarDocumento(doc);
    if (mounted) setState(() => _docs = [for (final d in _docs) d.id == id ? doc : d]);
  }

  /// Extracción + rostro sobre la foto preparada a resolución completa (más que la guardada).
  /// Devuelve la confianza del OCR y el lado reconocido, o null si no se pudo leer.
  Future<({double? confianza, LadoDocumento? lado})?> _leer(
    DocumentoLocal doc,
    Uint8List analisis,
    ConfigSolicitud cfg, {
    ImagenDocumento? leida,
  }) async {
    final LecturaDocumento? lectura;
    if (leida != null) {
      lectura = leida.lectura;
    } else {
      try {
        lectura = await _lector.leer(analisis);
      } on Exception {
        if (mounted) setState(() => _lectura = CobroEstadoProceso.fallido);
        return null;
      }
    }
    if (lectura == null) {
      if (mounted) setState(() => _lectura = _autollenados.isEmpty ? CobroEstadoProceso.fallido : _lectura);
      return null;
    }
    if (lectura.rostro != null) unawaited(_ponerAvatar(doc, analisis, lectura.rostro!));
    final resultado = leida?.resultado ?? extractorPara(cfg.paisDocumento).extraer(lectura);
    final valores = resultado.campos;
    final controladores = {
      CampoDocumento.cedula: _cedula,
      CampoDocumento.nombres: _nombres,
      CampoDocumento.apellidos: _apellidos,
    };
    var cedulaCambio = false;
    if (!mounted) return null;
    setState(() {
      final id = resultado.identificacion;
      if (id != null && cfg.identificaciones.containsKey(id)) {
        _identificacion = id;
        // Otra imagen del mismo documento dijo el tipo: ya no falta reconocerlo.
        if (_problema?.motivo == 'no_reconocido') _problema = null;
      }
      // Con más de un tipo posible, una imagen sin tipo reconocido (y ninguno antes) no se usa.
      if (cfg.identificaciones.length > 1 && id == null && _identificacion == null) {
        _problema = (motivo: 'no_reconocido', titulo: TextosSolicitud.noReconocido, detalle: null, docs: {doc.id});
      }
      // Frente y reverso del mismo documento: mismo tipo y mismo número (P8).
      final numero = resultado.campos[CampoDocumento.cedula]?.valor;
      final propio = (
        tipo: id,
        numero: numero != null && identificacionValida(numero, pais: cfg.paisDocumento, tipo: id ?? _tipoId(cfg))
            ? cedulaLimpia(numero)
            : null,
      );
      _identidadLeida[doc.id] = propio;
      for (final e in _identidadLeida.entries) {
        if (e.key == doc.id || !_docs.any((d) => d.id == e.key)) continue;
        final o = e.value;
        final tipoDistinto = o.tipo != null && propio.tipo != null && o.tipo != propio.tipo;
        final numeroDistinto = o.numero != null && propio.numero != null && o.numero != propio.numero;
        if (tipoDistinto || numeroDistinto) {
          _problema = (
            motivo: 'no_coincide',
            titulo: TextosSolicitud.noCoinciden,
            detalle: TextosSolicitud.quitaLaQueNo,
            docs: {e.key, doc.id},
          );
          break;
        }
      }
      for (final e in valores.entries) {
        final c = controladores[e.key];
        final actual = e.key == CampoDocumento.fechaNacimiento ? (_fechaIso ?? '') : c!.text;
        // No pisa lo que el usuario escribió; sí lo que se llenó antes automáticamente, pero solo
        // con una lectura igual o más confiable (el reverso con MRZ suele ganar al frente).
        if (actual.isNotEmpty && !_autollenados.contains(e.key)) continue;
        final previa = _confianzas[e.key];
        if (actual.isNotEmpty && previa != null && e.value.confianza < previa) continue;
        var valor = e.value.valor;
        // El mismo valor sin tildes (la MRZ no las tiene): se queda el que trae tildes o Ñ.
        if (actual.isNotEmpty && claveComparacion(actual) == claveComparacion(valor) && sinTildes(actual) != actual) {
          valor = actual;
        }
        if (e.key == CampoDocumento.fechaNacimiento) {
          _fechaIso = valor;
        } else if (e.key == CampoDocumento.cedula) {
          final nueva = formatearCedula(valor, cfg.paisDocumento, tipo: _tipoId(cfg));
          cedulaCambio = nueva != c!.text;
          c.text = nueva;
        } else {
          // Nombres y apellidos en forma de título ("María Fernanda").
          c!.text = nombrePropio(valor);
        }
        _autollenados.add(e.key);
        _confianzas[e.key] = e.value.confianza;
        if (e.value.confianza < umbralConfianza) {
          _dudosos.add(e.key);
        } else {
          _dudosos.remove(e.key);
        }
      }
      // Estado de todas las lecturas: una imagen sin datos no anula lo que ya se leyó de otra;
      // solo falla si nada se pudo leer.
      if (valores.isEmpty && _autollenados.isEmpty) {
        _lectura = CobroEstadoProceso.fallido;
      } else {
        _lectura = _dudosos.isEmpty ? CobroEstadoProceso.correcto : CobroEstadoProceso.dudoso;
      }
    });
    if (cedulaCambio) _verificarCliente();
    return (confianza: lectura.confianza, lado: ladoPorContenido(lectura, resultado));
  }

  /// Vista previa de las imágenes guardadas, abierta en la que tiene problemas. "Repetir foto"
  /// quita esa imagen y vuelve a pedir el documento.
  Future<void> _verDocumento(ConfigSolicitud cfg) async {
    final docs = _docsIdentidad;
    final aviso = _problema == null ? null : [_problema!.titulo, ?_problema!.detalle].join('. ');
    final sesion = SesionCaptura(cfg: cfg, preparador: _preparador, lector: _lector, tipoFijo: _tipoId(cfg))
      ..agregarGuardadas([
        for (final d in docs)
          ImagenDocumento.guardada(
            id: d.id,
            jpeg: d.contenido ?? d.miniatura!,
            // El lado leído (aunque haya quedado en el otro por estar repetido); si no, el del tipo.
            ladoFijo: _ladosLeidos[d.id] ?? (d.tipo == 'cedula_reverso' ? LadoDocumento.reverso : LadoDocumento.frente),
            aviso: (_problema?.docs.contains(d.id) ?? false) ? aviso : null,
          ),
      ]);
    final marcada = docs.indexWhere((d) => _problema?.docs.contains(d.id) ?? false);
    final repetir = await mostrarVistaDocumentos(context, sesion: sesion, inicial: marcada < 0 ? 0 : marcada);
    sesion.dispose();
    if (repetir == null || !mounted) return;
    await _quitar(docs[repetir]);
    if (mounted) await _capturarDocumento(cfg);
  }

  Future<void> _quitar(DocumentoLocal d) async {
    await _almacen?.quitarDocumento(d.id);
    setState(() {
      _docs = _docs.where((x) => x.id != d.id).toList();
      _ladosLeidos.remove(d.id);
      _identidadLeida.remove(d.id);
      if (_problema?.docs.contains(d.id) ?? false) _problema = null;
      if (_avatarDe == d.id) {
        _avatar = null;
        _avatarDe = null;
      }
      if (!_docs.any((x) => x.tipo.startsWith('cedula'))) _lectura = null;
    });
  }

  // ------------------------------------------------------------------ datos, teléfono, método, fiador, nota

  void _editado(CampoDocumento campo) {
    _dudosos.remove(campo);
    _autollenados.remove(campo);
    _confianzas.remove(campo);
    if (campo == CampoDocumento.cedula) _verificarCliente();
    _cambio();
  }

  // TODO(diseño): el selector de fecha es la hoja de ruedas de core, sin diseño propio en el rediseño.
  Future<void> _elegirFecha() async {
    final hoy = DateTime.now();
    final ultima = DateTime(hoy.year, hoy.month, hoy.day);
    final primera = DateTime(1900);
    final actual = _fechaIso == null ? null : DateTime.tryParse(_fechaIso!);
    var inicial = actual ?? DateTime(hoy.year - 30, hoy.month, hoy.day);
    if (inicial.isAfter(ultima)) inicial = ultima;
    if (inicial.isBefore(primera)) inicial = primera;
    final f = await mostrarCobroSelectorFecha(
      context,
      titulo: TextosSolicitud.nacimiento,
      etiquetaListo: TextosSolicitud.listo,
      inicial: inicial,
      primera: primera,
      ultima: ultima,
    );
    if (f == null) return;
    // Abrir el selector y aceptar confirma la fecha, aunque no cambie.
    _fechaIso = fechaIso(f);
    _dudosos.remove(CampoDocumento.fechaNacimiento);
    _autollenados.remove(CampoDocumento.fechaNacimiento);
    _cambio();
  }

  // TODO(diseño): sin diseño para el selector de país del teléfono (hoja de opciones de core).
  Future<void> _elegirPais() async {
    final p = await mostrarCobroHojaOpciones<String>(
      context,
      titulo: TextosSolicitud.paisTelefono,
      opciones: [
        for (final p in paisesTelefono)
          CobroOpcionHoja(
            valor: p,
            etiqueta: TextosSolicitud.paises[p] ?? p,
            detalle: prefijoTelefono(p),
            inicio: CobroBandera(p),
          ),
      ],
    );
    if (p == null || p == _pais) return;
    _paisTelefono = p;
    _telefono.text = FormateadorTelefono(p).formatear(_telefono.text);
    _cambio();
  }

  Future<void> _elegirFiador() async {
    final r = await CobroModal.mostrarGrande<(Cliente, EstadoFiador)>(
      context,
      builder: (_) => _ModalFiador(
        excluir: {for (final f in _fiadores) f.fiador.id},
        cedulaSolicitante: cedulaLimpia(_cedula.text),
        pais: _paisDocumento,
      ),
    );
    if (r == null || !mounted) return;
    final (c, e) = r;
    _fiadores = [..._fiadores, (fiador: FiadorLocal(id: c.id, nombre: c.nombre, cedula: c.cedula), estado: e)];
    _cambio();
  }

  void _quitarFiador(FiadorElegido f) {
    _fiadores = [for (final x in _fiadores) if (x.fiador.id != f.fiador.id) x];
    _cambio();
  }

  Future<void> _editarNota(ConfigSolicitud cfg) async {
    final texto = await CobroModal.mostrarGrande<String>(
      context,
      builder: (_) => _ModalNota(inicial: _nota.text, frases: cfg.notasRapidas),
    );
    if (texto == null) return; // Cancelar descarta
    _nota.text = texto;
    _cambio();
  }

  // ------------------------------------------------------------------ validación y envío

  String? _errorMonto(ConfigSolicitud cfg) {
    if (_monto.text.isEmpty) return null;
    final m = montoDesdeTexto(_monto.text, decimales: _decimales);
    if (m == null || m < cfg.montoMinimo || m > cfg.montoMaximo) {
      return TextosSolicitud.rangoMonto(_fmt(cfg.montoMinimo), _fmt(cfg.montoMaximo));
    }
    return null;
  }

  /// Paso 1: documento completo y sin problemas, datos válidos y revisados, teléfono válido, y la
  /// cédula no es cliente ni tiene otra solicitud activa.
  bool _identidadValida(ConfigSolicitud cfg) {
    final fecha = _fechaIso;
    return !_procesando &&
        _faltantes(cfg).isEmpty &&
        _problema == null &&
        identificacionValida(_cedula.text, pais: cfg.paisDocumento, tipo: _tipoId(cfg)) &&
        !_esCliente &&
        !_solicitudActiva &&
        !_verificandoCedula &&
        _nombres.text.trim().isNotEmpty &&
        _apellidos.text.trim().isNotEmpty &&
        fecha != null &&
        fecha.compareTo(fechaIso(DateTime.now())) <= 0 &&
        _dudosos.isEmpty &&
        telefonoE164(_pais, _telefono.text) != null;
  }

  /// Cambia de paso y guarda el borrador.
  void _irA(int etapa) {
    if (_etapa == etapa) return;
    FocusScope.of(context).unfocus();
    _guardado?.cancel();
    unawaited(_guardarBorrador());
    setState(() {
      _etapa = etapa;
      _error = null;
    });
  }

  bool _valida(ConfigSolicitud cfg) {
    final m = montoDesdeTexto(_monto.text, decimales: _decimales);
    return _identidadValida(cfg) &&
        m != null &&
        m >= cfg.montoMinimo &&
        m <= cfg.montoMaximo &&
        _metodo != null &&
        cfg.metodos.contains(_metodo) &&
        _fiadores.length <= cfg.maxFiadores &&
        _fiadores.every((f) => f.estado?.apto ?? true);
  }

  Future<void> _enviar() async {
    final servicio = _servicio;
    if (servicio == null) {
      // Sin base local abierta no se puede guardar ni encolar: nunca fallar en silencio.
      setState(() => _error = TextosCore.errorInesperado);
      return;
    }
    setState(() {
      _enviando = true;
      _error = null;
    });
    _guardado?.cancel();
    try {
      final previa = await servicio.almacen.obtener(_id);
      await servicio.almacen.guardar(_armar(estado: previa?.estado ?? EstadoLocal.borrador, consentir: true));
      final r = await servicio.enviar(_id, reenvio: _reenvio);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(r == ResultadoEnvio.enviada ? TextosSolicitud.enviada : TextosSolicitud.pendienteEnvio)),
      );
      context.pop(true);
    } on ErrorApi catch (e) {
      setState(() => _error = e.mensaje ?? TextosCore.errorInesperado);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  // ------------------------------------------------------------------ UI

  /// Lo que impide continuar con el documento. TODO(diseño): los estados de error del paso 1 no
  /// tienen diseño; se muestran como texto bajo el grupo del documento.
  List<String> _avisos() => [
    ?_mensajeCaptura,
    if (_problema != null) [_problema!.titulo, ?_problema!.detalle].join('. '),
    if (_problema == null && _lectura == CobroEstadoProceso.fallido) TextosSolicitud.escribeDatos,
    if (_esCliente) TextosSolicitud.yaEsCliente,
    if (_solicitudActiva) TextosSolicitud.solicitudActiva,
  ];

  /// Punto junto a "Cédula": rojo si algo impide continuar, ámbar si falta revisar datos dudosos.
  Color? _colorDocumento(CobroColores c) {
    if (_procesando) return null;
    if (_avisos().isNotEmpty) return c.error;
    if (_dudosos.isNotEmpty) return c.advertenciaIndicador;
    return null;
  }

  Widget? _puntoDudoso(CobroColores c, CampoDocumento campo) =>
      _dudosos.contains(campo) ? CobroPunto(color: c.advertenciaIndicador, semantica: TextosSolicitud.lecturaDudosa) : null;

  Widget _paso1(BuildContext context, ConfigSolicitud cfg) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final m = t.medidas;
    final tipoId = _tipoId(cfg);
    final cedulaMala =
        _cedula.text.isNotEmpty &&
        !(_focos[CampoDocumento.cedula]?.hasFocus ?? false) &&
        !identificacionValida(_cedula.text, pais: cfg.paisDocumento, tipo: tipoId);
    final telefonoEscrito = _telefono.text.replaceAll(RegExp(r'\D'), '');
    final telefonoMalo =
        telefonoEscrito.length >= 6 && !_focoTelefono.hasFocus && telefonoE164(_pais, _telefono.text) == null;
    final docs = _docsIdentidad;
    final punto = _colorDocumento(c);
    final avisos = _avisos();
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.only(left: e.m, top: e.navArriba, right: e.m),
          child: CobroBarraNav(
            titulo: _reenvio ? TextosSolicitud.corregir : TextosSolicitud.nueva,
            alVolver: () => Navigator.of(context).maybePop(),
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(e.m, e.s, e.m, e.m),
            children: [
              Padding(
                padding: EdgeInsets.only(top: e.bloqueTexto, bottom: e.perfilAbajo),
                child: Center(
                  child: CobroEntradaAvatar(
                    animar: widget.sesion != null,
                    child: CobroAvatar(
                      key: const Key('solicitud.avatar'),
                      lado: m.avatarPerfil,
                      imagen: _avatar == null ? null : MemoryImage(_avatar!),
                    ),
                  ),
                ),
              ),
              CobroGrupo(
                hijos: [
                  CobroFila(
                    key: const Key('solicitud.documento'),
                    alto: m.filaDocumento,
                    etiqueta: TextosSolicitud.identificacion(tipoId),
                    indicador: punto == null ? null : CobroPunto(color: punto),
                    valor: docs.isEmpty ? TextosSolicitud.agregar : null,
                    fin: docs.isEmpty
                        ? null
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final (k, d) in docs.indexed) ...[
                                if (k > 0) SizedBox(width: e.s),
                                CobroMiniaturaFila(
                                  key: Key('solicitud.doc.${d.id}'),
                                  imagen: d.miniatura == null ? null : MemoryImage(d.miniatura!),
                                  marcada: _problema?.docs.contains(d.id) ?? false,
                                  semantica: TextosSolicitud.tipo(d.tipo),
                                ),
                              ],
                            ],
                          ),
                    chevron: true,
                    alTocar: _procesando ? null : () => docs.isEmpty ? _capturarDocumento(cfg) : _verDocumento(cfg),
                  ),
                ],
              ),
              for (final a in avisos) ...[
                SizedBox(height: e.s),
                CobroTextoAyuda(a, key: Key('solicitud.aviso.$a'), color: c.error),
              ],
              SizedBox(height: e.sm),
              CobroGrupo(
                hijos: [
                  CobroFilaCampo(
                    key: const Key('solicitud.nombres'),
                    etiqueta: TextosSolicitud.nombres,
                    controlador: _nombres,
                    foco: _focos[CampoDocumento.nombres],
                    mayusculas: TextCapitalization.words,
                    indicador: _puntoDudoso(c, CampoDocumento.nombres),
                    alCambiar: (_) => _editado(CampoDocumento.nombres),
                  ),
                  CobroFilaCampo(
                    key: const Key('solicitud.apellidos'),
                    etiqueta: TextosSolicitud.apellidos,
                    controlador: _apellidos,
                    foco: _focos[CampoDocumento.apellidos],
                    mayusculas: TextCapitalization.words,
                    indicador: _puntoDudoso(c, CampoDocumento.apellidos),
                    alCambiar: (_) => _editado(CampoDocumento.apellidos),
                  ),
                  CobroFilaCampo(
                    key: const Key('solicitud.cedula'),
                    etiqueta: TextosSolicitud.numero,
                    controlador: _cedula,
                    foco: _focos[CampoDocumento.cedula],
                    // Todos los formatos admitidos son solo dígitos (ADR-019).
                    teclado: TextInputType.number,
                    formateadores: [FormateadorCedula(cfg.paisDocumento, tipoId)],
                    error: cedulaMala,
                    indicador: _puntoDudoso(c, CampoDocumento.cedula),
                    alCambiar: (_) => _editado(CampoDocumento.cedula),
                  ),
                  CobroFila(
                    key: const Key('solicitud.fecha'),
                    etiqueta: TextosSolicitud.nacimiento,
                    valor: _fechaIso == null ? TextosSolicitud.elegir : fechaCorta(_fechaIso!),
                    indicador: _puntoDudoso(c, CampoDocumento.fechaNacimiento),
                    chevron: true,
                    alTocar: _elegirFecha,
                  ),
                ],
              ),
              SizedBox(height: e.sm),
              CobroGrupo(
                hijos: [
                  CobroFilaCampo(
                    key: const Key('solicitud.telefono'),
                    etiqueta: TextosSolicitud.telefono,
                    controlador: _telefono,
                    foco: _focoTelefono,
                    teclado: TextInputType.phone,
                    pista: TextosSolicitud.pistaTelefono,
                    formateadores: [FormateadorTelefono(_pais)],
                    error: telefonoMalo,
                    prefijo: Semantics(
                      button: true,
                      label: '${TextosSolicitud.paisTelefono}: ${TextosSolicitud.paises[_pais] ?? _pais}',
                      excludeSemantics: true,
                      child: GestureDetector(
                        key: const Key('solicitud.pais'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _elegirPais,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CobroBandera(_pais, lado: m.banderaFila),
                            SizedBox(width: e.xs + e.xs / 2),
                            Text(prefijoTelefono(_pais), style: t.tipografia.fila.copyWith(color: c.textoSecundario)),
                          ],
                        ),
                      ),
                    ),
                    alCambiar: (_) => _cambio(),
                  ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(e.m, e.s, e.m, e.m),
          child: CobroBotonPrincipal(
            key: const Key('solicitud.continuar'),
            etiqueta: TextosSolicitud.continuar,
            alPresionar: _identidadValida(cfg) ? () => _irA(2) : null,
          ),
        ),
      ],
    );
  }

  Widget _grupoFiadores(BuildContext context, ConfigSolicitud cfg) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final m = t.medidas;
    final sangria = e.fila + m.avatarFila + e.m;
    final noAptos = [for (final f in _fiadores) if (!(f.estado?.apto ?? true)) f];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CobroGrupo(
          sangria: sangria,
          hijos: [
            for (final (k, f) in _fiadores.indexed)
              CobroFila(
                key: Key('solicitud.fiador.$k'),
                alto: m.filaPersona,
                inicio: CobroAvatar(lado: m.avatarFila),
                etiqueta: f.fiador.nombre,
                expandirEtiqueta: true,
                fin: CobroBotonCirculo(
                  key: Key('solicitud.quitarFiador.$k'),
                  forma: CobroForma.cruz,
                  etiqueta: TextosSolicitud.quitarFiadorDe(f.fiador.nombre),
                  alPresionar: () => _quitarFiador(f),
                ),
              ),
            if (_fiadores.length < cfg.maxFiadores)
              CobroFila(
                key: const Key('solicitud.agregarFiador'),
                alto: m.filaOpcion,
                inicio: const CobroBotonCirculo(forma: CobroForma.mas, etiqueta: TextosSolicitud.anadirFiador),
                etiqueta: _fiadores.isEmpty ? TextosSolicitud.anadirFiador : TextosSolicitud.anadirOtroFiador,
                alTocar: _elegirFiador,
              ),
          ],
        ),
        // TODO(diseño): un fiador del borrador que dejó de ser apto no tiene diseño propio.
        for (final f in noAptos) ...[
          SizedBox(height: e.s),
          CobroTextoAyuda('${f.fiador.nombre}: ${motivoFiador(f.estado)}', color: c.error),
        ],
      ],
    );
  }

  Widget _paso2(BuildContext context, ConfigSolicitud cfg) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final estiloMonto = t.tipografia.montoGrande.copyWith(color: c.texto);
    final errorMonto = _errorMonto(cfg);
    final nota = _nota.text.trim();
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.only(left: e.m, top: e.navArriba, right: e.m),
          child: CobroBarraNav(
            titulo: _reenvio ? TextosSolicitud.corregir : TextosSolicitud.nueva,
            alVolver: () => _irA(1),
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(e.m, e.s, e.m, e.m),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(e.textoSuelto, e.montoArriba, e.textoSuelto, e.perfilAbajo),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const Key('solicitud.monto'),
                      controller: _monto,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FormateadorMiles()],
                      style: estiloMonto,
                      cursorColor: c.primario,
                      onChanged: (_) => _cambio(),
                      decoration: decoracionSinCaja(
                        pista: '${prefijoMoneda(_moneda)}0',
                        estiloPista: estiloMonto.copyWith(color: c.textoTerciario),
                      ).copyWith(prefixText: _monto.text.isEmpty ? null : prefijoMoneda(_moneda), prefixStyle: estiloMonto),
                    ),
                    // TODO(diseño): el monto fuera de rango no tiene diseño propio.
                    if (errorMonto != null) CobroTextoAyuda(errorMonto, key: const Key('solicitud.errorMonto'), color: c.error),
                    SizedBox(height: e.s),
                    CobroMenuEmergente<String>(
                      key: const Key('solicitud.metodo'),
                      opciones: [for (final m in cfg.metodos) CobroOpcionMenu(m, m)],
                      seleccionado: _metodo,
                      semantica: TextosSolicitud.metodo,
                      alElegir: (m) {
                        _metodo = m;
                        _cambio();
                      },
                    ),
                  ],
                ),
              ),
              if (cfg.maxFiadores > 0) ...[_grupoFiadores(context, cfg), SizedBox(height: e.sm)],
              CobroGrupo(
                hijos: [
                  CobroFila(
                    key: const Key('solicitud.notaFila'),
                    etiqueta: TextosSolicitud.nota,
                    valor: nota.isEmpty ? TextosSolicitud.opcional : nota,
                    lineasValor: 2,
                    alTocar: () => _editarNota(cfg),
                  ),
                ],
              ),
              SizedBox(height: e.ayudaArriba),
              CobroTextoAyuda(cfg.consentimientoTexto, key: const Key('solicitud.consentimiento')),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(e.m, e.s, e.m, e.m),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // El error del envío va junto al botón: ahí está el usuario cuando lo toca.
              if (_error != null) ...[
                CobroMensaje(key: const Key('solicitud.error'), texto: _error!),
                SizedBox(height: e.sm),
              ],
              CobroBotonPrincipal(
                key: const Key('solicitud.enviar'),
                etiqueta: _reenvio ? TextosSolicitud.reenviar : TextosSolicitud.enviar,
                alPresionar: _valida(cfg) ? _enviar : null,
                cargando: _enviando,
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(configSolicitudProvider);
    if (cfg == null || !_cargado) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              CobroBarraNav(
                titulo: _reenvio ? TextosSolicitud.corregir : TextosSolicitud.nueva,
                alVolver: () => Navigator.of(context).maybePop(),
              ),
              if (cfg == null && _cargado) const CobroMensaje(texto: TextosCore.errorInesperado),
            ],
          ),
        ),
      );
    }
    // "Volver" en el paso 2 regresa al 1 (también el botón atrás del sistema). Salir guarda el
    // borrador (cifrado, sin conexión).
    return PopScope(
      canPop: _etapa == 1,
      onPopInvokedWithResult: (salio, _) {
        if (salio) {
          _guardado?.cancel();
          unawaited(_guardarBorrador());
        } else {
          _irA(1);
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: CobroPasos(
            indice: _etapa - 1,
            pasos: [
              KeyedSubtree(key: const Key('solicitud.etapa.1'), child: _paso1(context, cfg)),
              KeyedSubtree(key: const Key('solicitud.etapa.2'), child: _paso2(context, cfg)),
            ],
          ),
        ),
      ),
    );
  }
}

String motivoFiador(EstadoFiador? e) {
  if (e == null) return TextosSolicitud.fiadorEnMora;
  if (e.enMora) return TextosSolicitud.fiadorEnMora;
  return TextosSolicitud.fiadorMaximo(e.fiaduriasActivas);
}

/// Modal "Añadir fiador" (11): busca clientes por nombre o cédula (ClientesContract, local) y
/// devuelve el elegido con su estado. Sin el solicitante ni los fiadores ya añadidos; los no aptos
/// se ven atenuados y no se pueden elegir.
class _ModalFiador extends ConsumerStatefulWidget {
  const _ModalFiador({required this.excluir, required this.cedulaSolicitante, required this.pais});
  final Set<String> excluir;
  final String cedulaSolicitante;
  final String pais;

  @override
  ConsumerState<_ModalFiador> createState() => _EstadoModalFiador();
}

class _EstadoModalFiador extends ConsumerState<_ModalFiador> {
  final _busqueda = TextEditingController();
  Timer? _pausa;
  List<(Cliente, EstadoFiador?)>? _resultados;
  bool _avisoCrear = false;

  @override
  void initState() {
    super.initState();
    unawaited(_buscar());
  }

  @override
  void dispose() {
    _pausa?.cancel();
    _busqueda.dispose();
    super.dispose();
  }

  void _escribio(String _) {
    _pausa?.cancel();
    _pausa = Timer(const Duration(milliseconds: 200), () => unawaited(_buscar()));
  }

  Future<void> _buscar() async {
    final texto = _busqueda.text;
    final clientes = ref.read(registroModulosProvider).contrato<ClientesContract>();
    final encontrados = await clientes.buscar(texto);
    final r = <(Cliente, EstadoFiador?)>[];
    for (final c in encontrados) {
      if (widget.excluir.contains(c.id) || cedulaLimpia(c.cedula) == widget.cedulaSolicitante) continue;
      EstadoFiador? e;
      try {
        e = await clientes.evaluarFiador(c.id);
      } on Object {
        e = null;
      }
      r.add((c, e));
    }
    if (!mounted || _busqueda.text != texto) return;
    setState(() => _resultados = r);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final m = t.medidas;
    final ti = t.tipografia;
    final resultados = _resultados;
    return Padding(
      padding: EdgeInsets.only(left: e.modal, top: e.s, right: e.modal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CobroBarraNav(
            titulo: TextosSolicitud.anadirFiador,
            derecha: CobroBotonNav(
              key: const Key('fiador.cerrar'),
              forma: CobroForma.cruz,
              etiqueta: TextosCore.cerrar,
              alPresionar: () => Navigator.of(context).pop(),
            ),
          ),
          SizedBox(height: e.s),
          CobroBuscador(
            key: const Key('fiador.buscar'),
            controlador: _busqueda,
            pista: TextosSolicitud.buscarFiadorPista,
            alCambiar: _escribio,
          ),
          SizedBox(height: e.sm),
          CobroGrupo(
            hijos: [
              CobroFila(
                key: const Key('fiador.crear'),
                inicio: const CobroBotonCirculo(forma: CobroForma.mas, etiqueta: TextosSolicitud.crearFiador),
                etiqueta: TextosSolicitud.crearFiador,
                estiloEtiqueta: ti.fila.copyWith(color: c.primario, fontWeight: ti.etiqueta.fontWeight),
                alTocar: () => setState(() => _avisoCrear = true),
              ),
            ],
          ),
          if (_avisoCrear) ...[SizedBox(height: e.s), const CobroTextoAyuda(TextosSolicitud.crearFiadorNoDisponible)],
          SizedBox(height: e.sm),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(bottom: e.l),
              children: [
                if (resultados != null && resultados.isEmpty)
                  const CobroTextoAyuda(TextosSolicitud.sinResultados, key: Key('fiador.sinResultados'))
                else if (resultados != null)
                  CobroGrupo(
                    sangria: e.fila + m.avatarFila + e.m,
                    hijos: [
                      for (final (cliente, estado) in resultados)
                        CobroFila(
                          key: Key('fiador.${cliente.id}'),
                          alto: m.filaResultado,
                          inicio: CobroAvatar(lado: m.avatarFila),
                          etiqueta: cliente.nombre,
                          subtitulo:
                              '${TextosSolicitud.identificacionMinuscula(TiposIdentificacion.cedula)} · '
                              '${formatearCedula(cliente.cedula, widget.pais)}',
                          fin: Text(
                            _estado(estado),
                            style: ti.legal.copyWith(
                              fontWeight: ti.etiqueta.fontWeight,
                              color: (estado?.apto ?? false) ? c.exito : c.error,
                            ),
                          ),
                          opaca: !(estado?.apto ?? false),
                          alTocar: (estado?.apto ?? false) ? () => Navigator.of(context).pop((cliente, estado!)) : null,
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _estado(EstadoFiador? e) {
    if (e == null) return TextosSolicitud.fiadorEnMora;
    if (e.apto) return TextosSolicitud.apto;
    if (e.enMora) return TextosSolicitud.enMora;
    return TextosSolicitud.fiadurias(e.fiaduriasActivas);
  }
}

/// Modal "Nota" (12): texto libre de hasta 500 caracteres y frases rápidas de la config.
/// "Listo" devuelve el texto; "Cancelar" descarta (null).
class _ModalNota extends StatefulWidget {
  const _ModalNota({required this.inicial, required this.frases});
  final String inicial;
  final List<String> frases;

  @override
  State<_ModalNota> createState() => _EstadoModalNota();
}

class _EstadoModalNota extends State<_ModalNota> {
  static const _maximo = 500;
  late final _texto = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  void _agregar(String frase) {
    final actual = _texto.text.trimRight();
    final nuevo = actual.isEmpty ? frase : '$actual, $frase';
    if (nuevo.length > _maximo) return;
    setState(() => _texto.value = TextEditingValue(text: nuevo, selection: TextSelection.collapsed(offset: nuevo.length)));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final ti = t.tipografia;
    return Padding(
      padding: EdgeInsets.fromLTRB(e.modal, e.s, e.modal, e.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CobroBarraNav(
            titulo: TextosSolicitud.nota,
            ladosTexto: true,
            izquierda: TextButton(
              key: const Key('nota.cancelar'),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(TextosSolicitud.cancelar, style: ti.cuerpo.copyWith(color: c.primario)),
            ),
            derecha: TextButton(
              key: const Key('nota.listo'),
              onPressed: () => Navigator.of(context).pop(_texto.text.trim()),
              child: Text(TextosSolicitud.listo, style: ti.destacado.copyWith(color: c.primario)),
            ),
          ),
          SizedBox(height: e.s),
          CobroGrupo(
            hijos: [
              Padding(
                padding: EdgeInsets.all(e.fila),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: t.medidas.alturaNota,
                      child: TextField(
                        key: const Key('solicitud.nota'),
                        controller: _texto,
                        autofocus: true,
                        expands: true,
                        maxLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        keyboardType: TextInputType.multiline,
                        textCapitalization: TextCapitalization.sentences,
                        inputFormatters: [LengthLimitingTextInputFormatter(_maximo)],
                        onChanged: (_) => setState(() {}),
                        style: ti.textoLargo.copyWith(color: c.texto),
                        cursorColor: c.primario,
                        decoration: decoracionSinCaja(
                          pista: TextosSolicitud.notaPista,
                          estiloPista: ti.cuerpo.copyWith(color: c.textoTerciario),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        TextosSolicitud.contador(_texto.text.length, _maximo),
                        key: const Key('nota.contador'),
                        style: ti.legal.copyWith(color: c.textoSecundario),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: e.sm),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: e.grupo),
            child: Wrap(
              spacing: e.s,
              runSpacing: e.s,
              children: [
                for (final f in widget.frases) CobroChipFrase(key: Key('nota.frase.$f'), texto: f, alTocar: () => _agregar(f)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
