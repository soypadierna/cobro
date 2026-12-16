import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoDatePicker, CupertinoDatePickerMode, DatePickerDateOrder;
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../textos/textos_core.dart';
import 'componentes.dart';
import 'componentes_datos.dart';
import 'tokens.dart';

// Modales de la app (ADR-020). Un solo lugar define la transición: la ruta de fondo se encoge
// (escala 0.92, baja 14 px, radio 20, capa negra al 18 % sobre fondo negro) y el modal entra desde
// abajo con radio superior 20 y barra de arrastre; 480 ms, Cubic(0.32, 0.72, 0, 1). Se cierra con
// la X, deslizando hacia abajo, tocando fuera o con "atrás". En escritorio el modal va centrado
// (ancho máximo 480). Con "reducir movimiento", fundido simple. Los módulos nunca llaman a
// showModalBottomSheet ni a showDialog: usan [CobroModal] y [CobroHoja] (tools/test/estilo_test.dart).

bool _esEscritorio() => switch (defaultTargetPlatform) {
  TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.linux => true,
  _ => false,
};

bool _reducirMovimiento() => WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;

/// Forma del modal en móvil. [normal]: mide su contenido. [grande]: arranca a 54 del borde
/// superior con esquinas de 28 y barra de arrastre. [imagen]: igual que grande, sin barra ni
/// relleno arriba (la imagen llega al borde y la recortan las esquinas).
enum CobroEstiloModal { normal, grande, imagen }

/// Muestra modales con la transición de Cobro.
abstract final class CobroModal {
  /// Muestra [builder] en un modal. Sin [pantallaCompleta] mide lo que su contenido (hasta casi
  /// toda la pantalla); con él ocupa todo el alto disponible (contenido con Expanded, campos de
  /// texto largos o imágenes).
  static Future<T?> mostrar<T>(BuildContext context, {required WidgetBuilder builder, bool pantallaCompleta = false}) {
    // Sin esto, al cerrar el modal el foco vuelve al último campo y reabre el teclado.
    FocusManager.instance.primaryFocus?.unfocus();
    return Navigator.of(context, rootNavigator: true).push<T>(
      RutaModalCobro<T>(builder: builder, efectos: context.tokens.efectos, pantallaCompleta: pantallaCompleta),
    );
  }

  /// Modal grande (ocupa desde 54 px arriba hasta el borde inferior).
  static Future<T?> mostrarGrande<T>(BuildContext context, {required WidgetBuilder builder}) =>
      _mostrarEstilo(context, builder, CobroEstiloModal.grande);

  /// Modal con una imagen arriba, de borde a borde (sin barra de arrastre).
  static Future<T?> mostrarImagen<T>(BuildContext context, {required WidgetBuilder builder}) =>
      _mostrarEstilo(context, builder, CobroEstiloModal.imagen);

  static Future<T?> _mostrarEstilo<T>(BuildContext context, WidgetBuilder builder, CobroEstiloModal estilo) {
    FocusManager.instance.primaryFocus?.unfocus();
    return Navigator.of(context, rootNavigator: true).push<T>(
      RutaModalCobro<T>(builder: builder, efectos: context.tokens.efectos, pantallaCompleta: true, estilo: estilo),
    );
  }

  /// Confirmación: true si el usuario toca [confirmar]; false si cancela o cierra.
  static Future<bool> confirmar(
    BuildContext context, {
    required String titulo,
    required String confirmar,
    String? mensaje,
    String cancelar = TextosCore.cancelar,
  }) async {
    final r = await CobroHoja.mostrar<bool>(
      context,
      titulo: titulo,
      hijos: (context) => [
        if (mensaje != null)
          Text(
            mensaje,
            style: context.tokens.tipografia.cuerpo.copyWith(color: context.tokens.colores.textoSecundario),
          ),
      ],
      pie: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CobroBotonPrincipal(
            key: const Key('modal.confirmar'),
            etiqueta: confirmar,
            alPresionar: () => Navigator.of(context).pop(true),
          ),
          SizedBox(height: context.tokens.espacios.s),
          TextButton(
            key: const Key('modal.cancelar'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(cancelar),
          ),
        ],
      ),
    );
    return r ?? false;
  }
}

