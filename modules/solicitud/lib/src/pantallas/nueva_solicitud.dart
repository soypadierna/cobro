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
import 'escaneo.dart';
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

/// Un teléfono en edición (ADR-027): tipo, país y número.
class _Telefono {
  _Telefono({required this.tipo, required this.pais, String numero = ''}) : control = TextEditingController(text: numero);
  String tipo;
  String pais;
  final TextEditingController control;
  final FocusNode foco = FocusNode();

  /// E.164 si es válido; null si no.
  String? get e164 => telefonoE164(pais, control.text);

  /// Para el borrador: E.164 o, si aún no es válido, prefijo + dígitos.
  String? get borrador => e164 ?? telefonoBorrador(pais, control.text);

  void dispose() {
    control.dispose();
    foco.dispose();
  }
}

/// Máximo de caracteres de las notas.
const maximoNotas = 500;

/// Nueva solicitud (o corrección de una devuelta si [solicitudId] viene), en dos pasos: 1 la
/// identidad (pantalla 7: foto, datos y teléfonos), 2 el crédito (pantalla 6). Solo para un cliente nuevo (ADR-018): si
/// la cédula ya es cliente o tiene otra solicitud activa, no se pasa del paso 1.
///
/// Normalmente llega desde el escaneo (13) con [sesion]: las imágenes ya preparadas y leídas. Los
/// datos que la lectura dejó en duda llegan vacíos (ADR-026).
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
  final List<_Telefono> _telefonos = [];
  final _monto = TextEditingController();
  final _nota = TextEditingController();
  late final Map<CampoDocumento, FocusNode> _focos = {
    for (final c in [CampoDocumento.cedula, CampoDocumento.nombres, CampoDocumento.apellidos]) c: FocusNode(),
  };

  String? _fechaIso;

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
    // Al salir de un campo se valida el formato.
    for (final f in _focos.values) {
      f.addListener(() => mounted ? setState(() {}) : null);
    }
    unawaited(_cargar());
  }

  @override
  void dispose() {
    _guardado?.cancel();
    _verificacion?.cancel();
    for (final c in [_cedula, _nombres, _apellidos, _monto, _nota]) {
      c.dispose();
    }
    for (final f in _focos.values) {
      f.dispose();
    }
    for (final t in _telefonos) {
      t.dispose();
    }
    super.dispose();
  }

  ConfigSolicitud? get _cfg => ref.read(configSolicitudProvider);
  // Sin config la pantalla no se usa (muestra el error): '' no elige ningún país.
  String get _paisDocumento => _cfg?.paisDocumento ?? '';
  String get _paisTelefono => _cfg?.paisTelefono ?? '';

  _Telefono _nuevoTelefono({String tipo = TiposTelefono.movil, String? pais, String numero = ''}) {
    final t = _Telefono(tipo: tipo, pais: pais ?? _paisTelefono, numero: numero);
    t.foco.addListener(() => mounted ? setState(() {}) : null);
    return t;
  }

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
      for (final tel in previa.telefonos) {
        final p = telefonoDesdeE164(tel.numero);
        _telefonos.add(_nuevoTelefono(tipo: tel.tipo, pais: p?.$1, numero: p?.$2 ?? ''));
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
    // Método por defecto de la config (P9), si el borrador no trae uno. Siempre hay un teléfono.
    _metodo ??= _cfg?.metodoPorDefecto;
    if (_telefonos.isEmpty) _telefonos.add(_nuevoTelefono());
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
    telefonos: [
      for (final t in _telefonos)
        if (t.borrador != null) TelefonoLocal(tipo: t.tipo, numero: t.borrador!),
    ],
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

  /// Abre el inicio (8) y el escaneo (13). Con [reemplazar] ("Repetir escaneo"), las imágenes
  /// nuevas reemplazan a las del documento (si el usuario cierra el escaneo, se quedan las que había).
  Future<void> _capturarDocumento(ConfigSolicitud cfg, {bool reemplazar = false}) async {
    setState(() => _mensajeCaptura = null);
    final sesion = await mostrarInicioSolicitud(
      context,
      cfg: cfg,
      fuente: _fuente,
      preparador: _preparador,
      lector: _lector,
      camara: ref.read(camaraEnVivoProvider),
    );
    if (sesion == null || !mounted) return;
    if (reemplazar) {
      for (final d in _docsIdentidad) {
        await _quitar(d);
      }
      // La lectura nueva puede reemplazar lo que llenó la anterior.
      _confianzas.clear();
      _identificacion = null;
    }
    if (mounted) await _usarSesion(sesion);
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
        // Un dato que sigue en duda tras las recapturas llega vacío (ADR-026): lo escribe el usuario.
        if (e.value.confianza < umbralConfianza) continue;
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
      }
      // Estado de todas las lecturas: una imagen sin datos no anula lo que ya se leyó de otra;
      // solo falla si nada se pudo leer.
      if (valores.isEmpty && _autollenados.isEmpty) {
        _lectura = CobroEstadoProceso.fallido;
      } else {
        _lectura = CobroEstadoProceso.correcto;
      }
    });
    if (cedulaCambio) _verificarCliente();
    return (confianza: lectura.confianza, lado: ladoPorContenido(lectura, resultado));
  }

  /// Foto del cliente (TODO(diseño): la hoja "Agregar foto / Editar" no tiene diseño; hoja de
  /// opciones de core): ver los documentos, repetir el escaneo o cambiar la foto por el rostro de
  /// otra imagen del documento.
  Future<void> _opcionesFoto(ConfigSolicitud cfg) async {
    final docs = _docsIdentidad;
    final o = await mostrarCobroHojaOpciones<String>(
      context,
      titulo: TextosSolicitud.fotoCliente,
      opciones: [
        if (docs.isNotEmpty) const CobroOpcionHoja(valor: 'ver', etiqueta: TextosSolicitud.verDocumentos),
        CobroOpcionHoja(
          valor: 'escanear',
          etiqueta: docs.isEmpty ? TextosSolicitud.escanearDocumento : TextosSolicitud.repetirEscaneo,
        ),
        if (docs.length > 1) const CobroOpcionHoja(valor: 'cambiar', etiqueta: TextosSolicitud.cambiarFoto),
      ],
    );
    if (!mounted) return;
    switch (o) {
      case 'ver':
        await mostrarDocumentos(
          context,
          imagenes: [
            for (final d in docs)
              ImagenDocumento.guardada(
                id: d.id,
                jpeg: d.contenido ?? d.miniatura!,
                ladoFijo: _ladosLeidos[d.id] ?? (d.tipo == 'cedula_reverso' ? LadoDocumento.reverso : LadoDocumento.frente),
              ),
          ],
        );
      case 'escanear':
        await _capturarDocumento(cfg, reemplazar: docs.isNotEmpty);
      case 'cambiar':
        await _cambiarFoto();
    }
  }

  /// Usa el rostro de la siguiente imagen del documento que tenga uno.
  Future<void> _cambiarFoto() async {
    final docs = _docsIdentidad;
    final desde = docs.indexWhere((d) => d.id == _avatarDe);
    for (var k = 1; k <= docs.length; k++) {
      final d = docs[(desde + k) % docs.length];
      if (d.id == _avatarDe || d.contenido == null) continue;
      try {
        final r = (await _lector.leer(d.contenido!)).rostro;
        if (r == null) continue;
        final recorte = await recortarRostro(d.contenido!, r);
        if (recorte == null || !mounted) continue;
        setState(() {
          _avatar = recorte;
          _avatarDe = d.id;
        });
        return;
      } on Object {
        // Sin rostro en esta imagen: la siguiente.
      }
    }
    // TODO(diseño): sin diseño para "no hay otro rostro"; aviso bajo la foto.
    if (mounted) setState(() => _mensajeCaptura = TextosSolicitud.sinOtraFoto);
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
    _autollenados.remove(CampoDocumento.fechaNacimiento);
    _cambio();
  }

  // TODO(diseño): sin diseño para el selector de país del teléfono (hoja de opciones de core).
  Future<void> _elegirPais(_Telefono t) async {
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
    if (p == null || p == t.pais) return;
    t.pais = p;
    t.control.text = FormateadorTelefono(p).formatear(t.control.text);
    _cambio();
  }

  // TODO(diseño): sin diseño para el selector del tipo de teléfono (hoja de opciones de core).
  Future<void> _elegirTipo(_Telefono t) async {
    final tipo = await mostrarCobroHojaOpciones<String>(
      context,
      titulo: TextosSolicitud.tipoDeTelefono,
      opciones: [for (final k in TiposTelefono.todos) CobroOpcionHoja(valor: k, etiqueta: TextosSolicitud.tipoTelefono(k))],
    );
    if (tipo == null || tipo == t.tipo) return;
    t.tipo = tipo;
    _cambio();
  }

  void _anadirTelefono() {
    final t = _nuevoTelefono(pais: _telefonos.lastOrNull?.pais);
    _telefonos.add(t);
    _cambio();
    t.foco.requestFocus();
  }

  void _quitarTelefono(_Telefono t) {
    if (_telefonos.length < 2) return;
    _telefonos.remove(t);
    // Se desecha después del cuadro (el campo aún lo usa en este).
    WidgetsBinding.instance.addPostFrameCallback((_) => t.dispose());
    _cambio();
  }

  /// Al menos uno, todos válidos y sin repetir. El primero es el principal.
  bool get _telefonosValidos {
    final numeros = [for (final t in _telefonos) t.e164];
    return numeros.isNotEmpty && numeros.every((n) => n != null) && numeros.toSet().length == numeros.length;
  }

  Future<void> _elegirFiador() async {
    final r = await CobroModal.mostrarGrande<(Cliente, EstadoFiador)>(
      context,
      builder: (_) => _ModalFiador(
        excluir: {for (final f in _fiadores) f.fiador.id},
        cedulaSolicitante: cedulaLimpia(_cedula.text),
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

  // ------------------------------------------------------------------ validación y envío

  String? _errorMonto(ConfigSolicitud cfg) {
    if (_monto.text.isEmpty) return null;
    final m = montoDesdeTexto(_monto.text, decimales: _decimales);
    if (m == null || m < cfg.montoMinimo || m > cfg.montoMaximo) {
      return TextosSolicitud.rangoMonto(_fmt(cfg.montoMinimo), _fmt(cfg.montoMaximo));
    }
    return null;
  }

  /// Paso 1: documento completo y sin problemas, datos válidos, teléfonos válidos, y la cédula no
  /// es cliente ni tiene otra solicitud activa.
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
        _telefonosValidos;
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

  /// Lo que impide continuar. TODO(diseño): los estados de error del paso 1 no tienen diseño; se
  /// muestran como texto bajo la foto.
  List<String> _avisos() => [
    ?_mensajeCaptura,
    if (_problema != null) [_problema!.titulo, ?_problema!.detalle].join('. '),
    if (_esCliente) TextosSolicitud.yaEsCliente,
    if (_solicitudActiva) TextosSolicitud.solicitudActiva,
  ];

  /// Número escrito (y fuera del campo) que no es válido o repite otro.
  bool _telefonoMalo(_Telefono tel) {
    if (tel.foco.hasFocus || tel.control.text.replaceAll(RegExp(r'\D'), '').length < 6) return false;
    final n = tel.e164;
    if (n == null) return true;
    return _telefonos.takeWhile((o) => !identical(o, tel)).any((o) => o.e164 == n);
  }

  /// Pantalla 7: foto del documento, datos de la identidad y teléfonos.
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
    final avisos = _avisos();
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.only(left: e.m, top: e.navArriba, right: e.m),
          child: CobroBarraNav(alVolver: () => Navigator.of(context).maybePop()),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(e.m, e.navArriba, e.m, e.m),
            children: [
              Center(
                child: CobroEntradaAvatar(
                  animar: widget.sesion != null,
                  child: CobroAvatar(
                    key: const Key('solicitud.avatar'),
                    lado: m.avatarPerfil,
                    imagen: _avatar == null ? null : MemoryImage(_avatar!),
                  ),
                ),
              ),
              SizedBox(height: e.sm),
              Center(
                child: CobroBotonPildora(
                  key: const Key('solicitud.foto'),
                  etiqueta: _avatar == null ? TextosSolicitud.agregarFoto : TextosSolicitud.editarFoto,
                  alPresionar: _procesando ? null : () => _opcionesFoto(cfg),
                ),
              ),
              for (final a in avisos) ...[
                SizedBox(height: e.s),
                CobroTextoAyuda(a, key: Key('solicitud.aviso.$a'), color: c.error),
              ],
              SizedBox(height: e.bloqueTexto),
              CobroGrupo(
                hijos: [
                  CobroFilaCampo(
                    key: const Key('solicitud.nombres'),
                    etiqueta: TextosSolicitud.nombres,
                    controlador: _nombres,
                    foco: _focos[CampoDocumento.nombres],
                    pista: TextosSolicitud.obligatorio,
                    mayusculas: TextCapitalization.words,
                    alCambiar: (_) => _editado(CampoDocumento.nombres),
                  ),
                  CobroFilaCampo(
                    key: const Key('solicitud.apellidos'),
                    etiqueta: TextosSolicitud.apellidos,
                    controlador: _apellidos,
                    foco: _focos[CampoDocumento.apellidos],
                    pista: TextosSolicitud.obligatorio,
                    mayusculas: TextCapitalization.words,
                    alCambiar: (_) => _editado(CampoDocumento.apellidos),
                  ),
                  CobroFilaCampo(
                    key: const Key('solicitud.cedula'),
                    etiqueta: TextosSolicitud.numero,
                    controlador: _cedula,
                    foco: _focos[CampoDocumento.cedula],
                    pista: TextosSolicitud.obligatorio,
                    // Todos los formatos admitidos son solo dígitos (ADR-019).
                    teclado: TextInputType.number,
                    formateadores: [FormateadorCedula(cfg.paisDocumento, tipoId)],
                    error: cedulaMala,
                    alCambiar: (_) => _editado(CampoDocumento.cedula),
                  ),
                  CobroFila(
                    key: const Key('solicitud.fecha'),
                    etiqueta: TextosSolicitud.nacimiento,
                    valor: _fechaIso == null ? TextosSolicitud.obligatorio : fechaCorta(_fechaIso!),
                    valorPista: _fechaIso == null,
                    chevron: true,
                    alTocar: _elegirFecha,
                  ),
                ],
              ),
              SizedBox(height: e.m),
              CobroGrupo(
                sangria: sangriaTelefono(t),
                hijos: [
                  for (final (k, tel) in _telefonos.indexed)
                    KeyedSubtree(
                      key: ObjectKey(tel),
                      child: CobroFilaTelefono(
                        key: Key('solicitud.telefono.$k'),
                        tipo: TextosSolicitud.tipoTelefono(tel.tipo),
                        prefijo: prefijoTelefono(tel.pais),
                        controlador: tel.control,
                        foco: tel.foco,
                        formateadores: [FormateadorTelefono(tel.pais)],
                        pista: TextosSolicitud.obligatorio,
                        error: _telefonoMalo(tel),
                        etiquetaQuitar: TextosSolicitud.quitarTelefono(TextosSolicitud.tipoTelefono(tel.tipo)),
                        etiquetaPais: TextosSolicitud.paisTelefono,
                        alQuitar: _telefonos.length > 1 ? () => _quitarTelefono(tel) : null,
                        alElegirTipo: () => _elegirTipo(tel),
                        alElegirPais: () => _elegirPais(tel),
                        alCambiar: (_) => _cambio(),
                        claveTipo: Key('solicitud.telefono.$k.tipo'),
                        clavePais: Key('solicitud.telefono.$k.pais'),
                        claveQuitar: Key('solicitud.telefono.$k.quitar'),
                      ),
                    ),
                  CobroFilaAnadir(
                    key: const Key('solicitud.anadirTelefono'),
                    texto: TextosSolicitud.anadirTelefono,
                    alTocar: _anadirTelefono,
                  ),
                ],
              ),
            ],
          ),
        ),
        CobroPieBoton(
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

  /// Nombre de la píldora del paso 2: primer nombre y primer apellido.
  String get _nombreCorto {
    String primera(String s) => s.trim().split(RegExp(r'\s+')).first;
    return [primera(_nombres.text), primera(_apellidos.text)].where((x) => x.isNotEmpty).join(' ');
  }

  /// Pantalla 6: monto, método, fiadores, notas y envío.
  Widget _paso2(BuildContext context, ConfigSolicitud cfg) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final estiloMonto = t.tipografia.montoGrande.copyWith(color: c.texto);
    final errorMonto = _errorMonto(cfg);
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.only(left: e.m, top: e.navArriba, right: e.m),
          child: CobroBarraPersona(
            claveVolver: const Key('solicitud.volver'),
            alVolver: () => _irA(1),
            etiquetaVolver: TextosSolicitud.volver,
            nombre: _nombreCorto,
            imagen: _avatar == null ? null : MemoryImage(_avatar!),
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
              if (cfg.maxFiadores > 0) ...[_grupoFiadores(context, cfg), SizedBox(height: e.m)],
              CobroGrupoNotas(
                key: const Key('solicitud.notas'),
                etiqueta: TextosSolicitud.notas,
                controlador: _nota,
                maximo: maximoNotas,
                claveCampo: const Key('solicitud.nota'),
                alCambiar: (_) => _cambio(),
              ),
              SizedBox(height: e.ayudaArriba),
              CobroTextoAyuda(cfg.consentimientoTexto, key: const Key('solicitud.consentimiento')),
            ],
          ),
        ),
        CobroPieBoton(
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

/// Letra de la sección de un nombre: la inicial sin tilde (Ñ aparte); "#" si no es una letra.
String letraDe(String nombre) {
  final n = nombre.trim();
  if (n.isEmpty) return '#';
  final l = n.substring(0, 1).toUpperCase();
  if (l == 'Ñ') return l;
  final b = sinTildes(l);
  return RegExp('^[A-Z]\$').hasMatch(b) ? b : '#';
}

/// Orden alfabético del español: sin tildes, con la Ñ después de la N.
int compararNombres(String a, String b) {
  String clave(String s) => sinTildes(s.replaceAll('ñ', '\u0001').replaceAll('Ñ', '\u0001')).replaceAll('\u0001', 'N~');
  return clave(a).compareTo(clave(b));
}

/// Modal "Añadir fiador" (11): clientes por sección (inicial del nombre) con índice A–Z a la
/// derecha y búsqueda local abajo (ClientesContract, sin conexión). Sin el solicitante ni los
/// fiadores ya añadidos; los no aptos se ven atenuados y no se pueden elegir. Elegir uno cierra el
/// modal y lo devuelve con su estado. "+" abre "Nuevo fiador".
class _ModalFiador extends ConsumerStatefulWidget {
  const _ModalFiador({required this.excluir, required this.cedulaSolicitante});
  final Set<String> excluir;
  final String cedulaSolicitante;

  @override
  ConsumerState<_ModalFiador> createState() => _EstadoModalFiador();
}

class _EstadoModalFiador extends ConsumerState<_ModalFiador> {
  final _busqueda = TextEditingController();
  final _desplazamiento = ScrollController();
  final Map<String, GlobalKey> _secciones = {};
  Timer? _pausa;
  List<(Cliente, EstadoFiador?)>? _resultados;
  bool _sinConexion = false;

  @override
  void initState() {
    super.initState();
    unawaited(_buscar());
  }

  @override
  void dispose() {
    _pausa?.cancel();
    _busqueda.dispose();
    _desplazamiento.dispose();
    super.dispose();
  }

  void _escribio(String _) {
    _pausa?.cancel();
    _pausa = Timer(const Duration(milliseconds: 200), () => unawaited(_buscar()));
  }

  Future<void> _buscar() async {
    final texto = _busqueda.text;
    final clientes = ref.read(registroModulosProvider).contrato<ClientesContract>();
    List<Cliente> encontrados;
    try {
      encontrados = await clientes.buscar(texto);
    } on Object {
      // TODO(diseño): sin diseño para la búsqueda que falla (sin datos locales).
      if (mounted) setState(() => _sinConexion = true);
      return;
    }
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
    r.sort((a, b) => compararNombres(a.$1.nombre, b.$1.nombre));
    if (!mounted || _busqueda.text != texto) return;
    setState(() {
      _resultados = r;
      _sinConexion = false;
    });
  }

  /// Salta a la sección de [letra] o, si no hay, a la siguiente que exista.
  void _irA(String letra) {
    final letras = letrasIndice;
    final desde = letras.indexOf(letra);
    for (final l in [...letras.skip(desde < 0 ? 0 : desde), '#']) {
      final ctx = _secciones[l]?.currentContext;
      if (ctx != null) {
        unawaited(Scrollable.ensureVisible(ctx));
        return;
      }
    }
  }

  // TODO(diseño): la pantalla "Crear fiador nuevo" no tiene diseño ni flujo todavía.
  Future<void> _crear() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => const CobroPantalla(
        claveVolver: Key('nuevoFiador.volver'),
        titulo: TextosSolicitud.nuevoFiador,
        hijos: [CobroTextoAyuda(TextosSolicitud.crearFiadorNoDisponible)],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final m = t.medidas;
    final ti = t.tipografia;
    final resultados = _resultados;
    final grupos = <String, List<(Cliente, EstadoFiador?)>>{};
    for (final r in resultados ?? const <(Cliente, EstadoFiador?)>[]) {
      (grupos[letraDe(r.$1.nombre)] ??= []).add(r);
    }
    final orden = [for (final l in [...letrasIndice, '#']) if (grupos.containsKey(l)) l];
    final abajo = MediaQuery.viewPaddingOf(context).bottom;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(left: e.modal, top: e.s, right: e.modal),
          child: CobroBarraNav(
            titulo: TextosSolicitud.anadirFiador,
            izquierda: CobroBotonNav(
              key: const Key('fiador.cerrar'),
              forma: CobroForma.cruz,
              etiqueta: TextosCore.cerrar,
              alPresionar: () => Navigator.of(context).pop(),
            ),
            derecha: CobroBotonNav(
              key: const Key('fiador.crear'),
              forma: CobroForma.mas,
              etiqueta: TextosSolicitud.crearFiador,
              alPresionar: _crear,
            ),
          ),
        ),
        SizedBox(height: e.listaModalArriba),
        Expanded(
          child: Stack(
            children: [
              ListView(
                controller: _desplazamiento,
                padding: EdgeInsets.only(left: e.modal, right: e.modal + e.listaConIndice, bottom: e.m),
                children: [
                  // TODO(diseño): sin diseño para la lista vacía ni sin datos locales.
                  if (_sinConexion)
                    const CobroTextoAyuda(TextosCore.sinConexion, key: Key('fiador.sinConexion'))
                  else if (resultados != null && resultados.isEmpty)
                    const CobroTextoAyuda(TextosSolicitud.sinResultados, key: Key('fiador.sinResultados')),
                  for (final (k, l) in orden.indexed) ...[
                    CobroLetraSeccion(l, key: _secciones.putIfAbsent(l, GlobalKey.new), primera: k == 0),
                    CobroGrupo(
                      sangria: e.fila + m.avatarFila + e.m,
                      hijos: [
                        for (final (cliente, estado) in grupos[l]!)
                          CobroFila(
                            key: Key('fiador.${cliente.id}'),
                            alto: m.filaOpcion,
                            inicio: CobroAvatar(lado: m.avatarFila),
                            etiqueta: cliente.nombre,
                            expandirEtiqueta: true,
                            fin: Text(
                              _estado(estado),
                              style: ti.valorFila.copyWith(color: (estado?.apto ?? false) ? c.exito : c.error),
                            ),
                            opaca: !(estado?.apto ?? false),
                            alTocar: (estado?.apto ?? false) ? () => Navigator.of(context).pop((cliente, estado!)) : null,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
              Positioned(
                top: 0,
                bottom: 0,
                right: e.margenIndice,
                child: Center(
                  child: CobroIndiceAlfabetico(
                    key: const Key('fiador.indice'),
                    etiqueta: TextosSolicitud.indiceAlfabetico,
                    alElegir: _irA,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(e.l, e.s, e.l, abajo > e.s ? abajo : e.s),
          child: CobroBuscador(
            key: const Key('fiador.buscar'),
            controlador: _busqueda,
            pista: TextosSolicitud.buscarFiadorPista,
            alCambiar: _escribio,
          ),
        ),
      ],
    );
  }

  /// Verde: "Apto" o "N fiadurías". Rojo: "En mora" o "N fiadurías" en el máximo.
  String _estado(EstadoFiador? e) {
    if (e == null || e.enMora) return TextosSolicitud.enMora;
    if (e.apto && e.fiaduriasActivas == 0) return TextosSolicitud.apto;
    return TextosSolicitud.fiadurias(e.fiaduriasActivas);
  }
}
