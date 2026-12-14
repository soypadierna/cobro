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
import '../servicio.dart';
import '../textos.dart';

/// Formatea el monto con puntos de miles mientras se escribe.
class FormateadorMiles extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) {
    final t = agruparMiles(nuevo.text);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/// Divide un nombre completo en nombres y apellidos (heurística: 2 + 2). Siempre se pide revisar.
(String, String) separarNombre(String completo) {
  final p = completo.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  if (p.length <= 1) return (p.join(' '), '');
  final corte = p.length >= 4 ? 2 : (p.length == 3 ? 1 : 1);
  return (p.sublist(0, corte).join(' '), p.sublist(corte).join(' '));
}

/// Nueva solicitud (o corrección de una devuelta si [solicitudId] viene).
class PantallaNuevaSolicitud extends ConsumerStatefulWidget {
  const PantallaNuevaSolicitud({super.key, this.solicitudId, this.fuente, this.lector});

  final String? solicitudId;

  /// Para pruebas: reemplazan la cámara/galería y el lector de la plataforma.
  final FuenteCaptura? fuente;
  final LectorDocumento? lector;

  @override
  ConsumerState<PantallaNuevaSolicitud> createState() => _EstadoNuevaSolicitud();
}

class _EstadoNuevaSolicitud extends ConsumerState<PantallaNuevaSolicitud> {
  late final String _id = widget.solicitudId ?? const Uuid().v7();
  late final DateTime _creado = DateTime.now().toUtc();
  bool get _reenvio => widget.solicitudId != null;

  final _cedulaBusqueda = TextEditingController();
  final _cedula = TextEditingController();
  final _nombres = TextEditingController();
  final _apellidos = TextEditingController();
  final _fecha = TextEditingController();
  final _monto = TextEditingController();
  final _nota = TextEditingController();

  bool _existente = false;
  Cliente? _cliente;
  String? _mensajeBusqueda;
  List<DocumentoLocal> _docs = [];
  bool _procesando = false;
  String? _mensajeCaptura;
  final Set<CampoDocumento> _dudosos = {};
  final Set<CampoDocumento> _autollenados = {};
  bool _nombreSeparado = false;
  bool _datosConfirmados = false;
  String? _metodo;
  Cliente? _fiador;
  EstadoFiador? _estadoFiador;
  bool _consentimiento = false;
  bool _enviando = false;
  String? _error;
  bool _cargado = false;
  Timer? _guardado;

  late final FuenteCaptura _fuente = widget.fuente ?? ref.read(fuenteCapturaProvider);

  ServicioSolicitudesApp? get _servicio => ref.read(servicioSolicitudesProvider);
  AlmacenSolicitudes? get _almacen => _servicio?.almacen;

  @override
  void initState() {
    super.initState();
    unawaited(_cargar());
  }

