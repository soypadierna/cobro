import 'dart:async';
import 'dart:math' as math;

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
import '../preparacion/geometria.dart' show ImagenNoLegible;
import '../preparacion/preparacion.dart';
import '../servicio.dart';
import '../telefono.dart';
import '../textos.dart';
import 'vista_previa.dart';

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

/// Nueva solicitud (o corrección de una devuelta si [solicitudId] viene), en dos pasos: 1 la
/// identidad (documento y datos), 2 el crédito. Solo para un cliente nuevo (ADR-018): si la cédula
/// ya es cliente o tiene otra solicitud activa, no se pasa del paso 1.
class PantallaNuevaSolicitud extends ConsumerStatefulWidget {
  const PantallaNuevaSolicitud({
    super.key,
    this.solicitudId,
    this.fuente,
    this.lector,
    this.preparador,
    this.cedulaActiva,
  });

  final String? solicitudId;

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

  String? _fechaIso;
  String? _paisTelefono;

  /// Tipo de identificación (cédula, DIMEX…): lo reconoce la lectura (no se elige a mano).
  String? _identificacion;

  /// Confianza de cada campo llenado por la lectura: una lectura peor no pisa una mejor.
  final Map<CampoDocumento, double> _confianzas = {};
  List<DocumentoLocal> _docs = [];
  bool _procesando = false;
  CobroEstadoProceso? _lectura;

  /// Paso real del análisis en curso (P6); null cuando no se analiza nada.
  String? _paso;

  /// Imagen que se analiza (o la última analizada, con el color de su resultado).
  String? _analisisId;
  CobroEstadoProceso? _analisisResultado;
  String? _mensajeCaptura;

  /// Lado reconocido por la lectura de cada imagen (id → lado).
  final Map<String, LadoDocumento> _ladosLeidos = {};

  /// Tipo y número (con formato válido) leídos de cada imagen: deben coincidir entre las imágenes.
  final Map<String, ({String? tipo, String? numero})> _identidadLeida = {};

  /// Problema con las imágenes del documento (mismo lado dos veces, documento no reconocido…):
  /// las imágenes se marcan y no se puede continuar hasta quitar una.
  ({String motivo, String titulo, String? detalle, Set<String> docs})? _problema;
  Uint8List? _avatar;
  String? _avatarDe;

  /// Campos leídos con baja confianza: se resaltan hasta que el analista los revisa.
  final Set<CampoDocumento> _dudosos = {};
  final Set<CampoDocumento> _autollenados = {};
  bool _desplegado = false;
  bool _esCliente = false;

  /// Otra solicitud activa con la misma cédula (en el servidor o pendiente de envío aquí).
  bool _solicitudActiva = false;

  /// Paso de la pantalla (P2): 1 identidad, 2 crédito.
  int _etapa = 1;
  bool _verificandoCedula = false;
  Timer? _verificacion;
  String? _metodo;
  Cliente? _fiador;
  EstadoFiador? _estadoFiador;
  bool _consentimiento = false;
  bool _enviando = false;
  String? _error;
  bool _cargado = false;
  Timer? _guardado;

  late final FuenteCaptura _fuente = widget.fuente ?? ref.read(fuenteCapturaProvider);
  LectorDocumento get _lector => widget.lector ?? lectorPlataforma(ref.read(clienteApiProvider));
  PreparadorDocumento get _preparador => widget.preparador ?? preparadorPlataforma(ref.read(clienteApiProvider));

