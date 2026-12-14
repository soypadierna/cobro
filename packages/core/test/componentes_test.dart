import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> montar(WidgetTester tester, Widget hijo) => tester.pumpWidget(
      MaterialApp(theme: construirTemaCobro(), home: Scaffold(body: ListView(children: [hijo]))),
    );

double _luminancia(Color c) => c.computeLuminance();
double contraste(Color a, Color b) {
  final (x, y) = (_luminancia(a), _luminancia(b));
  return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
}

void main() {
  final c = tokensBase.colores;

  test('los colores de texto y estado cumplen contraste AA sobre fondo y superficie', () {
    for (final color in [c.texto, c.textoSecundario, c.error, c.exito, c.advertencia]) {
      expect(contraste(color, c.fondo), greaterThanOrEqualTo(4.5), reason: '$color sobre fondo');
      expect(contraste(color, c.superficie), greaterThanOrEqualTo(4.5), reason: '$color sobre superficie');
    }
    // Primario: texto sobre fondo (AA) y blanco sobre primario (AA). Sobre superficie solo se usa
    // como elemento de interfaz (≥ 3:1), nunca como texto.
    expect(contraste(c.primario, c.fondo), greaterThanOrEqualTo(4.5));
    expect(contraste(c.sobrePrimario, c.primario), greaterThanOrEqualTo(4.5));
    expect(contraste(c.primario, c.superficie), greaterThanOrEqualTo(3));
  });

  test('la tipografía usa Figtree empaquetada y las medidas del sistema', () {
    final t = tokensBase;
    expect(t.tipografia.tituloPantalla.fontFamily, 'packages/cobro_core/Figtree');
    expect(t.tipografia.tituloPantalla.fontSize, 32);
    expect(t.tipografia.tituloPantalla.letterSpacing, -0.5);
    expect(t.tipografia.cuerpo.fontSize, 17);
    expect(t.tipografia.secundario.fontSize, 15);
    expect([t.medidas.alturaBoton, t.medidas.alturaCampo, t.medidas.alturaFila], [64, 64, 56]);
    expect([t.radios.tarjeta, t.radios.botonIcono, t.espacios.margenPantalla], [24, 28, 24]);
  });

  testWidgets('CobroBotonPrincipal: deshabilitado sin acción y sin toques mientras carga', (tester) async {
    var toques = 0;
    await montar(tester, CobroBotonPrincipal(etiqueta: 'Enviar', alPresionar: () => toques++));
    expect(tester.getSize(find.byType(FilledButton)).height, 64);
    await tester.tap(find.text('Enviar'));
    expect(toques, 1);

    await montar(tester, const CobroBotonPrincipal(etiqueta: 'Enviar', alPresionar: null));
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);

    await montar(tester, CobroBotonPrincipal(etiqueta: 'Enviar', alPresionar: () => toques++, cargando: true));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    expect(toques, 1);
  });

  testWidgets('CobroSegmentado cambia de opción', (tester) async {
    String? elegido;
    await montar(
      tester,
      CobroSegmentado<String>(
        opciones: const [CobroSegmento('n', 'Nuevo'), CobroSegmento('e', 'Existente')],
        seleccionado: 'n',
        alCambiar: (v) => elegido = v,
      ),
    );
    await tester.tap(find.text('Existente'));
    expect(elegido, 'e');
  });

  testWidgets('CobroFilaOpcion muestra el valor como chip y el error debajo', (tester) async {
    await montar(tester, CobroFilaOpcion(titulo: 'Fiador', valor: 'Ninguno', alTocar: () {}, error: 'En mora'));
    expect(find.descendant(of: find.byType(CobroChip), matching: find.text('Ninguno')), findsOneWidget);
    expect(find.text('En mora'), findsOneWidget);
  });

  testWidgets('CobroCampo marca un aviso sin bloquear y muestra el error', (tester) async {
    await montar(tester, const CobroCampo(etiqueta: 'Cédula', aviso: 'Revisa este dato'));
    expect(find.text('Revisa este dato'), findsOneWidget);
    expect(find.bySemanticsLabel('Revisar'), findsOneWidget);
    await montar(tester, const CobroCampo(etiqueta: 'Cédula', error: 'Obligatorio', aviso: 'x'));
    expect(find.text('Obligatorio'), findsOneWidget);
    expect(find.text('x'), findsNothing);
  });

  testWidgets('CobroScaffoldModal: título, cerrar/volver y pie', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: construirTemaCobro(),
      home: const CobroScaffoldModal(titulo: 'Nueva solicitud', hijos: [Text('cuerpo')], pie: Text('pie')),
    ));
    expect(find.text('Nueva solicitud'), findsOneWidget);
    expect(find.byTooltip(TextosCore.cerrar), findsOneWidget);
    expect(find.text('pie'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(
      theme: construirTemaCobro(),
      home: const CobroScaffoldModal(titulo: 'Clientes', hijos: [], volver: true),
    ));
    expect(find.byTooltip(TextosCore.volver), findsOneWidget);
  });

  testWidgets('CobroZonaCarga: botón agregar y lo agregado debajo', (tester) async {
    var agregar = 0;
    await montar(
      tester,
      CobroZonaCarga(
        titulo: 'Agregar documentos',
        subtitulo: 'Faltan: cédula (frente)',
        alAgregar: () => agregar++,
        etiquetaAgregar: 'Agregar documento',
        hijos: const [Text('doc 1')],
      ),
    );
    await tester.tap(find.byTooltip('Agregar documento'));
    expect(agregar, 1);
    expect(find.text('doc 1'), findsOneWidget);
  });
}
