import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'componentes_datos.dart' show CobroEstadoProceso;
import 'tokens.dart';

/// Marco animado de una imagen mientras se analiza (P6, Ajustes 2):
/// - una línea de luz recorre la imagen de arriba abajo, con un brillo suave azul-violeta, en bucle;
/// - el borde lleva un gradiente azul → violeta → azul que gira;
/// - al terminar, el borde pasa al color del resultado (verde, ámbar o rojo) en
///   `CobroEfectos.duracionResultado` y queda así.
///
/// Con "reducir movimiento" no hay barrido ni giro: el borde queda quieto. [paso] es el paso real
/// del análisis que está corriendo (lo anuncia el lector de pantalla); quien llama lo muestra.
/// Colores, grosor y duraciones salen de los tokens.
class CobroAnalisisDocumento extends StatefulWidget {
  const CobroAnalisisDocumento({super.key, required this.hijo, this.resultado, this.paso, this.radio});

  final Widget hijo;

  /// null o [CobroEstadoProceso.procesando]: analizando.
  final CobroEstadoProceso? resultado;
  final String? paso;

  /// Radio de las esquinas; por defecto el de las miniaturas.
  final double? radio;

  @override
  State<CobroAnalisisDocumento> createState() => _EstadoAnalisis();
}

class _EstadoAnalisis extends State<CobroAnalisisDocumento> with TickerProviderStateMixin {
  late final AnimationController _barrido = AnimationController(vsync: this);
  late final AnimationController _giro = AnimationController(vsync: this);
  late final AnimationController _final = AnimationController(vsync: this);
  bool _reducido = false;

  bool get _analizando => widget.resultado == null || widget.resultado == CobroEstadoProceso.procesando;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final e = context.tokens.efectos;
    _barrido.duration = e.duracionBarrido;
    _giro.duration = e.duracionGiro;
    _final.duration = e.duracionResultado;
    _reducido = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _sincronizar();
  }

  @override
  void didUpdateWidget(CobroAnalisisDocumento anterior) {
    super.didUpdateWidget(anterior);
    _sincronizar();
  }

  void _sincronizar() {
    if (_analizando && !_reducido) {
      if (!_barrido.isAnimating) _barrido.repeat();
      if (!_giro.isAnimating) _giro.repeat();
    } else {
      _barrido.stop();
      _giro.stop();
    }
    if (_analizando) {
      _final.value = 0;
    } else if (_final.value == 0 && !_final.isAnimating) {
      if (_reducido) {
        _final.value = 1;
      } else {
        _final.forward();
      }
    }
  }

  @override
  void dispose() {
    _barrido.dispose();
    _giro.dispose();
    _final.dispose();
    super.dispose();
  }

  Color? _colorResultado(CobroColores c) => switch (widget.resultado) {
    CobroEstadoProceso.correcto => c.exito,
    CobroEstadoProceso.dudoso => c.advertencia,
    CobroEstadoProceso.fallido => c.error,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final radio = widget.radio ?? t.radios.miniatura;
    return Semantics(
      liveRegion: widget.paso != null,
      label: widget.paso,
      child: CustomPaint(
        foregroundPainter: PintorAnalisis(
          barrido: _barrido,
          giro: _giro,
          resultado: _final,
          analizando: _analizando && !_reducido,
          inicio: t.efectos.analisisInicio,
          fin: t.efectos.analisisFin,
          luz: t.colores.sobrePrimario,
          colorResultado: _colorResultado(t.colores),
          grosor: t.efectos.grosorBordeAnalisis,
          radio: radio,
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(radio), child: widget.hijo),
      ),
    );
  }
}

/// Pinta el barrido y el borde. Público para las pruebas (lee [colorBorde] y [posicionBarrido]).
class PintorAnalisis extends CustomPainter {
  PintorAnalisis({
    required this.barrido,
    required this.giro,
    required this.resultado,
    required this.analizando,
    required this.inicio,
    required this.fin,
    required this.luz,
    required this.colorResultado,
    required this.grosor,
    required this.radio,
  }) : super(repaint: Listenable.merge([barrido, giro, resultado]));

  final Animation<double> barrido;
  final Animation<double> giro;
  final Animation<double> resultado;
  final bool analizando;
  final Color inicio;
  final Color fin;

  /// Color de la línea de luz.
  final Color luz;
  final Color? colorResultado;
  final double grosor;
  final double radio;

  /// Colores del gradiente del borde ahora mismo (iguales al del resultado al terminar).
  List<Color> get colorBorde {
    final r = colorResultado;
    final t = Curves.easeOut.transform(resultado.value);
    return [
      for (final c in [inicio, fin, inicio]) r == null ? c : Color.lerp(c, r, t)!,
    ];
  }

  /// 0 (arriba) a 1 (abajo); null si no hay barrido.
  double? get posicionBarrido => analizando ? barrido.value : null;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect.deflate(grosor / 2), Radius.circular(math.max(0, radio - grosor / 2)));
    final y = posicionBarrido;
    if (y != null) {
      canvas.save();
      canvas.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(radio)));
      final alto = size.height * 0.22;
      final centro = y * (size.height + alto) - alto / 2;
      final banda = Rect.fromLTWH(0, centro - alto / 2, size.width, alto);
      canvas.drawRect(
        banda,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              inicio.withValues(alpha: 0),
              Color.lerp(inicio, fin, 0.5)!.withValues(alpha: 0.35),
              fin.withValues(alpha: 0),
            ],
          ).createShader(banda),
      );
      // La línea de luz.
      canvas.drawRect(
        Rect.fromLTWH(0, centro - 0.75, size.width, 1.5),
        Paint()..color = luz.withValues(alpha: 0.85),
      );
      canvas.restore();
    }
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = grosor
        ..shader = SweepGradient(
          colors: colorBorde,
          transform: GradientRotation(giro.value * 2 * math.pi),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(PintorAnalisis anterior) =>
      anterior.analizando != analizando ||
      anterior.colorResultado != colorResultado ||
      anterior.inicio != inicio ||
      anterior.fin != fin ||
      anterior.luz != luz ||
      anterior.grosor != grosor ||
      anterior.radio != radio;
}
