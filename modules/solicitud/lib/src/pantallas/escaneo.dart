import 'dart:async';

import 'package:cobro_core/cobro_core.dart';
import 'package:material_ui/material_ui.dart';

import '../captura/captura.dart';
import '../captura/escaneo.dart';
import '../captura/sesion.dart';
import '../extraccion/extractor.dart';
import '../preparacion/preparacion.dart';
import '../servicio.dart';
import '../textos.dart';

/// Escaneo del documento (13): modal con la cámara en vivo (o la imagen de la galería) arriba,
/// título y subtítulo, y un botón que solo se activa para "Elegir otra imagen". Con [galeria]
/// procesa esas imágenes; sin ella abre la cámara de [camara] (sin cámara, pide imágenes).
/// Devuelve la sesión con las imágenes preparadas y leídas, o null si el usuario cierra.
Future<SesionCaptura?> mostrarEscaneo(
  BuildContext context, {
  required ConfigSolicitud cfg,
  required PreparadorDocumento preparador,
  required LectorDocumento lector,
  required FuenteCaptura fuente,
  CamaraEnVivo? camara,
  List<Captura>? galeria,
  UmbralesEscaneo umbrales = const UmbralesEscaneo(),
}) async {
  final control = ControladorEscaneo(
    cfg: cfg,
    preparador: preparador,
    lector: lector,
    fuente: fuente,
    camara: galeria == null ? camara : null,
    umbrales: umbrales,
  );
  final r = await CobroModal.mostrarImagen<SesionCaptura>(
    context,
    builder: (_) => VistaEscaneo(control: control, galeria: galeria),
  );
  await control.cerrar();
  // El controlador se desecha después de la animación de salida (la vista aún lo escucha).
  unawaited(Future<void>.delayed(const Duration(seconds: 1), control.dispose));
  return r;
}

/// Contenido del modal de escaneo (público para las pruebas).
class VistaEscaneo extends StatefulWidget {
  const VistaEscaneo({super.key, required this.control, this.galeria});
  final ControladorEscaneo control;
  final List<Captura>? galeria;

  @override
  State<VistaEscaneo> createState() => _EstadoEscaneo();
}

class _EstadoEscaneo extends State<VistaEscaneo> with SingleTickerProviderStateMixin {
  late final AnimationController _destello = AnimationController(vsync: this, value: 0);
  int _destellos = 0;
  bool _cerrando = false;

  ControladorEscaneo get _c => widget.control;

  @override
  void initState() {
    super.initState();
    _c.addListener(_cambio);
    final g = widget.galeria;
    unawaited(g == null ? _c.iniciarCamara() : _c.iniciarGaleria(g));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _destello.duration = context.tokens.efectos.duracionResultado;
  }

  @override
  void dispose() {
    _c.removeListener(_cambio);
    _destello.dispose();
    super.dispose();
  }

  void _cambio() {
    if (!mounted) return;
    if (_c.destellos != _destellos) {
      _destellos = _c.destellos;
      if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) unawaited(_destello.reverse(from: 1));
    }
    if (_c.fase == FaseEscaneo.terminado && !_cerrando) {
      _cerrando = true;
      Navigator.of(context).pop(_c.resultado);
      return;
    }
    setState(() {});
  }

  Widget _imagen(CobroTokens t) {
    if (_c.enVivo && _c.camara != null) return _VistaCamara(camara: _c.camara!);
    final previa = CobroImagenPrevia(
      key: const Key('escaneo.imagen'),
      original: _c.original,
      procesada: _c.imagen,
      variante: _destellos,
      etiquetaOriginal: TextosSolicitud.fotoOriginal,
      etiquetaProcesada: TextosSolicitud.fotoPreparada,
    );
    if (!_c.barriendo) return previa;
    return CobroAnalisisDocumento(radio: 0, paso: _c.subtitulo, hijo: previa);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final accion = _c.fase == FaseEscaneo.accion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            AspectRatio(aspectRatio: CobroImagenPrevia.razon, child: _imagen(t)),
            Positioned.fill(
              child: IgnorePointer(
                child: FadeTransition(
                  opacity: _destello,
                  child: ColoredBox(key: const Key('escaneo.destello'), color: c.sobrePrimario),
                ),
              ),
            ),
            Positioned(
              top: e.fila,
              left: e.fila,
              child: CobroBotonNav(
                key: const Key('escaneo.cerrar'),
                forma: CobroForma.cruz,
                etiqueta: TextosSolicitud.cerrarEscaneo,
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
                liveRegion: true,
                child: Text(_c.titulo, key: const Key('escaneo.titulo'), style: t.tipografia.tituloModal.copyWith(color: c.texto)),
              ),
              SizedBox(height: e.xs),
              Semantics(
                liveRegion: true,
                child: Text(
                  _c.subtitulo,
                  key: const Key('escaneo.subtitulo'),
                  style: t.tipografia.subtituloModal.copyWith(color: _c.aviso ? c.advertencia : c.textoSecundario),
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        CobroPieBoton(
          child: CobroBotonPrincipal(
            key: const Key('escaneo.boton'),
            etiqueta: accion ? TextosSolicitud.elegirOtraImagen : TextosSolicitud.escaneando,
            cargando: !accion,
            alPresionar: accion ? () => unawaited(_c.elegirOtra()) : null,
          ),
        ),
      ],
    );
  }
}

