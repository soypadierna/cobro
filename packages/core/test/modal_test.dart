import 'package:cobro_core/cobro_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Escalas de los Transform sobre la ruta de fondo (se encoge a 0.92).
List<double> escalas(WidgetTester tester) => [
  for (final t in tester.widgetList<Transform>(find.ancestor(of: find.text('fondo'), matching: find.byType(Transform))))
    t.transform.storage[0],
];

/// Fondo negro detrás de la ruta encogida.
Finder fondoNegro() => find.byWidgetPredicate((w) => w is ColoredBox && w.color == tokensBase.efectos.fondoModal);

Future<BuildContext> montar(WidgetTester tester, {bool reducir = false}) async {
  late BuildContext ctx;
  await tester.pumpWidget(
    MaterialApp(
      theme: construirTemaCobro(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reducir),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (c) {
            ctx = c;
            return const Center(child: Text('fondo'));
          },
        ),
      ),
    ),
  );
  return ctx;
}

Future<String?> abrir(BuildContext ctx) => CobroHoja.mostrar<String>(
  ctx,
  titulo: 'Método',
  hijos: (context) => [TextButton(onPressed: () => Navigator.of(context).pop('e'), child: const Text('Efectivo'))],
);

void main() {
  final ef = tokensBase.efectos;

  testWidgets('la ruta de fondo se encoge a 0.92 y el modal entra en 480 ms', (tester) async {
    final ctx = await montar(tester);
    final r = abrir(ctx);
    await tester.pump();
    await tester.pump(ef.duracionModal ~/ 2);
    // A mitad de camino el fondo ya se encoge (entre 0.92 y 1).
    expect(escalas(tester).any((e) => e < 1 && e > ef.escalaFondoModal), isTrue);
    await tester.pump(ef.duracionModal ~/ 2);
    final ruta = ModalRoute.of(tester.element(find.text('Método')))!;
    // El ticker arranca un cuadro después del push: un cuadro de margen.
    await tester.pump(const Duration(milliseconds: 17));
    expect(ruta.animation!.status, AnimationStatus.completed, reason: 'la transición dura 480 ms');
    expect(fondoNegro(), findsOneWidget);
    expect(escalas(tester).any((e) => (e - ef.escalaFondoModal).abs() < 0.001), isTrue);
    expect(find.text('Método'), findsOneWidget);
    await tester.tap(find.text('Efectivo'));
    await tester.pumpAndSettle();
    expect(await r, 'e');
    expect(escalas(tester).any((e) => e < 1), isFalse);
  });

  testWidgets('se cierra con la X, deslizando hacia abajo y con atrás', (tester) async {
    final ctx = await montar(tester);

    var r = abrir(ctx);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(TextosCore.cerrar));
    await tester.pumpAndSettle();
    expect(await r, isNull);
    expect(find.text('Método'), findsNothing);

    r = abrir(ctx);
    await tester.pumpAndSettle();
    await tester.fling(find.text('Método'), const Offset(0, 300), 1500);
    await tester.pumpAndSettle();
    expect(await r, isNull);
    expect(find.text('Método'), findsNothing);

    // Un arrastre corto no lo cierra: vuelve a su lugar.
    r = abrir(ctx);
    await tester.pumpAndSettle();
    await tester.drag(find.text('Método'), const Offset(0, 20));
    await tester.pumpAndSettle();
    expect(find.text('Método'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(await r, isNull);
    expect(find.text('Método'), findsNothing);
  });

  testWidgets('con reducir movimiento: fundido simple, sin encoger el fondo', (tester) async {
    final ctx = await montar(tester, reducir: true);
    final r = abrir(ctx);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.ancestor(of: find.text('Método'), matching: find.byType(FadeTransition)), findsWidgets);
    await tester.pumpAndSettle();
    expect(escalas(tester).any((e) => e < 1), isFalse);
    expect(fondoNegro(), findsNothing);
    await tester.tap(find.text('Efectivo'));
    await tester.pumpAndSettle();
    expect(await r, 'e');
  });

  testWidgets('escritorio: modal centrado, ancho máximo 480 y sin barra de arrastre', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ctx = await montar(tester);
    final r = abrir(ctx);
    await tester.pumpAndSettle();
    final caja = tester.getRect(find.ancestor(of: find.text('Método'), matching: find.byType(Material)).first);
    expect(caja.width, lessThanOrEqualTo(ef.anchoModal));
    expect(caja.center.dx, closeTo(640, 1));
    expect(caja.center.dy, closeTo(450, 1));
    expect(find.bySemanticsLabel(TextosCore.arrastrarParaCerrar), findsNothing);
    await tester.tap(find.text('Efectivo'));
    await tester.pumpAndSettle();
    expect(await r, 'e');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('confirmar devuelve true o false', (tester) async {
    final ctx = await montar(tester);
    var r = CobroModal.confirmar(ctx, titulo: '¿Salir?', confirmar: 'Salir');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('modal.confirmar')));
    await tester.pumpAndSettle();
    expect(await r, isTrue);
    r = CobroModal.confirmar(ctx, titulo: '¿Salir?', confirmar: 'Salir');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('modal.cancelar')));
    await tester.pumpAndSettle();
    expect(await r, isFalse);
  });
}