  @override
  void dispose() {
    _guardado?.cancel();
    for (final c in [_cedulaBusqueda, _cedula, _nombres, _apellidos, _fecha, _monto, _nota]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    final almacen = _almacen;
    final previa = almacen == null ? null : await almacen.obtener(_id);
    if (previa != null) {
      _docs = await almacen!.documentos(_id);
      _cliente = previa.clienteId == null ? null : Cliente(id: previa.clienteId!, cedula: previa.cedula, nombre: previa.nombreCompleto);
      _existente = previa.clienteId != null;
      _cedula.text = previa.cedula;
      _nombres.text = previa.nombres;
      _apellidos.text = previa.apellidos;
      _fecha.text = previa.fechaNacimiento == null ? '' : fechaDdMmAaaa(previa.fechaNacimiento!);
      _monto.text = previa.montoSolicitado == null ? '' : agruparMiles(_montoMayor(previa.montoSolicitado!).toString());
      _metodo = previa.metodo;
      _nota.text = previa.nota ?? '';
      if (previa.fiadorClienteId != null) {
        final clientes = ref.read(registroModulosProvider).contrato<ClientesContract>();
        _fiador = Cliente(id: previa.fiadorClienteId!, cedula: '', nombre: previa.fiadorNombre ?? previa.fiadorClienteId!);
        try {
          _estadoFiador = await clientes.evaluarFiador(previa.fiadorClienteId!);
        } on ClienteNoEncontrado {
          _fiador = null;
        }
      }
    }
    if (mounted) setState(() => _cargado = true);
  }

  int get _decimales => ref.read(buildConfigProvider).moneda.decimales;
  BigInt _montoMayor(BigInt minimo) => minimo ~/ BigInt.from(10).pow(_decimales);
  String _fmt(BigInt m) =>
      formatearMonto(m, moneda: ref.read(buildConfigProvider).moneda.codigo, decimales: _decimales);

  void _cambio() {
    setState(() {});
    _guardado?.cancel();
    _guardado = Timer(const Duration(milliseconds: 600), () => unawaited(_guardarBorrador()));
  }

  SolicitudLocal _armar({String estado = EstadoLocal.borrador}) => SolicitudLocal(
        id: _id,
        estado: estado,
        clienteId: _existente ? _cliente?.id : null,
        cedula: _cedula.text.trim(),
        nombres: _nombres.text.trim(),
        apellidos: _apellidos.text.trim(),
        fechaNacimiento: fechaIsoDesde(_fecha.text),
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

  // ------------------------------------------------------------------ cliente existente

  Future<void> _buscarCliente() async {
    final clientes = ref.read(registroModulosProvider).contrato<ClientesContract>();
    final c = await clientes.buscarPorCedula(_cedulaBusqueda.text.trim());
    if (!mounted) return;
    setState(() {
      _cliente = c;
      _mensajeBusqueda = c == null ? TextosSolicitud.clienteNoEncontrado : TextosSolicitud.clienteEncontrado(c.nombre);
      if (c != null) {
        final (n, a) = separarNombre(c.nombre);
        _cedula.text = c.cedula;
        _nombres.text = n;
        _apellidos.text = a;
        _nombreSeparado = true;
        _datosConfirmados = false;
      }
    });
    _cambio();
  }

  // ------------------------------------------------------------------ documentos

  List<String> _faltantes(ConfigSolicitud cfg) =>
      cfg.documentosRequeridos.where((t) => !_docs.any((d) => d.tipo == t)).toList();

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
    final captura = opcion == 'camara' ? await _fuente.tomarFoto() : await _fuente.elegirImagen();
    if (captura == null || !mounted) return;
    setState(() {
      _procesando = true;
      _mensajeCaptura = TextosSolicitud.procesando;
    });
    try {
      final gps = ubicacionActual();
      final imagen = await procesarImagen(captura.bytes);
      final faltan = _faltantes(cfg);
      final tipo = faltan.isNotEmpty ? faltan.first : (cfg.documentosOpcionales.lastOrNull ?? cfg.tiposDocumento.first);
      final ubicacion = await gps;
      var doc = DocumentoLocal(
        id: const Uuid().v7(),
        solicitudId: _id,
        tipo: tipo,
        origen: captura.origen,
        sha256: imagen.sha256,
        capturadoAt: captura.capturadoAt,
        gpsLat: ubicacion?.lat,
        gpsLon: ubicacion?.lon,
        gpsPrecision: ubicacion?.precisionM,
        contenido: imagen.jpeg,
        miniatura: imagen.miniatura,
        orden: _docs.length,
      );
      await _guardarBorrador();
      await _almacen?.guardarDocumento(doc);
      setState(() => _docs = [..._docs, doc]);
      if (tipo.startsWith('cedula')) {
        setState(() => _mensajeCaptura = TextosSolicitud.leyendo);
        final confianza = await _leer(imagen, cfg);
        if (confianza != null) {
          doc = DocumentoLocal(
            id: doc.id,
            solicitudId: doc.solicitudId,
            tipo: doc.tipo,
            origen: doc.origen,
            sha256: doc.sha256,
            capturadoAt: doc.capturadoAt,
            ocrConfianza: confianza,
            gpsLat: doc.gpsLat,
            gpsLon: doc.gpsLon,
            gpsPrecision: doc.gpsPrecision,
            contenido: doc.contenido,
            miniatura: doc.miniatura,
            orden: doc.orden,
          );
          await _almacen?.guardarDocumento(doc);
          setState(() => _docs = [for (final d in _docs) d.id == doc.id ? doc : d]);
        }
      }
      setState(() => _mensajeCaptura = null);
    } on ImagenInvalida {
      setState(() => _mensajeCaptura = TextosSolicitud.errorImagen);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
    _cambio();
  }

  /// OCR + extracción. Devuelve la confianza del OCR (o null si no se pudo leer).
  Future<double?> _leer(ImagenProcesada imagen, ConfigSolicitud cfg) async {
    final LecturaDocumento lectura;
    try {
      lectura = await (widget.lector ?? lectorPlataforma(ref.read(clienteApiProvider))).leer(imagen.jpeg);
    } on Exception {
      setState(() => _mensajeCaptura = TextosSolicitud.errorLectura);
      return null;
    }
    final valores = extractorPara(cfg.paisDocumento).extraer(lectura);
    final controladores = {
      CampoDocumento.cedula: _cedula,
      CampoDocumento.nombres: _nombres,
      CampoDocumento.apellidos: _apellidos,
      CampoDocumento.fechaNacimiento: _fecha,
    };
    setState(() {
      for (final e in valores.entries) {
        final c = controladores[e.key]!;
        // No pisa lo que el usuario escribió; sí lo que se llenó antes automáticamente.
        if (c.text.isNotEmpty && !_autollenados.contains(e.key)) continue;
        if (_existente && _cliente != null && e.key == CampoDocumento.cedula) continue;
        c.text = e.key == CampoDocumento.fechaNacimiento ? fechaDdMmAaaa(e.value.valor) : e.value.valor;
        _autollenados.add(e.key);
        if (e.value.confianza < umbralConfianza) {
          _dudosos.add(e.key);
        } else {
          _dudosos.remove(e.key);
        }
      }
      _datosConfirmados = false;
    });
    return lectura.confianza;
  }

  Future<void> _cambiarTipo(DocumentoLocal d, ConfigSolicitud cfg) async {
    final tipo = await mostrarCobroHojaOpciones<String>(
      context,
      titulo: TextosSolicitud.tipoDocumento,
      opciones: [for (final t in cfg.tiposDocumento) CobroOpcionHoja(valor: t, etiqueta: TextosSolicitud.tipo(t))],
    );
    if (tipo == null) return;
    final nuevo = d.conTipo(tipo);
    await _almacen?.guardarDocumento(nuevo);
    setState(() => _docs = [for (final x in _docs) x.id == d.id ? nuevo : x]);
  }

  Future<void> _quitar(DocumentoLocal d) async {
    await _almacen?.quitarDocumento(d.id);
    setState(() => _docs = _docs.where((x) => x.id != d.id).toList());
  }

  // ------------------------------------------------------------------ método y fiador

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
    FocusManager.instance.primaryFocus?.unfocus();
    final r = await showModalBottomSheet<(Cliente, EstadoFiador)?>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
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

  // ------------------------------------------------------------------ validación y envío

  String? _errorMonto(ConfigSolicitud cfg) {
    if (_monto.text.isEmpty) return null;
    final m = montoDesdeTexto(_monto.text, decimales: _decimales);
    if (m == null || m < cfg.montoMinimo || m > cfg.montoMaximo) {
      return TextosSolicitud.rangoMonto(_fmt(cfg.montoMinimo), _fmt(cfg.montoMaximo));
    }
    return null;
  }

  bool _valida(ConfigSolicitud cfg) {
    final m = montoDesdeTexto(_monto.text, decimales: _decimales);
    final fecha = fechaIsoDesde(_fecha.text);
    return !_procesando &&
        _faltantes(cfg).isEmpty &&
        (!_existente || _cliente != null) &&
        RegExp(r'^[0-9A-Za-z.\- ]{4,24}$').hasMatch(_cedula.text.trim()) &&
        _nombres.text.trim().isNotEmpty &&
        _apellidos.text.trim().isNotEmpty &&
        fecha != null &&
        fecha.compareTo(DateTime.now().toIso8601String().substring(0, 10)) <= 0 &&
        _datosConfirmados &&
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(r == ResultadoEnvio.enviada ? TextosSolicitud.enviada : TextosSolicitud.pendienteEnvio),
      ));
      context.pop(true);
    } on ErrorApi catch (e) {
      setState(() => _error = e.mensaje ?? TextosCore.errorInesperado);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final cfg = ref.watch(configSolicitudProvider);
    final titulo = _reenvio ? TextosSolicitud.corregir : TextosSolicitud.nueva;
    if (cfg == null || !_cargado) {
      return CobroScaffoldModal(
        titulo: titulo,
        hijos: [if (cfg == null && _cargado) const CobroMensaje(texto: TextosCore.errorInesperado)],
      );
    }
    final faltan = _faltantes(cfg);
    final gap = SizedBox(height: t.espacios.sm);
    String? aviso(CampoDocumento c) => _dudosos.contains(c) ? TextosSolicitud.datoDudoso : null;

    return CobroScaffoldModal(
      titulo: titulo,
      // El error del envío va junto al botón: ahí está el usuario cuando lo toca.
      pie: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[CobroMensaje(key: const Key('solicitud.error'), texto: _error!), gap],
          CobroBotonPrincipal(
            key: const Key('solicitud.enviar'),
            etiqueta: _reenvio ? TextosSolicitud.reenviar : TextosSolicitud.enviar,
            alPresionar: _valida(cfg) ? _enviar : null,
            cargando: _enviando,
          ),
        ],
      ),
      hijos: [
        CobroSegmentado<bool>(
          opciones: const [
            CobroSegmento(false, TextosSolicitud.clienteNuevo),
            CobroSegmento(true, TextosSolicitud.clienteExistente),
          ],
          seleccionado: _existente,
          alCambiar: _reenvio
              ? null
              : (v) {
                  _existente = v;
                  if (!v) _cliente = null;
                  _cambio();
                },
        ),
        if (_existente) ...[
          gap,
          CobroCampo(
            key: const Key('solicitud.cedulaBusqueda'),
            etiqueta: TextosSolicitud.cedulaCliente,
            controller: _cedulaBusqueda,
            teclado: TextInputType.number,
            accionTeclado: TextInputAction.search,
            alEnviar: (_) => _buscarCliente(),
            sufijo: IconButton(
              tooltip: TextosSolicitud.buscar,
              icon: const Icon(Icons.search_rounded),
              onPressed: _buscarCliente,
            ),
          ),
          if (_mensajeBusqueda != null) ...[
            gap,
            CobroMensaje(
              texto: _mensajeBusqueda!,
              tono: _cliente == null ? CobroTono.advertencia : CobroTono.exito,
            ),
          ],
        ],
        SizedBox(height: t.espacios.l),
        CobroZonaCarga(
          key: const Key('solicitud.documentos'),
          titulo: TextosSolicitud.agregarDocumentos,
          subtitulo: _mensajeCaptura ??
              (faltan.isEmpty
                  ? TextosSolicitud.documentosCompletos
                  : TextosSolicitud.faltan(faltan.map(TextosSolicitud.tipo).toList())),
          tonoSubtitulo: _mensajeCaptura != null
              ? CobroTono.neutro
              : (faltan.isEmpty ? CobroTono.exito : CobroTono.advertencia),
          etiquetaAgregar: TextosSolicitud.agregarDocumento,
          alAgregar: _procesando ? null : () => _agregarDocumento(cfg),
          hijos: [
            if (_procesando) const LinearProgressIndicator(),
            for (final d in _docs)
              CobroFilaMiniatura(
                key: Key('solicitud.doc.${d.id}'),
                miniatura: d.miniatura == null
                    ? ColoredBox(
                        color: t.colores.fondo,
                        child: Icon(Icons.description_outlined, color: t.colores.textoSecundario),
                      )
                    : Image.memory(d.miniatura!, fit: BoxFit.cover, gaplessPlayback: true),
                titulo: TextosSolicitud.tipo(d.tipo),
                subtitulo: d.origen == 'camara' ? TextosSolicitud.tomarFoto : TextosSolicitud.elegirImagen,
                alTocar: () => _cambiarTipo(d, cfg),
                alQuitar: _procesando ? null : () => _quitar(d),
                etiquetaQuitar: TextosSolicitud.quitar,
              ),
          ],
        ),
        const CobroSeccion(TextosSolicitud.datosSolicitante),
        if (_nombreSeparado) ...[const CobroMensaje(texto: TextosSolicitud.nombreSeparado, tono: CobroTono.advertencia), gap],
        CobroCampo(
          key: const Key('solicitud.cedula'),
          etiqueta: TextosSolicitud.cedula,
          controller: _cedula,
          teclado: TextInputType.number,
          soloLectura: _existente && _cliente != null,
          aviso: aviso(CampoDocumento.cedula),
          alCambiar: (_) {
            _dudosos.remove(CampoDocumento.cedula);
            _autollenados.remove(CampoDocumento.cedula);
            _datosConfirmados = false;
            _cambio();
          },
        ),
        gap,
        CobroCampo(
          key: const Key('solicitud.nombres'),
          etiqueta: TextosSolicitud.nombres,
          controller: _nombres,
          aviso: aviso(CampoDocumento.nombres),
          alCambiar: (_) {
            _dudosos.remove(CampoDocumento.nombres);
            _autollenados.remove(CampoDocumento.nombres);
            _datosConfirmados = false;
            _cambio();
          },
        ),
        gap,
        CobroCampo(
          key: const Key('solicitud.apellidos'),
          etiqueta: TextosSolicitud.apellidos,
          controller: _apellidos,
          aviso: aviso(CampoDocumento.apellidos),
          alCambiar: (_) {
            _dudosos.remove(CampoDocumento.apellidos);
            _autollenados.remove(CampoDocumento.apellidos);
            _datosConfirmados = false;
            _cambio();
          },
        ),
        gap,
        CobroCampo(
          key: const Key('solicitud.fecha'),
          etiqueta: TextosSolicitud.fechaNacimiento,
          controller: _fecha,
          teclado: TextInputType.datetime,
          aviso: aviso(CampoDocumento.fechaNacimiento),
          error: _fecha.text.isNotEmpty && fechaIsoDesde(_fecha.text) == null ? TextosCore.campoObligatorio : null,
          alCambiar: (_) {
            _dudosos.remove(CampoDocumento.fechaNacimiento);
            _autollenados.remove(CampoDocumento.fechaNacimiento);
            _datosConfirmados = false;
            _cambio();
          },
        ),
        CobroCasilla(
          key: const Key('solicitud.confirmo'),
          valor: _datosConfirmados,
          texto: TextosSolicitud.confirmoDatos,
          alCambiar: (v) {
            _datosConfirmados = v;
            if (v) {
              _dudosos.clear();
              _nombreSeparado = false;
            }
            _cambio();
          },
        ),
        const CobroSeccion(TextosSolicitud.credito),
        CobroCampo(
          key: const Key('solicitud.monto'),
          etiqueta: TextosSolicitud.monto,
          controller: _monto,
          teclado: TextInputType.number,
          prefijo: '${ref.read(buildConfigProvider).moneda.codigo} ',
          formateadores: [FormateadorMiles()],
          error: _errorMonto(cfg),
          ayuda: TextosSolicitud.rangoMonto(_fmt(cfg.montoMinimo), _fmt(cfg.montoMaximo)),
          alCambiar: (_) => _cambio(),
        ),
        gap,
        CobroFilaOpcion(
          key: const Key('solicitud.metodo'),
          titulo: TextosSolicitud.metodo,
          valor: _metodo ?? TextosSolicitud.ninguno,
          valorSeleccionado: _metodo != null,
          alTocar: () => _elegirMetodo(cfg),
        ),
        CobroFilaOpcion(
          key: const Key('solicitud.fiador'),
          titulo: TextosSolicitud.fiador,
          valor: _fiador?.nombre ?? TextosSolicitud.ninguno,
          valorSeleccionado: _fiador != null && (_estadoFiador?.apto ?? false),
          detalle: _fiador != null && (_estadoFiador?.apto ?? false) ? TextosSolicitud.fiadorApto : null,
          error: _fiador != null && !(_estadoFiador?.apto ?? false) ? motivoFiador(_estadoFiador) : null,
          alTocar: _elegirFiador,
        ),
        gap,
        CobroCampo(
          key: const Key('solicitud.nota'),
          etiqueta: TextosSolicitud.nota,
          controller: _nota,
          lineas: 3,
          maxLargo: 500,
          alCambiar: (_) => _cambio(),
        ),
        gap,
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
    );
  }
}

String motivoFiador(EstadoFiador? e) {
  if (e == null) return TextosSolicitud.fiadorEnMora;
  if (e.enMora) return TextosSolicitud.fiadorEnMora;
  return TextosSolicitud.fiadorMaximo(e.fiaduriasActivas);
}

/// Búsqueda del fiador por cédula (ClientesContract). Devuelve (cliente, estado) o un cliente
/// con id vacío para "sin fiador".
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
    final c = await clientes.buscarPorCedula(_cedula.text.trim());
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
    return Padding(
      padding: EdgeInsets.fromLTRB(
        t.espacios.margenPantalla,
        0,
        t.espacios.margenPantalla,
        t.espacios.l + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(TextosSolicitud.buscarFiador, style: t.tipografia.titulo.copyWith(color: t.colores.texto)),
          SizedBox(height: t.espacios.m),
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
      ),
    );
  }
}
