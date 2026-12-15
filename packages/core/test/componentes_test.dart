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
    for (final color in [c.texto, c.error, c.exito, c.advertencia]) {
      expect(contraste(color, c.fondo), greaterThanOrEqualTo(4.5), reason: '$color sobre fondo');
      expect(contraste(color, c.superficie), greaterThanOrEqualTo(4.5), reason: '$color sobre superficie');
    }
    // Gris secundario del rediseño (#8E8E93, valores de fila y subtítulos): la captura manda y
    // queda en 3:1 (AA para texto grande e interfaz), no en 4.5:1. Anotado en el reporte.
    expect(contraste(c.textoSecundario, c.fondo), greaterThanOrEqualTo(3));
    expect(contraste(c.textoSecundario, c.superficie), greaterThanOrEqualTo(3));
    // Primario: texto sobre fondo (AA) y blanco sobre primario (AA). Sobre superficie solo se usa
    // como elemento de interfaz (≥ 3:1), nunca como texto.
    expect(contraste(c.primario, c.fondo), greaterThanOrEqualTo(4.5));
    expect(contraste(c.sobrePrimario, c.primario), greaterThanOrEqualTo(4.5));
    expect(contraste(c.primario, c.superficie), greaterThanOrEqualTo(3));
    // Puntos de estado (no texto): ≥ 3:1 sobre la superficie donde se muestran.
    for (final p in [c.exito, c.error, c.advertenciaIndicador]) {
      expect(contraste(p, c.superficie), greaterThanOrEqualTo(3), reason: '$p sobre superficie');
    }
    // El texto sigue legible sobre el fondo de aviso de un dato dudoso.
    expect(contraste(c.texto, c.avisoFondo), greaterThanOrEqualTo(4.5));
  });

  test('la tipografía usa Figtree empaquetada y las medidas del sistema', () {
    final t = tokensBase;
    expect(t.tipografia.tituloPantalla.fontFamily, 'packages/cobro_core/Figtree');
    expect(t.tipografia.tituloPantalla.fontSize, 32);
    expect(t.tipografia.tituloPantalla.letterSpacing, -0.5);
    expect(t.tipografia.cuerpo.fontSize, 17);
    expect(t.tipografia.secundario.fontSize, 15);
    expect([t.medidas.alturaBoton, t.medidas.alturaCampo, t.medidas.alturaFila], [50, 64, 56]);
    expect([t.medidas.barraNav, t.medidas.fila, t.medidas.botonCirculo, t.medidas.avatarPerfil], [44, 46, 28, 144]);
    expect([t.tipografia.boton.fontSize, t.tipografia.tituloModal.fontSize, t.tipografia.montoGrande.fontSize], [17, 28, 48]);
    expect([t.radios.tarjeta, t.radios.botonIcono, t.espacios.margenPantalla], [24, 28, 24]);
  });

  testWidgets('CobroBotonPrincipal: deshabilitado sin acción y sin toques mientras carga', (tester) async {
    var toques = 0;
    await montar(tester, CobroBotonPrincipal(etiqueta: 'Enviar', alPresionar: () => toques++));
    expect(tester.getSize(find.byType(FilledButton)).height, 50);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).style, isNull); // píldora del tema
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

  testWidgets('CobroZonaCarga: vacía muestra el botón "+" grande; con imágenes, la fila y el estado', (tester) async {
    final semantica = tester.ensureSemantics();
    var agregar = 0;
    await montar(
      tester,
      CobroZonaCarga(
        titulo: 'Subir imágenes',
        subtitulo: 'Cédula por ambos lados',
        alAgregar: () => agregar++,
        etiquetaAgregar: 'Agregar imagen',
      ),
    );
    expect(find.text('Cédula por ambos lados'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Agregar imagen'));
    expect(agregar, 1);

    var quitar = 0;
    await montar(
      tester,
      CobroZonaCarga(
        titulo: 'Subir imágenes',
        tituloCargado: 'Cédula',
        alAgregar: () => agregar++,
        etiquetaAgregar: 'Agregar imagen',
        elementos: [
          CobroMiniaturaCarga(
            imagen: const SizedBox(width: 160, height: 100),
            etiqueta: 'Frente',
            etiquetaQuitar: 'Quitar Frente',
            alQuitar: () => quitar++,
          ),
        ],
        estado: const CobroEstadoLectura(
          estado: CobroEstadoProceso.dudoso,
          titulo: 'Lectura dudosa',
          subtitulo: 'Revisa la fecha de nacimiento',
        ),
      ),
    );
    expect(find.text('Cédula'), findsOneWidget);
    expect(find.text('Frente'), findsOneWidget);
    expect(find.text('Revisa la fecha de nacimiento'), findsOneWidget);
    expect(tester.getSize(find.byType(CobroMiniaturaCarga)), const Size(92, 92));
    await tester.tap(find.byTooltip('Quitar Frente'));
    expect(quitar, 1);
    await tester.tap(find.byTooltip('Agregar imagen'));
    expect(agregar, 2);

    // Documento completo: sin botón "+".
    await montar(
      tester,
      CobroZonaCarga(
        titulo: 'Subir imágenes',
        alAgregar: () => agregar++,
        etiquetaAgregar: 'Agregar imagen',
        mostrarAgregar: false,
        elementos: [
          const CobroMiniaturaCarga(imagen: SizedBox(), etiqueta: 'Frente', etiquetaQuitar: 'Quitar Frente'),
        ],
      ),
    );
    expect(find.byTooltip('Agregar imagen'), findsNothing);
    semantica.dispose();
  });

  testWidgets('hojas: opciones y selector de fecha devuelven lo elegido; cerrar devuelve null', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      theme: construirTemaCobro(),
      home: Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      }),
    ));
    final opcion = mostrarCobroHojaOpciones<String>(
      ctx,
      titulo: 'Método',
      opciones: const [CobroOpcionHoja(valor: 'e', etiqueta: 'Efectivo'), CobroOpcionHoja(valor: 't', etiqueta: 'Transferencia')],
    );
    await tester.pumpAndSettle();
    expect(find.text('Método'), findsOneWidget);
    await tester.tap(find.text('Transferencia'));
    await tester.pumpAndSettle();
    expect(await opcion, 't');

    final fecha = mostrarCobroSelectorFecha(
      ctx,
      titulo: 'Nacimiento',
      etiquetaListo: 'Listo',
      inicial: DateTime(1990, 5, 17),
      primera: DateTime(1900),
      ultima: DateTime(2026),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hoja.fecha')), findsOneWidget);
    await tester.tap(find.byKey(const Key('hoja.listo')));
    await tester.pumpAndSettle();
    expect(await fecha, DateTime(1990, 5, 17));

    final cerrada = mostrarCobroSelectorFecha(
      ctx,
      titulo: 'Nacimiento',
      etiquetaListo: 'Listo',
      inicial: DateTime(1990, 5, 17),
      primera: DateTime(1900),
      ultima: DateTime(2026),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(TextosCore.cerrar));
    await tester.pumpAndSettle();
    expect(await cerrada, isNull);
  });

  testWidgets('CobroTextoDesvanecido: solo se desvanece si no cabe', (tester) async {
    Future<void> con(String nombre) => montar(
      tester,
      Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: 200,
          child: CobroTextoDesvanecido(nombre, estilo: const TextStyle(fontSize: 17)),
        ),
      ),
    );
    await con('Ana Ruiz');
    expect(find.byType(ShaderMask), findsNothing);
    await con('María Fernanda de los Ángeles López Rojas Villalobos');
    expect(find.byType(ShaderMask), findsOneWidget);
  });

  testWidgets('CobroTarjetaPersona: plegada no muestra los campos; al desplegar sí', (tester) async {
    var desplegado = false;
    await tester.pumpWidget(MaterialApp(
      theme: construirTemaCobro(),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => CobroTarjetaPersona(
            nombre: 'Ana Ruiz',
            detalle: '1 1234 0567',
            desplegado: desplegado,
            alAlternar: () => setState(() => desplegado = !desplegado),
            etiquetaDesplegar: 'Desplegar datos',
            etiquetaPlegar: 'Plegar datos',
            hijos: const [Text('campos')],
          ),
        ),
      ),
    ));
    expect(find.text('campos'), findsNothing);
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    await tester.tap(find.byTooltip('Desplegar datos'));
    await tester.pump();
    expect(find.text('campos'), findsOneWidget);
    expect(find.byTooltip('Plegar datos'), findsOneWidget);
  });

  testWidgets('CobroCampoTelefono: bandera, prefijo y selector de país', (tester) async {
    final semantica = tester.ensureSemantics();
    var pais = 0;
    final c = TextEditingController();
    await montar(
      tester,
      CobroCampoTelefono(
        pais: 'CR',
        prefijo: '+506',
        controller: c,
        etiqueta: 'Teléfono',
        etiquetaPais: 'País del teléfono',
        alTocarPais: () => pais++,
      ),
    );
    expect(find.text('+506'), findsOneWidget);
    expect(find.byType(CobroBandera), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('País del teléfono'));
    expect(pais, 1);
    c.dispose();
    semantica.dispose();
  });
}