/// Ruta de los modales. Es un PageRoute (no opaco) para que la ruta de fondo reciba su
/// [delegatedTransition] (Flutter solo la delega entre PageRoutes).
class RutaModalCobro<T> extends PageRoute<T> {
  RutaModalCobro({
    required this.builder,
    required this.efectos,
    this.pantallaCompleta = false,
    this.estilo = CobroEstiloModal.normal,
    super.settings,
  });

  final WidgetBuilder builder;
  final CobroEfectos efectos;
  final bool pantallaCompleta;
  final CobroEstiloModal estilo;

  @override
  bool get opaque => false;

  @override
  bool get barrierDismissible => true;

  // Transparente: la capa oscura la pinta la ruta de fondo (encogida). Tocar fuera cierra.
  @override
  Color? get barrierColor => const Color(0x00000000);

  @override
  String? get barrierLabel => TextosCore.cerrar;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => _reducirMovimiento() ? efectos.duracionFundido : efectos.duracionModal;

  // Tear-off estático: un modal sobre otro modal no vuelve a encoger al de abajo.
  @override
  DelegatedTransitionBuilder? get delegatedTransition => _transicionFondo;

  static Widget? _transicionFondo(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    bool allowSnapshotting,
    Widget? child,
  ) {
    final ef = context.tokens.efectos;
    final reducir = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedBuilder(
      animation: secondaryAnimation,
      child: child,
      builder: (context, child) {
        final lineal = secondaryAnimation.value;
        if (lineal == 0) return child!;
        final velo = ColoredBox(color: ef.veloModal.withValues(alpha: ef.veloModal.a * lineal));
        if (reducir) {
          return Stack(fit: StackFit.expand, children: [child!, IgnorePointer(child: velo)]);
        }
        final v = ef.curvaModal.transform(lineal);
        final escala = 1 - (1 - ef.escalaFondoModal) * v;
        return ColoredBox(
          color: ef.fondoModal,
          child: Transform.translate(
            offset: Offset(0, ef.desplazamientoFondoModal * v),
            child: Transform.scale(
              scale: escala,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(ef.radioModal * v),
                child: Stack(fit: StackFit.expand, children: [child!, IgnorePointer(child: velo)]),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      _MarcoModal(ruta: this, child: Builder(builder: builder));

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return FadeTransition(opacity: animation, child: child);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        // Mientras se arrastra, el modal sigue al dedo (sin curva).
        final gesto = navigator?.userGestureInProgress ?? false;
        final v = gesto ? animation.value : efectos.curvaModal.transform(animation.value);
        return FractionalTranslation(translation: Offset(0, 1 - v), child: child);
      },
    );
  }

  // Arrastre hacia abajo para cerrar (solo móvil).
  bool _arrastrando = false;

  void _inicioArrastre() {
    if (_arrastrando || !isCurrent) return;
    _arrastrando = true;
    navigator?.didStartUserGesture();
  }

  void _arrastre(double delta, double alto) {
    if (!_arrastrando || alto <= 0) return;
    controller!.value -= delta / alto;
  }

  void _finArrastre(double velocidad) {
    // Un toque sin arrastre también cancela el reconocedor: no hay gesto que cerrar.
    if (!_arrastrando) return;
    _arrastrando = false;
    final c = controller!;
    const umbralVelocidad = 700.0;
    final cerrar = velocidad > umbralVelocidad || (velocidad > -umbralVelocidad && c.value < 0.7);
    if (cerrar) {
      navigator?.pop();
    } else {
      c.forward();
    }
    if (!c.isAnimating) {
      navigator?.didStopUserGesture();
      return;
    }
    late final AnimationStatusListener fin;
    fin = (estado) {
      if (estado.isAnimating) return;
      navigator?.didStopUserGesture();
      c.removeStatusListener(fin);
    };
    c.addStatusListener(fin);
  }
}

class _MarcoModal extends StatelessWidget {
  const _MarcoModal({required this.ruta, required this.child});
  final RutaModalCobro<Object?> ruta;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ef = t.efectos;
    final mq = MediaQuery.of(context);
    final escritorio = _esEscritorio();
    final estilo = ruta.estilo;
    final grande = estilo != CobroEstiloModal.normal;
    final radio = grande ? t.radios.modalGrande : ef.radioModal;
    final forma = RoundedRectangleBorder(
      borderRadius: escritorio ? BorderRadius.circular(radio) : BorderRadius.vertical(top: Radius.circular(radio)),
    );
    final contenido = Material(
      color: t.colores.fondo,
      shape: forma,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!escritorio && estilo != CobroEstiloModal.imagen) const _Asa(),
          if (ruta.pantallaCompleta) Expanded(child: child) else Flexible(child: child),
        ],
      ),
    );