/// Cámara en vivo con el marco blanco de la tarjeta y la etiqueta "● Cámara".
class _VistaCamara extends StatelessWidget {
  const _VistaCamara({required this.camara});
  final CamaraEnVivo camara;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final estilo = t.tipografia.pequena.copyWith(color: c.sobrePrimario);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: c.botonSobreImagen, child: ClipRect(child: camara.vista())),
        Center(
          child: FractionallySizedBox(
            widthFactor: 0.72,
            child: AspectRatio(
              aspectRatio: 85.6 / 54, // ID-1
              child: DecoratedBox(
                key: const Key('escaneo.marco'),
                decoration: BoxDecoration(
                  border: Border.all(color: c.sobrePrimario, width: t.efectos.grosorBordeAnalisis),
                  borderRadius: BorderRadius.circular(t.radios.menu),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: e.fila,
          bottom: e.s,
          child: Semantics(
            label: TextosSolicitud.camara,
            excludeSemantics: true,
            child: Text('● ${TextosSolicitud.camara}', style: estilo),
          ),
        ),
      ],
    );
  }
}

/// Las imágenes guardadas del documento ("Ver documentos" desde el paso 1).
// TODO(diseño): sin diseño para ver los documentos desde el paso 1; se reusa el modal de imagen.
Future<void> mostrarDocumentos(BuildContext context, {required List<ImagenDocumento> imagenes}) async {
  if (imagenes.isEmpty) return;
  await CobroModal.mostrarImagen<void>(context, builder: (_) => _Documentos(imagenes: imagenes));
}

class _Documentos extends StatefulWidget {
  const _Documentos({required this.imagenes});
  final List<ImagenDocumento> imagenes;

  @override
  State<_Documentos> createState() => _EstadoDocumentos();
}

class _EstadoDocumentos extends State<_Documentos> {
  int _actual = 0;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final i = widget.imagenes[_actual];
    final lado = i.lado?.name ?? (_actual == 0 ? LadoDocumento.frente.name : LadoDocumento.reverso.name);
    final ultimo = _actual == widget.imagenes.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            AspectRatio(
              aspectRatio: CobroImagenPrevia.razon,
              child: CobroImagenPrevia(
                key: ValueKey('documentos.imagen.$_actual'),
                original: null,
                procesada: i.preparada?.jpeg ?? i.captura.bytes,
                variante: _actual,
                etiquetaProcesada: TextosSolicitud.fotoPreparada,
              ),
            ),
            Positioned(
              top: e.fila,
              left: e.fila,
              child: CobroBotonNav(
                key: const Key('documentos.cerrar'),
                forma: CobroForma.cruz,
                etiqueta: TextosSolicitud.cerrarEscaneo,
                sobreImagen: true,
                alPresionar: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.only(left: e.bloqueTexto, top: e.l, right: e.bloqueTexto),
          child: Semantics(
            header: true,
            child: Text(
              TextosSolicitud.tituloLado(i.resultado?.identificacion ?? 'cedula', lado),
              key: const Key('documentos.titulo'),
              style: t.tipografia.tituloModal.copyWith(color: c.texto),
            ),
          ),
        ),
        const Spacer(),
        CobroPieBoton(
          child: CobroBotonPrincipal(
            key: const Key('documentos.boton'),
            etiqueta: ultimo ? TextosCore.cerrar : (lado == 'frente' ? TextosSolicitud.verReverso : TextosSolicitud.verFrente),
            alPresionar: ultimo ? () => Navigator.of(context).pop() : () => setState(() => _actual++),
          ),
        ),
      ],
    );
  }
}
