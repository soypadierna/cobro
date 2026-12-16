import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

// Transiciones de los flujos de pantalla (rediseño de "Nueva solicitud"). Duraciones y curva salen
// de los tokens; con "reducir movimiento" se cambian por un fundido corto o por nada.

bool _reducir(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Página de go_router que entra con un fundido (p. ej. el paso 1 tras cerrar el modal de inicio).
CustomTransitionPage<T> cobroPaginaFundido<T>({required LocalKey key, required Widget child, required CobroEfectos efectos}) =>
    CustomTransitionPage<T>(
      key: key,
      child: child,
      transitionDuration: efectos.duracionModal,
      reverseTransitionDuration: efectos.duracionModal,
      transitionsBuilder: (context, animation, _, child) =>
          FadeTransition(opacity: CurvedAnimation(parent: animation, curve: efectos.curvaModal), child: child),
    );

/// Pasos de un flujo en la misma pantalla: avanzar empuja el siguiente desde la derecha (el
/// anterior se corre un 30 % a la izquierda); volver hace lo contrario. Los dos pasos conservan su
/// estado; solo el visible recibe toques y foco.
class CobroPasos extends StatefulWidget {
  const CobroPasos({super.key, required this.indice, required this.pasos});
  final int indice;
  final List<Widget> pasos;

  @override
  State<CobroPasos> createState() => _EstadoPasos();
}

class _EstadoPasos extends State<CobroPasos> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, value: widget.indice.toDouble());
  late int _desde = widget.indice;

  @override
  void didUpdateWidget(CobroPasos anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.indice == widget.indice) return;
    _desde = anterior.indice;
    final ef = context.tokens.efectos;
    final destino = widget.indice.toDouble();
    if (_reducir(context)) {
      _c.value = destino;
    } else {
      unawaited(_c.animateTo(destino, duration: ef.duracionModal, curve: ef.curvaModal));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) {
      final ancho = MediaQuery.sizeOf(context).width;
      final v = _c.value;
      final visibles = {widget.indice, if (_c.isAnimating) _desde};
      return ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Siempre la misma estructura por paso: el estado de cada uno no se pierde al ocultarlo.
            for (var i = 0; i < widget.pasos.length; i++)
              Offstage(
                key: ValueKey(i),
                offstage: !(visibles.contains(i) || v.floor() == i || v.ceil() == i),
                child: TickerMode(enabled: visibles.contains(i), child: _paso(i, v, ancho)),
              ),
          ],
        ),
      );
    },
  );

  Widget _paso(int i, double v, double ancho) {
    // d < 0: el paso quedó atrás (se corre 30 %); d > 0: viene de la derecha (entero).
    final d = i - v;
    final dx = d < 0 ? d * 0.3 * ancho : d * ancho;
    final activo = i == widget.indice;
    return Transform.translate(
      offset: Offset(dx, 0),
      child: IgnorePointer(
        ignoring: !activo,
        child: ExcludeFocus(
          excluding: !activo,
          child: ExcludeSemantics(excluding: !activo, child: widget.pasos[i]),
        ),
      ),
    );
  }
}

/// La foto del solicitante entra creciendo desde el centro (escala 0.5 → 1 con fundido) tras un
/// breve retardo, la primera vez que se muestra.
class CobroEntradaAvatar extends StatefulWidget {
  const CobroEntradaAvatar({super.key, required this.child, this.animar = true});
  final Widget child;

  /// false: aparece sin animación (p. ej. al volver a un borrador).
  final bool animar;

  @override
  State<CobroEntradaAvatar> createState() => _EstadoEntradaAvatar();
}