    if (escritorio) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(t.espacios.l),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: ef.anchoModal, maxHeight: mq.size.height * 0.9),
            child: ruta.pantallaCompleta ? SizedBox(height: mq.size.height * 0.85, child: contenido) : contenido,
          ),
        ),
      );
    }

    // Móvil: pegado abajo; sube con el teclado y deja ver arriba la ruta de fondo encogida.
    final teclado = mq.viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(
        top: grande
            ? math.max(t.medidas.margenModalGrande, mq.padding.top + ef.desplazamientoFondoModal)
            : mq.padding.top + ef.desplazamientoFondoModal + t.espacios.s,
        bottom: teclado,
      ),
      child: MediaQuery(
        data: mq.copyWith(
          viewInsets: mq.viewInsets.copyWith(bottom: 0),
          padding: mq.padding.copyWith(top: 0, bottom: teclado > 0 ? 0 : mq.padding.bottom),
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: _Arrastre(
            ruta: ruta,
            child: ruta.pantallaCompleta ? SizedBox(height: double.infinity, child: contenido) : contenido,
          ),
        ),
      ),
    );
  }
}

class _Asa extends StatelessWidget {
  const _Asa();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ef = t.efectos;
    return Semantics(
      label: TextosCore.arrastrarParaCerrar,
      child: Padding(
        padding: EdgeInsets.only(top: t.espacios.s),
        child: Center(
          child: Container(
            width: ef.anchoAsa,
            height: ef.altoAsa,
            decoration: BoxDecoration(color: ef.asaModal, borderRadius: t.radios.pildora),
          ),
        ),
      ),
    );
  }
}

class _Arrastre extends StatelessWidget {
  const _Arrastre({required this.ruta, required this.child});
  final RutaModalCobro<Object?> ruta;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onVerticalDragStart: (_) => ruta._inicioArrastre(),
    onVerticalDragUpdate: (d) => ruta._arrastre(d.primaryDelta ?? 0, context.size?.height ?? 0),
    onVerticalDragEnd: (d) => ruta._finArrastre(d.primaryVelocity ?? 0),
    onVerticalDragCancel: () => ruta._finArrastre(0),
    child: child,
  );
}

/// Contenido de un modal: título y botón cerrar en una fila, y debajo [hijos] (desplazables) y un
/// [pie] fijo opcional.
class CobroHoja extends StatelessWidget {
  const CobroHoja({super.key, required this.titulo, required this.hijos, this.pie, this.desplazable = true});

  static const double altoEncabezado = 64;

  final String titulo;
  final List<Widget> hijos;
  final Widget? pie;

  /// false: [hijos] en una columna sin desplazamiento (pueden usar Expanded si el modal es de
  /// pantalla completa).
  final bool desplazable;

  /// Atajo: un modal con una [CobroHoja].
  static Future<T?> mostrar<T>(
    BuildContext context, {
    required String titulo,
    required List<Widget> Function(BuildContext context) hijos,
    Widget Function(BuildContext context)? pie,
    bool pantallaCompleta = false,
    bool desplazable = true,
  }) => CobroModal.mostrar<T>(
    context,
    pantallaCompleta: pantallaCompleta,
    builder: (context) =>
        CobroHoja(titulo: titulo, hijos: hijos(context), pie: pie?.call(context), desplazable: desplazable),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = t.espacios;
    final encabezado = SizedBox(
      height: altoEncabezado,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(titulo, style: t.tipografia.titulo.copyWith(color: t.colores.texto)),
            ),
          ),
          SizedBox(width: e.sm),
          CobroBotonCircular(
            forma: CobroForma.cruz,
            etiqueta: TextosCore.cerrar,
            alPresionar: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: e.margenPantalla),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            encabezado,
            if (desplazable)
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(bottom: pie == null ? e.l : e.m),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos),
                ),
              )
            else
              ...hijos,
            if (pie != null) Padding(padding: EdgeInsets.only(top: desplazable ? 0 : e.m, bottom: e.l), child: pie),
            if (pie == null && !desplazable) SizedBox(height: e.l),
          ],
        ),
      ),
    );
  }
}

