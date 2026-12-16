import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget hijo, {bool reducir = false}) => MaterialApp(
  theme: construirTemaCobro(),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reducir),
    child: Scaffold(body: Center(child: SizedBox.square(dimension: 92, child: hijo))),
  ),
);

PintorAnalisis _pintor(WidgetTester tester) => tester
    .widget<CustomPaint>(find.descendant(of: find.byType(CobroAnalisisDocumento), matching: find.byType(CustomPaint)).first)
    .foregroundPainter! as PintorAnalisis;

void main() {
  final efectos = tokensBase.efectos;

  testWidgets('analizando: la línea recorre de arriba abajo y el borde gira azul-violeta', (tester) async {
    await tester.pumpWidget(_app(const CobroAnalisisDocumento(paso: 'Leyendo código de barras…', hijo: SizedBox.expand())));
    final p = _pintor(tester);
    expect(p.colorBorde, [efectos.analisisInicio, efectos.analisisFin, efectos.analisisInicio]);
    final antes = p.posicionBarrido!;
    await tester.pump(efectos.duracionBarrido * 0.25);
    expect(p.posicionBarrido!, greaterThan(antes));
    expect(p.giro.value, greaterThan(0));
    // El paso real se anuncia al lector de pantalla.
    expect(find.bySemanticsLabel('Leyendo código de barras…'), findsOneWidget);
  });

  testWidgets('al terminar, el borde pasa al color del resultado en la duración del token', (tester) async {
    final colores = tokensBase.colores;
    for (final (resultado, color) in [
      (CobroEstadoProceso.correcto, colores.exito),
      (CobroEstadoProceso.dudoso, colores.advertencia),
      (CobroEstadoProceso.fallido, colores.error),
    ]) {
      await tester.pumpWidget(_app(const CobroAnalisisDocumento(hijo: SizedBox.expand())));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpWidget(_app(CobroAnalisisDocumento(resultado: resultado, hijo: const SizedBox.expand())));
      await tester.pump(efectos.duracionResultado ~/ 2);
      expect(_pintor(tester).colorBorde.first, isNot(color));
      await tester.pump(efectos.duracionResultado ~/ 2);
      final p = _pintor(tester);
      expect(p.colorBorde, everyElement(color));
      expect(p.posicionBarrido, isNull);
      // Sin animaciones pendientes: queda quieto.
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('reducir movimiento: sin barrido ni giro, el resultado sin transición', (tester) async {
    await tester.pumpWidget(_app(const CobroAnalisisDocumento(hijo: SizedBox.expand()), reducir: true));
    expect(_pintor(tester).posicionBarrido, isNull);
    expect(_pintor(tester).giro.status, isNot(AnimationStatus.forward));
    expect(_pintor(tester).barrido.status, isNot(AnimationStatus.forward));
    await tester.pumpWidget(
      _app(const CobroAnalisisDocumento(resultado: CobroEstadoProceso.correcto, hijo: SizedBox.expand()), reducir: true),
    );
    // Sin transición: el color del resultado en el mismo cuadro.
    expect(_pintor(tester).colorBorde, everyElement(tokensBase.colores.exito));
  });
}
