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
final _plataforma = Platform.isAndroid ? 'android' : 'windows';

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

  testWidgets('login, menú, elegir imagen -> lectura (servidor o ML Kit) -> enviar', (tester) async {
    expect(_contrasena, isNotEmpty, reason: 'falta --dart-define=E2E_CONTRASENA');
    // Vista alta para que las capturas muestren la pantalla completa (como las de referencia).
    if (Platform.isAndroid) {
      final ancho = tester.view.physicalSize.width;
      tester.view.physicalSize = Size(ancho, ancho * 3.0);
    } else {
      tester.view.physicalSize = const Size(1280, 1400);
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
    await _captura(tester, '${_plataforma}_inicio');

    await tester.tap(find.text(TextosSolicitud.menu));
    await _esperar(tester, find.byTooltip(TextosSolicitud.nueva));
    await tester.pumpAndSettle(); // la ruta entra deslizándose: tocar antes cae fuera de la vista
    await tester.tap(find.byTooltip(TextosSolicitud.nueva));
    await _esperar(tester, find.byTooltip(TextosSolicitud.agregarDocumento));
    await _captura(tester, '${_plataforma}_sin_imagenes');

    // La pantalla es una hoja: la lista de solicitudes sigue debajo, con su propio Scrollable.
    final scroll = find.descendant(of: find.byType(PantallaNuevaSolicitud), matching: find.byType(Scrollable)).first;
    // Galería: las dos imágenes a la vez, una sola vista previa con las dos fotos preparadas.
    await tester.tap(find.byTooltip(TextosSolicitud.agregarDocumento).first);
    await _esperar(tester, find.text(TextosSolicitud.elegirImagen));
    await tester.tap(find.text(TextosSolicitud.elegirImagen).last);
    await _esperar(tester, find.byKey(const Key('vista.usar')));
    expect(find.byKey(const Key('vista.imagen.1')), findsOneWidget);
    await _captura(tester, '${_plataforma}_vista_previa');
    await tester.tap(find.byKey(const Key('vista.usar')));
    // Análisis en curso: marco animado sobre la miniatura y el paso real.
    final analisis = find.byKey(const Key('solicitud.analisis'));
    await _esperar(tester, analisis);
    if (tester.widget<CobroAnalisisDocumento>(analisis).resultado == null) {
      await tester.pump(const Duration(milliseconds: 600)); // la línea a media imagen
      await _captura(tester, '${_plataforma}_analisis', asentar: false);
    }
    // Lectura, compresión y guardado de las dos (el "+" desaparece con el documento completo).
    bool listo() =>
        find.byType(CobroMiniaturaCarga).evaluate().length == 2 &&
        find.byTooltip(TextosSolicitud.agregarDocumento).evaluate().isEmpty &&
        analisis.evaluate().isNotEmpty &&
        tester.widget<CobroAnalisisDocumento>(analisis).resultado != null;
    for (var j = 0; j < 240 && !listo(); j++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byType(CobroMiniaturaCarga), findsNWidgets(2));
    // Cada una a su lado por el contenido (el reverso tiene MRZ).
    expect(find.text('Frente'), findsOneWidget);
    expect(find.text('Reverso'), findsOneWidget);
    await _esperar(tester, find.byKey(const Key('solicitud.datos')));
    await _captura(tester, '${_plataforma}_leido');
    // Documento completo (cédula: frente y reverso): ya no hay botón "+".
    expect(find.byTooltip(TextosSolicitud.agregarDocumento), findsNothing);
    // Tocar una miniatura muestra la imagen.
    await tester.tap(find.ancestor(of: find.text('Frente'), matching: find.byType(CobroMiniaturaCarga)));
    await _esperar(tester, find.byType(InteractiveViewer));
    await _captura(tester, '${_plataforma}_visor');
    await tester.tap(find.byTooltip(TextosCore.cerrar).last);
    await tester.pumpAndSettle();
    // El avatar es el rostro que el servidor detectó en el frente (OpenCV).
    await _esperar(tester, find.descendant(of: find.byKey(const Key('solicitud.datos')), matching: find.byType(Image)));

    // Estado 2: imágenes cargadas, datos plegados.
    if (find.byTooltip(TextosSolicitud.plegarDatos).evaluate().isNotEmpty) {
      await tester.tap(find.byTooltip(TextosSolicitud.plegarDatos));
      await tester.pumpAndSettle();
    }
    await _captura(tester, '${_plataforma}_cargado');
    await tester.tap(find.byTooltip(TextosSolicitud.desplegarDatos));
    await tester.pumpAndSettle();

    // Tesseract lee la MRZ de forma irregular: se corrigen/confirman los datos. La cédula del
    // espécimen ya puede tener una solicitud activa de otra corrida: se usa una nueva.
    Finder campo(String clave) => find.descendant(of: find.byKey(Key(clave)), matching: find.byType(TextField));
    Future<void> escribir(String clave, String valor) async {
      await tester.scrollUntilVisible(campo(clave), 150, scrollable: scroll);
      await tester.enterText(campo(clave), valor);
      await tester.pumpAndSettle();
    }
    await escribir('solicitud.nombres', 'ANNA MARIA');
    await escribir('solicitud.apellidos', 'ERIKSSON');
    await escribir('solicitud.cedula', '${Random().nextInt(900000000) + 100000000}');
    FocusManager.instance.primaryFocus?.unfocus();
    // Fecha: si falta o es dudosa, abrir el selector y aceptar la confirma.
    final fecha = find.byKey(const Key('solicitud.fecha'));
    await tester.scrollUntilVisible(fecha, 150, scrollable: scroll);
    await tester.tap(fecha);
    await tester.pumpAndSettle();
    await _esperar(tester, find.byKey(const Key('hoja.listo')));
    await _captura(tester, '${_plataforma}_fecha');
    await tester.tap(find.byKey(const Key('hoja.listo')));
    await tester.pump(const Duration(milliseconds: 600)); // verificación de cliente y solicitud activa
    await _esperar(tester, find.text(TextosSolicitud.pasoDe(1, 2)));

    // Paso 1 de 2 listo: identidad validada, "Continuar" habilitado.
    final continuar = find.descendant(of: find.byKey(const Key('solicitud.continuar')), matching: find.byType(FilledButton));
    for (var i = 0; i < 40 && tester.widget<FilledButton>(continuar).onPressed == null; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(tester.widget<FilledButton>(continuar).onPressed, isNotNull);
    expect(find.text(TextosSolicitud.numeroIdentificacion('cedula')), findsOneWidget);
    tester.state<ScrollableState>(scroll).position.jumpTo(0);
    await _captura(tester, '${_plataforma}_paso1');
    await tester.tap(find.byKey(const Key('solicitud.continuar')));
    await _esperar(tester, find.text(TextosSolicitud.pasoDe(2, 2)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('solicitud.resumen')), findsOneWidget);

    await escribir('solicitud.telefono', '88887777');
    await tester.scrollUntilVisible(find.byKey(const Key('solicitud.monto')), 150, scrollable: scroll);
    await tester.enterText(find.byKey(const Key('solicitud.monto')), '250000');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('solicitud.metodo')), 150, scrollable: scroll);
    // metodo_por_defecto del cliente: viene elegido; se cambia para probar el selector.
    expect(find.descendant(of: find.byKey(const Key('solicitud.metodo')), matching: find.text('Efectivo')), findsOneWidget);
    await tester.tap(find.byKey(const Key('solicitud.metodo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transferencia').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('solicitud.consentimiento')), 150, scrollable: scroll);
    await tester.tap(find.byKey(const Key('solicitud.consentimiento')));
    await tester.pump(const Duration(milliseconds: 600)); // verificación de "ya es cliente"
    await tester.pumpAndSettle();
    // Paso 2 de 2: encabezado con la identidad, crédito completo, listo para enviar.
    tester.state<ScrollableState>(scroll).position.jumpTo(0);
    await _captura(tester, '${_plataforma}_paso2');

    final enviar = find.descendant(of: find.byKey(const Key('solicitud.enviar')), matching: find.byType(FilledButton));
    expect(tester.widget<FilledButton>(enviar).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('solicitud.enviar')));
    // La hoja se cierra (la lista de debajo también dice "Enviada": se espera el aviso).
    await _esperar(tester, find.text(TextosSolicitud.enviada));
    await tester.pumpAndSettle();
    expect(find.byType(PantallaNuevaSolicitud), findsNothing);
    await _captura(tester, '${_plataforma}_enviada');

    await tester.runAsync(() async {
      await boveda.abierta?.close();
      dir.deleteSync(recursive: true);
    });
  });
}