/// Opción de [mostrarCobroHojaOpciones].
class CobroOpcionHoja<T> {
  const CobroOpcionHoja({required this.valor, required this.etiqueta, this.icono, this.inicio, this.detalle});
  final T valor;
  final String etiqueta;
  final IconData? icono;

  /// En lugar de [icono]: un widget al inicio (p. ej. [CobroBandera]).
  final Widget? inicio;
  final String? detalle;
}

/// Modal con una lista de opciones (mide lo que su contenido). Devuelve la elegida o null.
Future<T?> mostrarCobroHojaOpciones<T>(
  BuildContext context, {
  required List<CobroOpcionHoja<T>> opciones,
  required String titulo,
}) => CobroHoja.mostrar<T>(
  context,
  titulo: titulo,
  hijos: (context) => [
    for (final o in opciones) _FilaHoja(opcion: o, alTocar: () => Navigator.of(context).pop(o.valor)),
  ],
);

class _FilaHoja extends StatelessWidget {
  const _FilaHoja({required this.opcion, required this.alTocar});
  final CobroOpcionHoja<Object?> opcion;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return InkWell(
      onTap: alTocar,
      borderRadius: t.radios.bordeM,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: t.medidas.alturaFila),
        child: Row(
          children: [
            if (opcion.inicio != null) ...[
              opcion.inicio!,
              SizedBox(width: t.espacios.m),
            ] else if (opcion.icono != null) ...[
              Icon(opcion.icono, color: c.texto, size: t.medidas.icono),
              SizedBox(width: t.espacios.m),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(opcion.etiqueta, style: t.tipografia.cuerpo.copyWith(color: c.texto)),
                  if (opcion.detalle != null)
                    Text(opcion.detalle!, style: t.tipografia.secundario.copyWith(color: c.textoSecundario)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Modal con un selector de fecha (ruedas, orden día/mes/año). Devuelve la fecha al tocar
/// [etiquetaListo] (aunque no cambie: abrir y aceptar la confirma) o null si se cierra.
Future<DateTime?> mostrarCobroSelectorFecha(
  BuildContext context, {
  required String titulo,
  required String etiquetaListo,
  required DateTime inicial,
  required DateTime primera,
  required DateTime ultima,
}) {
  const altoRuedas = 216.0;
  var elegida = inicial;
  return CobroHoja.mostrar<DateTime>(
    context,
    titulo: titulo,
    desplazable: false,
    hijos: (context) => [
      // Flexible: en pantallas bajas las ruedas se encogen en lugar de desbordar.
      Flexible(
        child: SizedBox(
          height: altoRuedas,
          child: CupertinoDatePicker(
            key: const Key('hoja.fecha'),
            mode: CupertinoDatePickerMode.date,
            dateOrder: DatePickerDateOrder.dmy,
            initialDateTime: inicial,
            minimumDate: primera,
            maximumDate: ultima,
            onDateTimeChanged: (f) => elegida = f,
          ),
        ),
      ),
    ],
    pie: (context) => CobroBotonPrincipal(
      key: const Key('hoja.listo'),
      etiqueta: etiquetaListo,
      alPresionar: () => Navigator.of(context).pop(elegida),
    ),
  );
}

/// Modal con una imagen a pantalla completa (se puede ampliar con los dedos o la rueda).
Future<void> mostrarCobroVisorImagen(BuildContext context, {required String titulo, required ImageProvider imagen}) =>
    CobroHoja.mostrar<void>(
      context,
      titulo: titulo,
      pantallaCompleta: true,
      desplazable: false,
      hijos: (context) => [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(context.tokens.radios.bloque),
            child: ColoredBox(
              color: context.tokens.colores.contenedor,
              child: InteractiveViewer(
                maxScale: 6,
                child: Center(child: Image(image: imagen, fit: BoxFit.contain, gaplessPlayback: true)),
              ),
            ),
          ),
        ),
      ],
    );
