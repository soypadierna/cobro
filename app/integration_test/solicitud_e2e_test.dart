// Prueba e2e de escritorio contra la API local (solo desarrollo, build "demo" con el módulo
// solicitud; demo es Costa Rica: cédula de 9 dígitos, teléfono +506, colones). La imagen se inyecta desde un archivo (sin el diálogo nativo); la lectura es la
// real del servidor (POST /m/solicitud/ocr -> servicio ocr). Ejemplo:
//   flutter test integration_test/solicitud_e2e_test.dart -d windows \
//     --dart-define=E2E_USUARIO=e2e --dart-define=E2E_CONTRASENA=... \
//     --dart-define=E2E_IMAGENES=<carpeta con especimen_frente_rostro.jpg y especimen_reverso.jpg> \
//     --dart-define=E2E_CAPTURAS=<carpeta donde guardar las capturas>
// En Android (-d <emulador>, build de desarrollo con `adb reverse tcp:3000 tcp:3000`) las imágenes
// van en /data/local/tmp/cobro y las capturas en /sdcard/Download/cobro_capt (`adb push` / `adb pull`;
// `flutter test` desinstala la app al terminar, así que no sirve su carpeta propia). Ahí la lectura
// es la de ML Kit en el equipo.
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cobro_app/app.dart';
import 'package:cobro_app/build_config.g.dart';
import 'package:cobro_app/modules.g.dart';
import 'package:cobro_core/cobro_core.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solicitud/solicitud.dart';
import 'package:solicitud/src/textos.dart';

const _usuario = String.fromEnvironment('E2E_USUARIO', defaultValue: 'e2e');
const _contrasena = String.fromEnvironment('E2E_CONTRASENA');
const _imagenes = String.fromEnvironment('E2E_IMAGENES');
const _capturas = String.fromEnvironment('E2E_CAPTURAS');

/// Entrega los dos especímenes a la vez, el reverso primero (el lado lo decide la lectura), como
/// si se eligieran de archivo.
class _FuenteArchivos implements FuenteCaptura {
  @override
  bool get puedeUsarCamara => false;
  @override
  Future<Captura?> tomarFoto() async => null;
  @override
  Future<List<Captura>> elegirImagenes(int maximo) async => [
        for (final nombre in ['especimen_reverso.jpg', 'especimen_frente_rostro.jpg'].take(maximo))
          Captura(
            bytes: await File('$_imagenes${Platform.pathSeparator}$nombre').readAsBytes(),
            origen: 'galeria',
            capturadoAt: DateTime.now().toUtc(),
          ),
      ];
}

final _raiz = GlobalKey();
/// Plataforma y modo del sistema (claro u oscuro) en el nombre de cada captura.
String get _plataforma {
  final oscuro = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
  return '${Platform.isAndroid ? 'android' : 'windows'}_${oscuro ? 'oscuro' : 'claro'}';
}

