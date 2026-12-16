import 'dart:async';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../captura/captura.dart';
import '../captura/escaneo.dart' show CamaraEnVivo;
import '../captura/sesion.dart';
import '../preparacion/preparacion.dart';
import '../servicio.dart';
import '../textos.dart';
import 'escaneo.dart';
import 'nueva_solicitud.dart' show PantallaNuevaSolicitud;

export '../captura/sesion.dart' show EtapaImagen, ImagenDocumento, SesionCaptura;

/// Abre la pantalla de inicio (8) sobre la actual y devuelve la sesión si el usuario confirma las
/// imágenes; null si vuelve. (Desde la lista, la ruta `/solicitudes/nueva` la muestra sola.)
Future<SesionCaptura?> mostrarInicioSolicitud(
  BuildContext context, {
  required ConfigSolicitud cfg,
  required FuenteCaptura fuente,
  required PreparadorDocumento preparador,
  required LectorDocumento lector,
  CamaraEnVivo? Function()? camara,
}) => Navigator.of(context).push<SesionCaptura>(
  MaterialPageRoute(
    builder: (c) => PantallaInicioSolicitud(
      cfg: cfg,
      fuente: fuente,
      preparador: preparador,
      lector: lector,
      camara: camara,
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
      camara: ref.watch(camaraEnVivoProvider),
      alConfirmar: (sesion) => GoRouter.of(context).pushReplacement(ruta, extra: sesion),
    );
  }
}

/// Pantalla de inicio de una solicitud (8): escanear con la cámara o elegir las fotos del
/// documento. Abre el escaneo (13); al terminar entrega la sesión a [alConfirmar] (que pasa a ser
/// su dueño).
class PantallaInicioSolicitud extends StatefulWidget {
  const PantallaInicioSolicitud({
    super.key,
    required this.cfg,
    required this.fuente,
    required this.preparador,
    required this.lector,
    required this.alConfirmar,
    this.camara,
  });
  final ConfigSolicitud cfg;
  final FuenteCaptura fuente;
  final PreparadorDocumento preparador;
  final LectorDocumento lector;
  final void Function(SesionCaptura sesion) alConfirmar;

  /// Crea la cámara en vivo (null en la fábrica o sin fábrica: sin cámara en este equipo).
  final CamaraEnVivo? Function()? camara;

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
    try {
      final w = widget;
      List<Captura>? galeria;
      if (!camara) {
        galeria = await w.fuente.elegirImagenes(_maximo);
        if (galeria.isEmpty || !mounted) return;
      }
      final sesion = await mostrarEscaneo(
        context,
        cfg: w.cfg,
        preparador: w.preparador,
        lector: w.lector,
        fuente: w.fuente,
        camara: camara ? w.camara?.call() : null,
        galeria: galeria,
      );
      if (sesion != null && mounted) w.alConfirmar(sesion);
    } on Exception {
      // TODO(diseño): sin diseño para un error al leer la foto elegida.
      if (mounted) setState(() => _error = TextosSolicitud.errorImagen);
    } finally {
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