class _EstadoEntradaAvatar extends State<CobroEntradaAvatar> with SingleTickerProviderStateMixin {
  AnimationController? _c;
  Timer? _retardo;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final ef = context.tokens.efectos;
    _c = AnimationController(vsync: this, duration: ef.duracionEntradaPerfil, value: widget.animar ? 0 : 1);
    if (widget.animar && !_reducir(context)) {
      _retardo = Timer(ef.retardoEntradaPerfil, () => unawaited(_c?.forward()));
    } else {
      _c!.value = 1;
    }
  }

  @override
  void dispose() {
    _retardo?.cancel();
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ef = context.tokens.efectos;
    final curva = CurvedAnimation(parent: _c!, curve: ef.curvaModal);
    return FadeTransition(
      opacity: curva,
      child: ScaleTransition(
        scale: Tween<double>(begin: ef.escalaInicialPerfil, end: 1).animate(curva),
        child: widget.child,
      ),
    );
  }
}

/// Imagen de la vista previa: mientras se analiza muestra la [original] tal como se subió; cuando
/// llega la [procesada], esta entra enderezándose y expandiéndose (desde una tarjeta girada y
/// pequeña hasta llenar el área) y la original se desvanece. [variante] alterna el giro inicial
/// (frente y reverso giran hacia lados distintos).
class CobroImagenPrevia extends StatefulWidget {
  const CobroImagenPrevia({
    super.key,
    required this.original,
    this.procesada,
    this.variante = 0,
    this.etiquetaOriginal,
    this.etiquetaProcesada,
  });
  /// Proporción del área de la imagen (tercio superior del modal, de borde a borde).
  static const double razon = 390 / 264;

  final Uint8List? original;
  final Uint8List? procesada;
  final int variante;
  final String? etiquetaOriginal;
  final String? etiquetaProcesada;

  @override
  State<CobroImagenPrevia> createState() => _EstadoImagenPrevia();
}

class _EstadoImagenPrevia extends State<CobroImagenPrevia> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  // Tarjeta de partida (como en la foto): desplazamiento, escala, giro y sesgo.
  static const _inicio = [
    (dx: 14.0, dy: 10.0, escala: 0.66, giro: -8.0, sesgo: -4.0),
    (dx: -10.0, dy: 14.0, escala: 0.64, giro: 6.0, sesgo: 3.0),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c ??= AnimationController(
      vsync: this,
      duration: context.tokens.efectos.duracionEnderezar,
      value: widget.procesada == null ? 0 : 1,
    );
  }

  @override
  void didUpdateWidget(CobroImagenPrevia anterior) {
    super.didUpdateWidget(anterior);
    if (widget.procesada == null) {
      _c!.value = 0;
    } else if (anterior.procesada == null || !identical(anterior.procesada, widget.procesada)) {
      if (_reducir(context)) {
        _c!.value = 1;
      } else {
        unawaited(_c!.forward(from: 0));
      }
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ef = t.efectos;
    final curva = CurvedAnimation(parent: _c!, curve: ef.curvaModal);
    return ColoredBox(
      color: t.colores.superficie,
      child: AnimatedBuilder(
        animation: curva,
        builder: (context, _) {
          final v = curva.value;
          final p = _inicio[widget.variante % _inicio.length];
          final q = 1 - v;
          final matriz = Matrix4.identity()
            ..translateByDouble(p.dx * q, p.dy * q, 0, 1)
            ..scaleByDouble(p.escala + (1 - p.escala) * v, p.escala + (1 - p.escala) * v, 1, 1)
            ..rotateZ(p.giro * q * math.pi / 180)
            ..multiply(Matrix4.skewX(p.sesgo * q * math.pi / 180));
          return Stack(
            fit: StackFit.expand,
            children: [
              if (widget.original != null && v < 1)
                Opacity(
                  opacity: widget.procesada == null ? 1 : q,
                  child: Image.memory(
                    widget.original!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    semanticLabel: widget.etiquetaOriginal,
                  ),
                ),
              if (widget.procesada != null)
                Transform(
                  alignment: Alignment.center,
                  transform: matriz,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(t.radios.menu * q),
                      boxShadow: [
                        BoxShadow(color: t.colores.sombra.withValues(alpha: t.colores.sombra.a * q * 2), blurRadius: 30, offset: const Offset(0, 18)),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(t.radios.menu * q),
                      child: Image.memory(
                        widget.procesada!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        semanticLabel: widget.etiquetaProcesada,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