  ServicioSolicitudesApp? get _servicio => ref.read(servicioSolicitudesProvider);
  AlmacenSolicitudes? get _almacen => _servicio?.almacen;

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
    unawaited(_cargar());
  }

  @override
  void dispose() {
    _guardado?.cancel();
    _verificacion?.cancel();
    for (final c in [_cedula, _nombres, _apellidos, _telefono, _monto, _nota]) {
      c.dispose();
    }
    for (final f in _focos.values) {
      f.dispose();
    }
    super.dispose();
  }

  ConfigSolicitud? get _cfg => ref.read(configSolicitudProvider);
  // Sin config la pantalla no se usa (muestra el error): '' no elige ningún país.
  String get _paisDocumento => _cfg?.paisDocumento ?? '';
  String get _pais => _paisTelefono ?? _cfg?.paisTelefono ?? '';

  /// El tipo de identificación vigente: el leído o elegido si la configuración lo admite; si no,
  /// el primero de la configuración.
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
      if (previa.fiadorClienteId != null) {
        final clientes = ref.read(registroModulosProvider).contrato<ClientesContract>();
        _fiador = Cliente(
          id: previa.fiadorClienteId!,
          cedula: '',
          nombre: previa.fiadorNombre ?? previa.fiadorClienteId!,
        );
        try {
          _estadoFiador = await clientes.evaluarFiador(previa.fiadorClienteId!);
        } on ClienteNoEncontrado {
          _fiador = null;
        }
      }
      _desplegado = _reenvio;
    }
    // Método por defecto de la config (P9), si el borrador no trae uno.
    _metodo ??= _cfg?.metodoPorDefecto;
    if (mounted) setState(() => _cargado = true);
    if (_cedula.text.isNotEmpty) _verificarCliente();
    unawaited(_rostroDeBorrador());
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

  SolicitudLocal _armar({String estado = EstadoLocal.borrador}) => SolicitudLocal(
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
    fiadorClienteId: _fiador?.id,
    fiadorNombre: _fiador?.nombre,
    nota: _nota.text,
    consentimientoAt: _consentimiento ? DateTime.now().toUtc() : null,
    consentimientoVersion: _consentimiento ? versionConsentimiento : null,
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

  /// Consulta (con pausa) si la cédula ya es cliente: entonces no se puede enviar.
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
      final clientes = ref.read(registroModulosProvider).contrato<ClientesContract>();
      Future<Cliente?> cliente() async {
        try {
          return await clientes.buscarPorCedula(cedula);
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

  Future<void> _agregarDocumento(ConfigSolicitud cfg) async {
    final opcion = await mostrarCobroHojaOpciones<String>(
      context,
      titulo: TextosSolicitud.agregarDocumento,
      opciones: [
        if (_fuente.puedeUsarCamara)
          const CobroOpcionHoja(
            valor: 'camara',
            etiqueta: TextosSolicitud.tomarFoto,
            detalle: TextosSolicitud.tomarFotoDetalle,
            icono: Icons.photo_camera_outlined,
          ),
        const CobroOpcionHoja(
          valor: 'galeria',
          etiqueta: TextosSolicitud.elegirImagen,
          detalle: TextosSolicitud.elegirImagenDetalle,
          icono: Icons.image_outlined,
        ),
      ],
    );
    if (opcion == null) return;
    // Lado provisional: los que falten, en orden. La lectura lo corrige (frente o reverso).
    final faltan = _faltantes(cfg);
    final tipo = faltan.firstOrNull ?? cfg.documentosOpcionales.lastOrNull ?? cfg.tiposDocumento.first;
    final esIdentidad = tipo.startsWith('cedula');
    final faltanIdentidad = faltan.where((t) => t.startsWith('cedula')).toList();
    // De la galería, hasta las que falten del documento (2 con cédula, 1 con DIMEX).
    final maximo = esIdentidad ? math.max(1, faltanIdentidad.length) : 1;
    final camara = opcion == 'camara';
    setState(() => _mensajeCaptura = null);
    try {
      while (mounted) {
        final capturas = camara ? [?await _fuente.tomarFoto()] : await _fuente.elegirImagenes(maximo);
        if (capturas.isEmpty || !mounted) return;
        if (!esIdentidad) {
          await _guardarImagen(cfg, capturas.first, tipo, await procesarImagen(capturas.first.bytes));
          return;
        }
        // 1. Preparar: recorte, perspectiva y orientación por contenido. La original no se guarda.
        setState(() {
          _procesando = true;
          _paso = TextosSolicitud.detectandoDocumento;
        });
        final preparadas = <DocumentoPreparado?>[];
        try {
          for (final c in capturas) {
            try {
              preparadas.add(await _preparador.preparar(c.bytes));
            } on DocumentoNoDetectado {
              preparadas.add(null);
            }
          }
        } finally {
          if (mounted) {
            setState(() {
              _procesando = false;
              _paso = null;
            });
          }
        }
        if (!mounted) return;
        // 2. Previsualizar: si en alguna no se detectó el documento, no se puede usar.
        final decision = await mostrarVistaPrevia(
          context,
          imagenes: [for (final p in preparadas) p?.jpeg],
          camara: camara,
        );
        if (decision == DecisionVistaPrevia.repetir) continue;
        if (decision == null || preparadas.contains(null) || !mounted) return;
        for (var i = 0; i < capturas.length; i++) {
          final provisional = i < faltanIdentidad.length ? faltanIdentidad[i] : tipo;
          await _analizarYGuardar(cfg, capturas[i], provisional, preparadas[i]!);
          if (!mounted) return;
        }
        return;
      }
    } on ImagenInvalida {
      if (mounted) setState(() => _mensajeCaptura = TextosSolicitud.errorImagen);
    } on ImagenNoLegible {
      if (mounted) setState(() => _mensajeCaptura = TextosSolicitud.errorImagen);
    } on ErrorConexion {
      if (mounted) setState(() => _mensajeCaptura = TextosSolicitud.errorPreparar);
    } on ErrorApi {
      if (mounted) setState(() => _mensajeCaptura = TextosSolicitud.errorPreparar);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
    _cambio();
  }

  /// Comprime y guarda una imagen que no es del documento de identidad.
  Future<void> _guardarImagen(ConfigSolicitud cfg, Captura captura, String tipo, ImagenProcesada imagen) async {
    final ubicacion = await ubicacionActual();
    final doc = _nuevoDocumento(captura, tipo, imagen, ubicacion);
    await _guardarBorrador();
    await _almacen?.guardarDocumento(doc);
    if (mounted) setState(() => _docs = [..._docs, doc]);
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

  /// 3. Analizar la foto preparada a resolución completa; 4. comprimir; 5. guardar.
  Future<void> _analizarYGuardar(
    ConfigSolicitud cfg,
    Captura captura,
    String tipo,
    DocumentoPreparado preparada,
  ) async {
    setState(() => _procesando = true);
    final gps = ubicacionActual();
    // Mientras se analiza, la miniatura es la foto preparada (en memoria; aún no se guarda nada).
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
      _analisisId = id;
      _analisisResultado = null;
    });
    final leido = await _leer(provisional, preparada.jpeg, cfg);
    if (mounted) {
      // El borde de la miniatura pasa al color del resultado de esta imagen.
      setState(() {
        _paso = null;
        _analisisResultado = leido == null || (_problema?.docs.contains(id) ?? false)
            ? CobroEstadoProceso.fallido
            : (_lectura == CobroEstadoProceso.correcto ? CobroEstadoProceso.correcto : CobroEstadoProceso.dudoso);
      });
    }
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

  /// OCR + extracción + rostro sobre la foto preparada a resolución completa (más que la guardada).
  /// Devuelve la confianza del OCR y el lado reconocido, o null si no se pudo leer.
  Future<({double? confianza, LadoDocumento? lado})?> _leer(
    DocumentoLocal doc,
    Uint8List analisis,
    ConfigSolicitud cfg,
  ) async {
    final LecturaDocumento lectura;
    try {
      lectura = await _lector.leer(
        analisis,
        alPaso: (paso) {
          if (!mounted) return;
          setState(
            () => _paso = switch (paso) {
              PasoLectura.codigos => TextosSolicitud.leyendoCodigo,
              PasoLectura.texto => TextosSolicitud.leyendoTexto,
              PasoLectura.codigosYTexto => TextosSolicitud.leyendoCodigoYTexto,
              PasoLectura.rostro => TextosSolicitud.buscandoRostro,
            },
          );
        },
      );
    } on Exception {
      setState(() {
        _lectura = CobroEstadoProceso.fallido;
        _desplegado = true;
      });
      return null;
    }
    if (lectura.rostro != null) unawaited(_ponerAvatar(doc, analisis, lectura.rostro!));
    await _mostrarPaso(TextosSolicitud.extrayendoDatos);
    final resultado = extractorPara(cfg.paisDocumento).extraer(lectura);
    final valores = resultado.campos;
    final controladores = {
      CampoDocumento.cedula: _cedula,
      CampoDocumento.nombres: _nombres,
      CampoDocumento.apellidos: _apellidos,
    };
    var cedulaCambio = false;
    // Con otra imagen ya leída se compara que sean del mismo documento (P8).
    if (_identidadLeida.keys.any((k) => k != doc.id && _docs.any((d) => d.id == k))) {
      await _mostrarPaso(TextosSolicitud.verificandoCoincidencias);
    }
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
          c!.text = valor;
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
      if (_lectura != CobroEstadoProceso.correcto) _desplegado = true;
    });
    if (cedulaCambio) _verificarCliente();
    return (confianza: lectura.confianza, lado: ladoPorContenido(lectura, resultado));
  }

  /// Muestra el paso y deja que se pinte antes de seguir (los pasos de extracción y verificación
  /// son rápidos; sin esto no se verían nunca). No agrega esperas inventadas.
  Future<void> _mostrarPaso(String paso) async {
    if (!mounted) return;
    setState(() => _paso = paso);
    await WidgetsBinding.instance.endOfFrame;
  }

  /// Muestra la imagen completa (en este módulo solo hay imágenes del documento de identidad).
  Future<void> _verImagen(DocumentoLocal d) async {
    final bytes = d.contenido ?? d.miniatura;
    if (bytes == null) return;
    await mostrarCobroVisorImagen(context, titulo: TextosSolicitud.tipo(d.tipo), imagen: MemoryImage(bytes));
  }

  Future<void> _quitar(DocumentoLocal d) async {
    await _almacen?.quitarDocumento(d.id);
    setState(() {
      _docs = _docs.where((x) => x.id != d.id).toList();
      _ladosLeidos.remove(d.id);
      _identidadLeida.remove(d.id);
      if (_problema?.docs.contains(d.id) ?? false) _problema = null;
      if (_analisisId == d.id) {
        _analisisId = null;
        _analisisResultado = null;
      }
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

  Future<void> _elegirMetodo(ConfigSolicitud cfg) async {
    final m = await mostrarCobroHojaOpciones<String>(
      context,
      titulo: TextosSolicitud.metodo,
      opciones: [for (final m in cfg.metodos) CobroOpcionHoja(valor: m, etiqueta: m)],
    );
    if (m != null) {
      _metodo = m;
      _cambio();
    }
  }

  Future<void> _elegirFiador() async {
    final r = await CobroModal.mostrar<(Cliente, EstadoFiador)>(
      context,
      pantallaCompleta: true,
      builder: (_) => const _HojaFiador(),
    );
    if (r == null) return;
    if (r.$1.id.isEmpty) {
      _fiador = null;
      _estadoFiador = null;
    } else {
      _fiador = r.$1;
      _estadoFiador = r.$2;
    }
    _cambio();
  }

  Future<void> _editarNota() async {
    await CobroModal.mostrar<void>(
      context,
      // Pantalla completa: el campo de varias líneas y el teclado necesitan espacio.
      pantallaCompleta: true,
      builder: (context) => CobroHoja(
        titulo: TextosSolicitud.nota,
        hijos: [
          CobroCampo(
            key: const Key('solicitud.nota'),
            etiqueta: TextosSolicitud.nota,
            controller: _nota,
            lineas: 4,
            maxLargo: 500,
            alCambiar: (_) => _cambio(),
          ),
        ],
        pie: CobroBotonPrincipal(
          key: const Key('solicitud.notaListo'),
          etiqueta: TextosSolicitud.listo,
          alPresionar: () => Navigator.of(context).pop(),
        ),
      ),
    );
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

  /// Paso 1: documento completo y sin problemas, datos válidos y revisados, y la cédula no es
  /// cliente ni tiene otra solicitud activa.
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
        _dudosos.isEmpty;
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
        telefonoE164(_pais, _telefono.text) != null &&
        m != null &&
        m >= cfg.montoMinimo &&
        m <= cfg.montoMaximo &&
        _metodo != null &&
        cfg.metodos.contains(_metodo) &&
        (_fiador == null || (_estadoFiador?.apto ?? false)) &&
        _consentimiento;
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
      await servicio.almacen.guardar(_armar(estado: previa?.estado ?? EstadoLocal.borrador));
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

  /// Título y motivo del estado de la lectura (más lo que falte por cargar).
  CobroEstadoLectura? _estadoLectura(ConfigSolicitud cfg) {
    final faltan = _faltantes(cfg);
    final falta = faltan.isEmpty ? null : TextosSolicitud.faltan(faltan.map(TextosSolicitud.tipo).toList());
    if (_mensajeCaptura != null) {
      return CobroEstadoLectura(estado: CobroEstadoProceso.fallido, titulo: _mensajeCaptura!, subtitulo: falta);
    }
    final problema = _problema;
    if (problema != null) {
      return CobroEstadoLectura(
        estado: CobroEstadoProceso.fallido,
        titulo: problema.titulo,
        subtitulo: problema.detalle,
      );
    }
    final estado = _lectura ?? (_procesando ? CobroEstadoProceso.procesando : null);
    if (estado == null) return null;
    // Lectura dudosa ya revisada por el analista (nada resaltado): se puede continuar.
    if (estado == CobroEstadoProceso.dudoso && _dudosos.isEmpty && !_procesando) {
      return CobroEstadoLectura(
        estado: CobroEstadoProceso.correcto,
        titulo: TextosSolicitud.datosRevisados,
        subtitulo: falta,
      );
    }
    final revisar = [
      for (final c in CampoDocumento.values)
        if (_dudosos.contains(c)) TextosSolicitud.camposRevisar[c.name] ?? c.name,
    ];
    final (titulo, motivo) = switch (estado) {
      CobroEstadoProceso.procesando => (_paso ?? TextosSolicitud.leyendo, null),
      CobroEstadoProceso.correcto => (TextosSolicitud.lecturaCorrecta, null),
      CobroEstadoProceso.dudoso => (
        TextosSolicitud.lecturaDudosa,
        revisar.isEmpty ? null : TextosSolicitud.revisa(revisar),
      ),
      CobroEstadoProceso.fallido => (TextosSolicitud.lecturaFallida, TextosSolicitud.escribeDatos),
    };
    final subtitulo = [?motivo, if (estado != CobroEstadoProceso.procesando) ?falta].join('\n');
    return CobroEstadoLectura(estado: estado, titulo: titulo, subtitulo: subtitulo.isEmpty ? null : subtitulo);
  }

  /// Miniatura de una imagen; la que se analiza lleva el marco animado (P6).
  Widget _miniatura(CobroTokens t, DocumentoLocal d) {
    final miniatura = CobroMiniaturaCarga(
      key: Key('solicitud.doc.${d.id}'),
      imagen: d.miniatura == null
          ? Icon(Icons.description_outlined, color: t.colores.textoSecundario)
          : Image.memory(d.miniatura!, gaplessPlayback: true),
      etiqueta: TextosSolicitud.tipoCorto(d.tipo),
      etiquetaQuitar: TextosSolicitud.quitarImagen(TextosSolicitud.tipoCorto(d.tipo)),
      alTocar: d.contenido == null && d.miniatura == null ? null : () => _verImagen(d),
      alQuitar: _procesando ? null : () => _quitar(d),
      marcada: _problema?.docs.contains(d.id) ?? false,
    );
    if (d.id != _analisisId) return miniatura;
    return CobroAnalisisDocumento(
      key: const Key('solicitud.analisis'),
      resultado: _analisisResultado,
      paso: _analisisResultado == null ? _paso : null,
      hijo: miniatura,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final cfg = ref.watch(configSolicitudProvider);
    final titulo = _reenvio ? TextosSolicitud.corregir : TextosSolicitud.nueva;
    if (cfg == null || !_cargado) {
      return CobroScaffoldModal(
        volver: true,
        titulo: titulo,
        hijos: [if (cfg == null && _cargado) const CobroMensaje(texto: TextosCore.errorInesperado)],
      );
    }
    final gap = SizedBox(height: t.espacios.m);
    final faltan = _faltantes(cfg);
    final tipoId = _tipoId(cfg);
    final cedulaMala =
        _cedula.text.isNotEmpty &&
        !(_focos[CampoDocumento.cedula]?.hasFocus ?? false) &&
        !identificacionValida(_cedula.text, pais: cfg.paisDocumento, tipo: tipoId);
    final hayCedula = _docs.any((d) => d.tipo.startsWith('cedula'));
    final verDatos =
        (hayCedula && _lectura != CobroEstadoProceso.procesando && !_procesando) ||
        _cedula.text.isNotEmpty ||
        _nombres.text.isNotEmpty;
    final nombre = '${_nombres.text.trim()} ${_apellidos.text.trim()}'.trim();
    final telefonoEscrito = _telefono.text.replaceAll(RegExp(r'\D'), '');
    final telefonoMalo = telefonoEscrito.length >= 6 && telefonoE164(_pais, _telefono.text) == null;

    final continuar = _etapa == 1;
    // "Volver" en el paso 2 regresa al 1 (también el botón atrás del sistema). Salir guarda el
    // borrador (cifrado, sin conexión).
    return PopScope(
      canPop: continuar,
      onPopInvokedWithResult: (salio, _) {
        if (salio) {
          _guardado?.cancel();
          unawaited(_guardarBorrador());
        } else {
          _irA(1);
        }
      },
      child: CobroScaffoldModal(
        key: ValueKey('solicitud.etapa.$_etapa'),
        volver: true,
        titulo: titulo,
        subtitulo: TextosSolicitud.pasoDe(_etapa, 2),
        alCerrar: continuar ? null : () => _irA(1),
        pie: continuar
            ? CobroBotonPrincipal(
                key: const Key('solicitud.continuar'),
                etiqueta: TextosSolicitud.continuar,
                alPresionar: _identidadValida(cfg) ? () => _irA(2) : null,
              )
            // El error del envío va junto al botón: ahí está el usuario cuando lo toca.
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    CobroMensaje(key: const Key('solicitud.error'), texto: _error!),
                    SizedBox(height: t.espacios.sm),
                  ],
                  CobroBotonPrincipal(
                    key: const Key('solicitud.enviar'),
                    etiqueta: _reenvio ? TextosSolicitud.reenviar : TextosSolicitud.enviar,
                    alPresionar: _valida(cfg) ? _enviar : null,
                    cargando: _enviando,
                  ),
                ],
              ),
        hijos: continuar
            ? [
                CobroZonaCarga(
                  key: const Key('solicitud.documentos'),
                  titulo: TextosSolicitud.subirImagenes,
                  subtitulo:
                      _mensajeCaptura ??
                      (faltan.toSet().containsAll(const ['cedula_frente', 'cedula_reverso'])
                          ? TextosSolicitud.cedulaAmbosLados
                          : (faltan.isEmpty
                                ? null
                                : (tipoId == TiposIdentificacion.dimex && _docs.isEmpty
                                      ? TextosSolicitud.dimexFrente
                                      : TextosSolicitud.faltan(faltan.map(TextosSolicitud.tipo).toList())))),
                  etiquetaAgregar: TextosSolicitud.agregarDocumento,
                  alAgregar: _procesando ? null : () => _agregarDocumento(cfg),
                  // Con el documento completo y sin imágenes opcionales no hay nada más que agregar.
                  mostrarAgregar: faltan.isNotEmpty || cfg.documentosOpcionales.isNotEmpty,
                  tituloCargado: TextosSolicitud.identificacion(tipoId),
                  elementos: [for (final d in _docs) _miniatura(t, d)],
                  estado: _estadoLectura(cfg),
                ),

                if (verDatos) ...[
                  gap,
                  CobroTarjetaPersona(
                    key: const Key('solicitud.datos'),
                    nombre: nombre.isEmpty ? TextosSolicitud.completaDatos : nombre,
                    nombreVacio: nombre.isEmpty,
                    // Tipo y número: "Cédula · 1 1234 0567" (el tipo lo reconoce la lectura).
                    detalle: _cedula.text.isEmpty ? '' : '${TextosSolicitud.identificacion(tipoId)} · ${_cedula.text}',
                    avatar: _avatar == null ? null : MemoryImage(_avatar!),
                    desplegado: _desplegado,
                    alAlternar: () => setState(() => _desplegado = !_desplegado),
                    etiquetaDesplegar: TextosSolicitud.desplegarDatos,
                    etiquetaPlegar: TextosSolicitud.plegarDatos,
                    hijos: [
                      CobroGrupoCampos(
                        hijos: [
                          CobroCampoEnLinea(
                            key: const Key('solicitud.nombres'),
                            etiqueta: TextosSolicitud.nombres,
                            controller: _nombres,
                            focusNode: _focos[CampoDocumento.nombres],
                            capitalizacion: TextCapitalization.words,
                            dudoso: _dudosos.contains(CampoDocumento.nombres),
                            alCambiar: (_) => _editado(CampoDocumento.nombres),
                          ),
                          CobroCampoEnLinea(
                            key: const Key('solicitud.apellidos'),
                            etiqueta: TextosSolicitud.apellidos,
                            controller: _apellidos,
                            focusNode: _focos[CampoDocumento.apellidos],
                            capitalizacion: TextCapitalization.words,
                            dudoso: _dudosos.contains(CampoDocumento.apellidos),
                            alCambiar: (_) => _editado(CampoDocumento.apellidos),
                          ),
                        ],
                      ),
                      CobroGrupoCampos(
                        hijos: [
                          CobroCampoEnLinea(
                            key: const Key('solicitud.cedula'),
                            etiqueta: TextosSolicitud.numeroIdentificacion(tipoId),
                            controller: _cedula,
                            focusNode: _focos[CampoDocumento.cedula],
                            // Todos los formatos admitidos son solo dígitos (ADR-019).
                            teclado: TextInputType.number,
                            formateadores: [FormateadorCedula(cfg.paisDocumento, tipoId)],
                            dudoso: _dudosos.contains(CampoDocumento.cedula),
                            error: cedulaMala ? TextosSolicitud.numeroInvalido : null,
                            alCambiar: (_) => _editado(CampoDocumento.cedula),
                          ),
                        ],
                      ),
                      CobroFilaChip(
                        key: const Key('solicitud.fecha'),
                        icono: Icons.calendar_today_outlined,
                        titulo: TextosSolicitud.nacimiento,
                        valor: _fechaIso == null ? TextosSolicitud.elegir : fechaCorta(_fechaIso!),
                        valorSeleccionado: _fechaIso != null,
                        compacta: true,
                        dudoso: _dudosos.contains(CampoDocumento.fechaNacimiento),
                        alTocar: _elegirFecha,
                      ),
                    ],
                  ),
                  if (_esCliente) ...[
                    SizedBox(height: t.espacios.sm),
                    const CobroMensaje(key: Key('solicitud.yaEsCliente'), texto: TextosSolicitud.yaEsCliente),
                  ],
                ],
                if (_solicitudActiva) ...[
                  gap,
                  const CobroMensaje(key: Key('solicitud.activa'), texto: TextosSolicitud.solicitudActiva),
                ],
              ]
            : [
                // Paso 2: la identidad ya validada, fija (se corrige volviendo al paso 1).
                CobroTarjetaPersona(
                  key: const Key('solicitud.resumen'),
                  nombre: nombre,
                  detalle: '${TextosSolicitud.identificacion(tipoId)} · ${_cedula.text}',
                  avatar: _avatar == null ? null : MemoryImage(_avatar!),
                ),
                gap,
                CobroCampoTelefono(
                  key: const Key('solicitud.telefono'),
                  pais: _pais,
                  prefijo: prefijoTelefono(_pais),
                  controller: _telefono,
                  etiqueta: TextosSolicitud.telefono,
                  etiquetaPais: TextosSolicitud.paisTelefono,
                  alTocarPais: _elegirPais,
                  formateadores: [FormateadorTelefono(_pais)],
                  error: telefonoMalo ? TextosSolicitud.telefonoInvalido : null,
                  alCambiar: (_) => _cambio(),
                ),
                gap,
                CobroCampo(
                  key: const Key('solicitud.monto'),
                  etiqueta: TextosSolicitud.monto,
                  controller: _monto,
                  teclado: TextInputType.number,
                  prefijo: prefijoMoneda(_moneda),
                  pista: '0',
                  formateadores: [FormateadorMiles()],
                  // El rango solo se muestra si el monto queda fuera de él.
                  error: _errorMonto(cfg),
                  alCambiar: (_) => _cambio(),
                ),
                SizedBox(height: t.espacios.s),
                CobroFilaChip(
                  key: const Key('solicitud.metodo'),
                  icono: Icons.credit_card_outlined,
                  titulo: TextosSolicitud.metodo,
                  valor: _metodo ?? TextosSolicitud.elegir,
                  valorSeleccionado: _metodo != null,
                  alTocar: () => _elegirMetodo(cfg),
                ),
                CobroFilaChip(
                  key: const Key('solicitud.fiador'),
                  icono: Icons.person_outline_rounded,
                  titulo: TextosSolicitud.fiador,
                  valor: _fiador?.nombre ?? TextosSolicitud.ninguno,
                  detalle: _fiador != null && (_estadoFiador?.apto ?? false) ? TextosSolicitud.fiadorApto : null,
                  error: _fiador != null && !(_estadoFiador?.apto ?? false) ? motivoFiador(_estadoFiador) : null,
                  alTocar: _elegirFiador,
                ),
                CobroFilaChip(
                  key: const Key('solicitud.notaFila'),
                  icono: Icons.sticky_note_2_outlined,
                  titulo: TextosSolicitud.nota,
                  valor: _nota.text.trim().isEmpty ? TextosSolicitud.opcional : _nota.text.trim(),
                  valorSeleccionado: _nota.text.trim().isNotEmpty,
                  alTocar: _editarNota,
                ),
                SizedBox(height: t.espacios.s),
                CobroCasilla(
                  key: const Key('solicitud.consentimiento'),
                  valor: _consentimiento,
                  texto: TextosSolicitud.consentimiento,
                  alCambiar: (v) {
                    _consentimiento = v;
                    _cambio();
                  },
                ),
              ],
      ),
    );
  }
}

String motivoFiador(EstadoFiador? e) {
  if (e == null) return TextosSolicitud.fiadorEnMora;
  if (e.enMora) return TextosSolicitud.fiadorEnMora;
  return TextosSolicitud.fiadorMaximo(e.fiaduriasActivas);
}

/// Búsqueda del fiador por cédula (ClientesContract): el fiador sí es un cliente existente.
/// Devuelve (cliente, estado) o un cliente con id vacío para "sin fiador".
class _HojaFiador extends ConsumerStatefulWidget {
  const _HojaFiador();

  @override
  ConsumerState<_HojaFiador> createState() => _EstadoHojaFiador();
}

class _EstadoHojaFiador extends ConsumerState<_HojaFiador> {
  final _cedula = TextEditingController();
  Cliente? _cliente;
  EstadoFiador? _estado;
  bool _buscado = false;
  bool _buscando = false;

  @override
  void dispose() {
    _cedula.dispose();
    super.dispose();
  }

  Future<void> _buscar() async {
    setState(() => _buscando = true);
    final clientes = ref.read(registroModulosProvider).contrato<ClientesContract>();
    final c = await clientes.buscarPorCedula(cedulaLimpia(_cedula.text));
    final e = c == null ? null : await clientes.evaluarFiador(c.id);
    if (!mounted) return;
    setState(() {
      _cliente = c;
      _estado = e;
      _buscado = true;
      _buscando = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = _cliente;
    final e = _estado;
    return CobroHoja(
      titulo: TextosSolicitud.buscarFiador,
      hijos: [
        CobroCampo(
          key: const Key('fiador.cedula'),
          etiqueta: TextosSolicitud.cedulaFiador,
          controller: _cedula,
          teclado: TextInputType.number,
          accionTeclado: TextInputAction.search,
          alEnviar: (_) => _buscar(),
        ),
        SizedBox(height: t.espacios.sm),
        CobroBotonPrincipal(
          key: const Key('fiador.buscar'),
          etiqueta: TextosSolicitud.buscar,
          alPresionar: _buscar,
          cargando: _buscando,
        ),
        if (_buscado) ...[
          SizedBox(height: t.espacios.m),
          if (c == null || e == null)
            const CobroMensaje(texto: TextosSolicitud.clienteNoEncontrado, tono: CobroTono.advertencia)
          else ...[
            CobroMensaje(
              key: const Key('fiador.estado'),
              texto: '${c.nombre}: ${e.apto ? TextosSolicitud.fiadorApto : motivoFiador(e)}',
              tono: e.apto ? CobroTono.exito : CobroTono.error,
            ),
            SizedBox(height: t.espacios.sm),
            CobroBotonPrincipal(
              key: const Key('fiador.usar'),
              etiqueta: TextosSolicitud.usarFiador,
              alPresionar: () => Navigator.of(context).pop((c, e)),
            ),
          ],
        ],
        SizedBox(height: t.espacios.s),
        TextButton(
          onPressed: () => Navigator.of(context).pop((
            const Cliente(id: '', cedula: '', nombre: ''),
            const EstadoFiador(enMora: false, fiaduriasActivas: 0, apto: true),
          )),
          child: const Text(TextosSolicitud.quitarFiador),
        ),
      ],
    );
  }
}
