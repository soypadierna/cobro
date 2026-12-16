import 'dart:async';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> montar(WidgetTester tester, Widget hijo) => tester.pumpWidget(
  MaterialApp(theme: construirTemaCobro(), home: Scaffold(body: ListView(children: [hijo]))),
);

final asa = find.byWidgetPredicate((w) => w is Semantics && w.properties.label == TextosCore.arrastrarParaCerrar);

void main() {
  testWidgets('CobroBarraNav: título centrado y volver', (tester) async {
    var volvio = 0;
    await montar(tester, CobroBarraNav(titulo: 'Nueva solicitud', alVolver: () => volvio++));
    expect(tester.getSize(find.byType(CobroBarraNav)).height, 48);
    expect(tester.getSize(find.byType(CobroBotonNav)), const Size(48, 48));
    await tester.tap(find.byTooltip(TextosCore.volver));
    expect(volvio, 1);
    final ancho = tester.getSize(find.byType(CobroBarraNav)).width;
    expect(tester.getCenter(find.text('Nueva solicitud')).dx, closeTo(ancho / 2, 0.5));
  });

  testWidgets('CobroGrupo + CobroFila: etiqueta a la izquierda, valor a la derecha, separadores', (tester) async {
    var toques = 0;
    await montar(
      tester,
      CobroGrupo(
        hijos: [
          const CobroFila(etiqueta: 'Nombres', valor: 'María Fernanda'),
          CobroFila(etiqueta: 'Nacimiento', valor: '3 feb 1990', chevron: true, alTocar: () => toques++),
        ],
      ),
    );
    expect(find.byType(CobroSeparador), findsOneWidget);
    final etiqueta = tester.getRect(find.text('Nombres'));
    final valor = tester.getRect(find.text('María Fernanda'));
    expect(etiqueta.left, lessThan(valor.left));
    expect(tester.getSize(find.byType(CobroFila).first).height, greaterThanOrEqualTo(58));
    final grupo = tester.getRect(find.byType(Material).last);
    // Grupo 8 más adentro; el valor llega al borde derecho menos el relleno de 16.
    expect(grupo.left, tester.getRect(find.byType(CobroGrupo)).left + 8);
    expect(valor.right, closeTo(grupo.right - 16, 0.5));
    // El separador no toca ningún extremo: 16 a cada lado (fila sin ícono).
    final linea = tester.getRect(find.descendant(of: find.byType(CobroSeparador), matching: find.byType(ColoredBox)));
    expect(linea.left, grupo.left + 16);
    expect(linea.right, grupo.right - 16);
    await tester.tap(find.text('Nacimiento'));
    expect(toques, 1);
  });

  testWidgets('CobroFilaCampo escribe en línea y alinea a la derecha', (tester) async {
    final ctrl = TextEditingController();
    final foco = FocusNode();
    String? cambio;
    await montar(tester, CobroFilaCampo(etiqueta: 'Monto', controlador: ctrl, foco: foco, alCambiar: (v) => cambio = v));
    await tester.tap(find.text('Monto'));
    await tester.pump();
    expect(foco.hasFocus, isTrue);
    await tester.enterText(find.byType(TextField), '120');
    expect(cambio, '120');
    expect(tester.widget<TextField>(find.byType(TextField)).textAlign, TextAlign.right);
    ctrl.dispose();
    foco.dispose();
  });

  testWidgets('CobroBotonCirculo: 28 y toca', (tester) async {
    var toques = 0;
    await montar(
      tester,
      Center(child: CobroBotonCirculo(forma: CobroForma.cruz, etiqueta: 'Quitar', alPresionar: () => toques++)),
    );
    expect(tester.getSize(find.byType(CobroBotonCirculo)), const Size(28, 28));
    await tester.tap(find.byTooltip('Quitar'));
    expect(toques, 1);
  });

  testWidgets('CobroMenuEmergente abre, marca la opción y devuelve la elegida', (tester) async {
    String? elegido;
    await montar(
      tester,
      Align(
        alignment: Alignment.centerLeft,
        child: CobroMenuEmergente<String>(
          opciones: const [CobroOpcionMenu('efectivo', 'Efectivo'), CobroOpcionMenu('transferencia', 'Transferencia')],
          seleccionado: 'efectivo',
          alElegir: (v) => elegido = v,
        ),
      ),
    );
    expect(find.text('Efectivo'), findsOneWidget);
    await tester.tap(find.text('Efectivo'));
    await tester.pumpAndSettle();
    expect(find.text('Transferencia'), findsOneWidget);
    expect(tester.getSize(find.ancestor(of: find.text('Transferencia'), matching: find.byType(Material)).first).width, 220);
    await tester.tap(find.text('Transferencia'));
    await tester.pumpAndSettle();
    expect(elegido, 'transferencia');
    expect(find.text('Transferencia'), findsNothing);
  });

  testWidgets('CobroModalGrande arranca a 54 del borde y CobroModalImagen no tiene barra', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        theme: construirTemaCobro(),
        home: Builder(
          builder: (c) {
            ctx = c;
            return const Scaffold();
          },
        ),
      ),
    );
    unawaited(CobroModal.mostrarGrande<void>(ctx, builder: (_) => const Text('grande')));
    await tester.pumpAndSettle();
    final material = find.ancestor(of: find.text('grande'), matching: find.byType(Material)).first;
    expect(tester.getRect(material).top, 54);
    expect(asa, findsOneWidget);
    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();

    unawaited(CobroModal.mostrarImagen<void>(ctx, builder: (_) => const Text('imagen')));
    await tester.pumpAndSettle();
    expect(asa, findsNothing);
    final m2 = find.ancestor(of: find.text('imagen'), matching: find.byType(Material)).first;
    expect(tester.getRect(find.text('imagen')).top, tester.getRect(m2).top);
  });
}