/// [asentar] en false para capturar una animación en curso (no termina nunca de asentarse).
Future<void> _captura(WidgetTester tester, String nombre, {bool asentar = true}) async {
  if (_capturas.isEmpty) return;
  if (asentar) await tester.pumpAndSettle();
  final boundary = _raiz.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final imagen = await boundary.toImage();
    final png = await imagen.toByteData(format: ui.ImageByteFormat.png);
    await Directory(_capturas).create(recursive: true);
    await File('$_capturas${Platform.pathSeparator}$nombre.png').writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Espera (tiempo real) a que aparezca [f]; la app hace llamadas HTTP reales.
Future<void> _esperar(WidgetTester tester, Finder f, {int segundos = 30}) async {
  for (var i = 0; i < segundos * 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (f.evaluate().isNotEmpty) return;
  }
  await _captura(tester, 'fallo');
  fail('No apareció: $f');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('login, inicio, vista previa, paso 1, paso 2 (fiador y nota) -> enviar', (tester) async {
    expect(_contrasena, isNotEmpty, reason: 'falta --dart-define=E2E_CONTRASENA');
    // Android: el tamaño real del equipo (las capturas se comparan con las del diseño).
    if (!Platform.isAndroid) {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
    }
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('cobro_e2e_');
    final secretos = SecretStoreMemoria();
    final boveda = BovedaLocal(secretos: secretos, rutaArchivo: '${dir.path}${Platform.pathSeparator}l.db');
    final auth = ServicioAuth(
      config: buildConfig,
      api: ClienteApi(config: buildConfig),
      secretos: secretos,
      boveda: boveda,
      proveedor: const PasswordAuthProvider(),
      dispositivo: const InfoDispositivo(nombre: 'e2e-windows', plataforma: 'windows'),
    );
    await tester.pumpWidget(RepaintBoundary(
      key: _raiz,
      child: ProviderScope(
        overrides: [
          buildConfigProvider.overrideWithValue(buildConfig),
          registroModulosProvider.overrideWithValue(RegistroModulos.crear(modulosHabilitados)),
          servicioAuthProvider.overrideWithValue(auth),
          fuenteCapturaProvider.overrideWithValue(_FuenteArchivos()),
        ],
        child: const CobroApp(),
      ),
    ));
    await tester.runAsync(auth.restaurar);
    await _esperar(tester, find.byKey(const Key('login.usuario')));
    await _captura(tester, '${_plataforma}_login');
    await tester.enterText(find.byKey(const Key('login.usuario')), _usuario);
    await tester.enterText(find.byKey(const Key('login.contrasena')), _contrasena);
    await tester.tap(find.byKey(const Key('login.entrar')));
    await _esperar(tester, find.text(TextosSolicitud.menu));
    await _captura(tester, '${_plataforma}_inicio_app');

    await tester.tap(find.text(TextosSolicitud.menu));
    await _esperar(tester, find.byKey(const Key('solicitudes.nueva')));
    await tester.pumpAndSettle(); // la ruta entra deslizándose: tocar antes cae fuera de la vista
    await _captura(tester, '${_plataforma}_lista');
    await tester.tap(find.byKey(const Key('solicitudes.nueva')));

    // 8: pantalla de inicio (ruta, no modal).
    await _esperar(tester, find.byKey(const Key('inicio.galeria')));
    await _captura(tester, '${_plataforma}_08_inicio');
    await tester.tap(find.byKey(const Key('inicio.galeria')));

    // 13: vista previa con las etapas reales (se captura en curso) y luego ya procesada.
    final boton = find.byKey(const Key('vista.boton'));
    await _esperar(tester, boton);
    await tester.pump(const Duration(milliseconds: 300));
    await _captura(tester, '${_plataforma}_13_vista_previa_etapas', asentar: false);
    Finder textoBoton(String t) => find.descendant(of: boton, matching: find.text(t));
    for (var i = 0; i < 240 && textoBoton(TextosSolicitud.usarImagenes).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      for (final ver in [TextosSolicitud.verFrente, TextosSolicitud.verReverso]) {
        if (textoBoton(ver).evaluate().isNotEmpty) {
          await tester.tap(boton);
          await tester.pump(const Duration(milliseconds: 800)); // la siguiente puede seguir leyendo (spinner)
        }
      }
    }
    expect(textoBoton(TextosSolicitud.usarImagenes), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800)); // fin del enderezado
    await _captura(tester, '${_plataforma}_13_vista_previa', asentar: false);
    await tester.tap(boton);

    // 7: paso 1 (identidad).
    final paso1 = find.byKey(const Key('solicitud.etapa.1'));
    await _esperar(tester, find.descendant(of: paso1, matching: find.byKey(const Key('solicitud.nombres'))));
    // Las dos imágenes se guardan (comprimidas) y el avatar sale del rostro del frente.
    final avatar = find.descendant(of: find.byKey(const Key('solicitud.avatar')), matching: find.byType(Image));
    bool guardadas() => find.byType(CobroMiniaturaFila).evaluate().length == 2 && avatar.evaluate().isNotEmpty;
    for (var j = 0; j < 240 && !guardadas(); j++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byType(CobroMiniaturaFila), findsNWidgets(2));
    await tester.pumpAndSettle();
    final scroll1 = find.descendant(of: paso1, matching: find.byType(Scrollable)).first;
    Finder campo(String clave) => find.descendant(of: find.byKey(Key(clave)), matching: find.byType(TextField));
    Future<void> escribir(String clave, String valor, Finder scroll) async {
      await tester.scrollUntilVisible(campo(clave), 100, scrollable: scroll);
      await tester.tap(campo(clave));
      await tester.pumpAndSettle();
      await tester.enterText(campo(clave), valor);
      await tester.pumpAndSettle();
    }
    // La lectura del espécimen es irregular: se corrigen/confirman los datos. La cédula ya puede
    // tener una solicitud activa de otra corrida: se usa una nueva.
    await escribir('solicitud.nombres', 'Anna Maria', scroll1);
    await escribir('solicitud.apellidos', 'Eriksson', scroll1);
    // Sin diseño: error de identidad en el paso 1.
    await escribir('solicitud.cedula', '12', scroll1);
    FocusManager.instance.primaryFocus?.unfocus();
    await _captura(tester, '${_plataforma}_sd_error_paso1');
    await escribir('solicitud.cedula', '${Random().nextInt(900000000) + 100000000}', scroll1);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle(); // el teclado se cierra y la lista se reacomoda
    final fecha = find.byKey(const Key('solicitud.fecha'));
    await tester.scrollUntilVisible(fecha, 100, scrollable: scroll1);
    await tester.pumpAndSettle();
    await tester.tap(fecha);
    await _esperar(tester, find.byKey(const Key('hoja.listo')));
    await tester.pumpAndSettle();
    await _captura(tester, '${_plataforma}_sd_fecha');
    await tester.tap(find.byKey(const Key('hoja.listo')));
    await tester.pumpAndSettle();
    await escribir('solicitud.telefono', '88887777', scroll1);
    FocusManager.instance.primaryFocus?.unfocus();
    // Sin diseño: selector de país del teléfono (se deja el mismo país).
    await tester.tap(find.byKey(const Key('solicitud.pais')));
    await tester.pumpAndSettle();
    await _captura(tester, '${_plataforma}_sd_pais');
    await tester.tap(find.text(TextosSolicitud.paises['CR']!).last);
    await tester.pumpAndSettle();
    final continuar = find.descendant(of: find.byKey(const Key('solicitud.continuar')), matching: find.byType(FilledButton));
    for (var i = 0; i < 40 && tester.widget<FilledButton>(continuar).onPressed == null; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    if (tester.widget<FilledButton>(continuar).onPressed == null) await _captura(tester, 'fallo_paso1');
    expect(tester.widget<FilledButton>(continuar).onPressed, isNotNull);
    tester.state<ScrollableState>(scroll1).position.jumpTo(0);
    await _captura(tester, '${_plataforma}_07_paso1');
    await tester.tap(find.byKey(const Key('solicitud.continuar')));
    await tester.pumpAndSettle();

    // Paso 2: monto, método, fiador y nota.
    // Sin diseño: monto fuera de rango.
    await tester.enterText(find.byKey(const Key('solicitud.monto')), '1');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await _captura(tester, '${_plataforma}_sd_monto');
    // Tras quitar el foco, enterText solo no vuelve a enfocar el campo: se toca primero.
    await tester.tap(find.byKey(const Key('solicitud.monto')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('solicitud.monto')), '250000');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.tap(find.byKey(const Key('solicitud.metodo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transferencia').last);
    await tester.pumpAndSettle();

    // 11: modal de fiador (y, sin diseño, la búsqueda sin resultados).
    await tester.tap(find.byKey(const Key('solicitud.agregarFiador')));
    await _esperar(tester, find.byKey(const Key('fiador.buscar')));
    await tester.pumpAndSettle();
    // Sin diseño: crear fiador nuevo.
    await tester.tap(find.byKey(const Key('fiador.crear')));
    await tester.pumpAndSettle();
    await _captura(tester, '${_plataforma}_sd_crear_fiador');
    await tester.enterText(campo('fiador.buscar'), 'zzzz');
    await _esperar(tester, find.byKey(const Key('fiador.sinResultados')));
    await _captura(tester, '${_plataforma}_sd_sin_resultados');
    await tester.enterText(campo('fiador.buscar'), 'prueba');
    await _esperar(tester, find.byKey(const Key('fiador.cli-001')));
    FocusManager.instance.primaryFocus?.unfocus();
    await _captura(tester, '${_plataforma}_11_fiador');
    await tester.tap(find.byKey(const Key('fiador.cli-001')));
    await _esperar(tester, find.byKey(const Key('solicitud.fiador.0')));
    await tester.pumpAndSettle();

    // 12: modal de nota con una frase rápida de la configuración.
    await tester.tap(find.byKey(const Key('solicitud.notaFila')));
    await _esperar(tester, find.byKey(const Key('nota.listo')));
    await tester.pumpAndSettle();
    final frase = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('nota.frase.'));
    await tester.tap(frase.first);
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await _captura(tester, '${_plataforma}_12_nota');
    await tester.tap(find.byKey(const Key('nota.listo')));
    await tester.pumpAndSettle();

    // 6: paso 2 completo.
    await _captura(tester, '${_plataforma}_06_paso2');
    final enviar = find.descendant(of: find.byKey(const Key('solicitud.enviar')), matching: find.byType(FilledButton));
    for (var i = 0; i < 40 && tester.widget<FilledButton>(enviar).onPressed == null; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(tester.widget<FilledButton>(enviar).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('solicitud.enviar')));
    await _esperar(tester, find.text(TextosSolicitud.enviada));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaNuevaSolicitud), findsNothing);
    await _captura(tester, '${_plataforma}_sd_lista');

    // Sin diseño: el detalle de la solicitud recién enviada.
    final fila = find.byWidgetPredicate((w) {
      final k = w.key;
      return k is ValueKey<String> && k.value.startsWith('solicitudes.') && k.value != 'solicitudes.nueva';
    });
    if (fila.evaluate().isNotEmpty) {
      await tester.tap(fila.first);
      await tester.pumpAndSettle();
      await _captura(tester, '${_plataforma}_sd_detalle');
    }

    // Pantallas de los mocks (desde el menú de inicio).
    for (final ruta in ['/revision', '/clientes']) {
      GoRouter.of(tester.element(find.byType(Scaffold).last)).go('/');
      await tester.pumpAndSettle();
      final entrada = find.byKey(Key('menu.$ruta'));
      if (entrada.evaluate().isEmpty) continue;
      await tester.tap(entrada);
      await tester.pumpAndSettle();
      await _captura(tester, '${_plataforma}_mock${ruta.replaceAll('/', '_')}');
    }

    await tester.runAsync(() async {
      await boveda.abierta?.close();
      dir.deleteSync(recursive: true);
    });
  });
}
