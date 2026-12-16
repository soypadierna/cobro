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
  test('contraste en claro y oscuro: texto AA; las excepciones son las del diseño (ADR-025)', () {
    for (final (modo, k) in [('claro', coloresClaros), ('oscuro', coloresOscuros)]) {
      for (final fondo in [k.fondo, k.contenedor]) {
        expect(contraste(k.texto, fondo), greaterThanOrEqualTo(4.5), reason: '$modo: texto');
        // Puntos de estado e íconos (no texto): ≥ 3:1.
        for (final p in [k.error, k.exito, k.advertenciaIndicador]) {
          expect(contraste(p, fondo), greaterThanOrEqualTo(3), reason: '$modo: $p');
        }
      }
      expect(contraste(k.texto, k.avisoFondo), greaterThanOrEqualTo(4.5), reason: '$modo: dato dudoso');
    }
    final (cl, os) = (coloresClaros, coloresOscuros);
    // Claro: estados como texto sobre fondo y contenedor, AA.
    for (final color in [cl.error, cl.exito]) {
      expect(contraste(color, cl.fondo), greaterThanOrEqualTo(4.5));
    }
    expect(contraste(cl.sobrePrimario, cl.primario), greaterThanOrEqualTo(4.5));
    expect(contraste(cl.primario, cl.contenedor), greaterThanOrEqualTo(4.5));
    // Excepciones que impone la tabla del diseño (anotadas en el reporte y en la ADR):
    // gris secundario 2.89:1 sobre el fondo claro, primario 4.14:1 sobre el fondo claro,
    // en oscuro error/éxito ~3.1–3.9:1 y blanco sobre el primario 3.85:1.
    expect(contraste(cl.textoSecundario, cl.fondo), greaterThanOrEqualTo(2.8));
    expect(contraste(cl.primario, cl.fondo), greaterThanOrEqualTo(4));
    expect(contraste(os.sobrePrimario, os.primario), greaterThanOrEqualTo(3.8));
    expect(contraste(os.textoSecundario, os.contenedor), greaterThanOrEqualTo(4.5));
  });

  test('la tipografía usa Figtree empaquetada y las medidas del sistema', () {
    final t = tokensBase;
    expect(t.tipografia.tituloPantalla.fontFamily, 'packages/cobro_core/Figtree');
    expect(t.tipografia.tituloPantalla.fontSize, 32);
    expect(t.tipografia.tituloPantalla.letterSpacing, -0.5);
    expect(t.tipografia.cuerpo.fontSize, 17);
    expect(t.tipografia.secundario.fontSize, 15);
    expect([t.medidas.alturaBoton, t.medidas.alturaCampo, t.medidas.alturaFila], [50, 64, 56]);
    expect([t.medidas.barraNav, t.medidas.fila, t.medidas.botonCirculo, t.medidas.avatarPerfil], [48, 58, 28, 144]);
    expect([t.medidas.botonNav, t.medidas.iconoNav, t.medidas.iconoChevron, t.radios.grupo], [48, 20, 14, 26]);
    expect(t.tipografia.tituloEncabezado.fontSize, 28);
    expect(t.tipografia.tituloEncabezado.fontWeight, FontWeight.w700);
    expect([t.tipografia.boton.fontSize, t.tipografia.tituloModal.fontSize, t.tipografia.montoGrande.fontSize], [17, 28, 48]);
    expect([t.radios.tarjeta, t.espacios.margenPantalla, t.espacios.grupo, t.espacios.textoSuelto], [24, 16, 8, 24]);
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

  testWidgets('CobroPantalla: título, cerrar/volver y pie', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: construirTemaCobro(),
      home: const CobroPantalla(titulo: 'Nueva solicitud', hijos: [Text('cuerpo')], pie: Text('pie'), volver: false),
    ));
    expect(find.text('Nueva solicitud'), findsOneWidget);
    expect(find.byTooltip(TextosCore.cerrar), findsOneWidget);
    expect(find.text('pie'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(
      theme: construirTemaCobro(),
      home: const CobroPantalla(titulo: 'Clientes', subtitulo: 'Cédula por ambos lados', hijos: []),
    ));
    expect(find.byTooltip(TextosCore.volver), findsOneWidget);
    // Botón de navegación de 48 a 16 del borde; título a 40 (alineado con los íconos de las filas).
    expect(tester.getSize(find.byType(CobroBotonNav)), const Size(48, 48));
    expect(tester.getTopLeft(find.byType(CobroBotonNav)).dx, 16);
    expect(tester.getTopLeft(find.text('Clientes')).dx, 40);
    // Subtítulo: como mucho el ancho del título + 10 %, en 2 renglones con elipsis.
    final sub = tester.widget<Text>(find.text('Cédula por ambos lados'));
    expect(sub.maxLines, 2);
    expect(tester.getSize(find.text('Cédula por ambos lados')).width,
        lessThanOrEqualTo(tester.getSize(find.text('Clientes')).width * 1.1 + 0.5));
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
