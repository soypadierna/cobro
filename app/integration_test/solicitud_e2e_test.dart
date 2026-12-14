// Prueba e2e de escritorio contra la API local (solo desarrollo, build "demo" con el módulo
// solicitud). La imagen se inyecta desde un archivo (sin el diálogo nativo); la lectura es la
// real del servidor (POST /m/solicitud/ocr -> servicio ocr). Ejemplo:
//   flutter test integration_test/solicitud_e2e_test.dart -d windows \
//     --dart-define=E2E_USUARIO=e2e --dart-define=E2E_CONTRASENA=... \
//     --dart-define=E2E_IMAGENES=<carpeta con especimen_frente.jpg y especimen_reverso.jpg> \
//     --dart-define=E2E_CAPTURAS=<carpeta donde guardar las capturas>
import 'dart:io';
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

/// Entrega los especímenes en orden (frente, reverso) como si se eligieran de archivo.
class _FuenteArchivos implements FuenteCaptura {
  var _i = 0;
  @override
  bool get puedeUsarCamara => false;
  @override
  Future<Captura?> tomarFoto() async => null;
  @override
  Future<Captura?> elegirImagen() async {
    final nombre = ['especimen_frente.jpg', 'especimen_reverso.jpg'][_i++ % 2];
    final bytes = await File('$_imagenes${Platform.pathSeparator}$nombre').readAsBytes();
    return Captura(bytes: bytes, origen: 'galeria', capturadoAt: DateTime.now().toUtc());
  }
}

final _raiz = GlobalKey();

Future<void> _captura(WidgetTester tester, String nombre) async {
  if (_capturas.isEmpty) return;
  await tester.pumpAndSettle();
  final boundary = _raiz.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final imagen = await boundary.toImage();
    final png = await imagen.toByteData(format: ui.ImageByteFormat.png);
    await File('$_capturas${Platform.pathSeparator}$nombre.png').writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Espera (tiempo real) a que aparezca [f]; la app hace llamadas HTTP reales.
Future<void> _esperar(WidgetTester tester, Finder f, {int segundos = 30}) async {
  for (var i = 0; i < segundos * 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (f.evaluate().isNotEmpty) return;
  }
  fail('No apareció: $f');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Windows: login, menú, elegir imagen -> OCR del servidor -> enviar', (tester) async {
    expect(_contrasena, isNotEmpty, reason: 'falta --dart-define=E2E_CONTRASENA');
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
    await _captura(tester, 'windows_login');

    await tester.enterText(find.byKey(const Key('login.usuario')), _usuario);
    await tester.enterText(find.byKey(const Key('login.contrasena')), _contrasena);
    await tester.tap(find.byKey(const Key('login.entrar')));
    await _esperar(tester, find.text(TextosSolicitud.menu));
    await _captura(tester, 'windows_inicio');

    await tester.tap(find.text(TextosSolicitud.menu));
    await _esperar(tester, find.byTooltip(TextosSolicitud.nueva));
    await tester.tap(find.byTooltip(TextosSolicitud.nueva));
    await _esperar(tester, find.byTooltip(TextosSolicitud.agregarDocumento));

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip(TextosSolicitud.agregarDocumento));
      await _esperar(tester, find.text(TextosSolicitud.elegirImagen));
      await tester.tap(find.text(TextosSolicitud.elegirImagen).last);
      await _esperar(tester, find.byKey(const Key('solicitud.cedula')));
      // Compresión en isolate + OCR del servidor.
      for (var j = 0; j < 40 && find.byType(LinearProgressIndicator).evaluate().isNotEmpty; j++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
    }
    await _esperar(tester, find.text(TextosSolicitud.documentosCompletos));
    // Lectura del servidor (Tesseract): la cédula sale del OCR + regex, marcada para revisión.
    await _esperar(tester, find.text('1234567890'));
    expect(find.text(TextosSolicitud.datoDudoso), findsWidgets);
    await _captura(tester, 'windows_nueva_solicitud');

    // Tesseract lee la MRZ de forma irregular: o los dígitos de control la descartan (campos
    // vacíos) o los nombres llegan mal leídos y marcados como dudosos. Se completan o corrigen.
    Future<void> completar(String clave, String valor) async {
      final campo = find.byKey(Key(clave));
      await tester.scrollUntilVisible(campo, 150, scrollable: find.byType(Scrollable).first);
      final actual = tester.widget<EditableText>(find.descendant(of: campo, matching: find.byType(EditableText)));
      // Si llegó algo distinto (p. ej. "MARTA"), viene marcado para revisión: el usuario lo corrige.
      if (actual.controller.text != valor) await tester.enterText(campo, valor);
    }
    await completar('solicitud.nombres', 'ANNA MARIA');
    await completar('solicitud.apellidos', 'ERIKSSON');
    await completar('solicitud.fecha', '12/08/1974');
    await tester.scrollUntilVisible(find.byKey(const Key('solicitud.confirmo')), 150, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('solicitud.confirmo')));
    await tester.scrollUntilVisible(find.byKey(const Key('solicitud.monto')), 150, scrollable: find.byType(Scrollable).first);
    await tester.enterText(find.byKey(const Key('solicitud.monto')), '250000');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('solicitud.metodo')), 150, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('solicitud.metodo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transferencia').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('solicitud.consentimiento')), 150, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('solicitud.consentimiento')));
    await tester.pumpAndSettle();
    await _captura(tester, 'windows_nueva_solicitud_lista');

    await tester.tap(find.byKey(const Key('solicitud.enviar')));
    await _esperar(tester, find.textContaining('Enviada'));
    await _captura(tester, 'windows_enviada');

    await tester.runAsync(() async {
      await boveda.abierta?.close();
      dir.deleteSync(recursive: true);
    });
  });
}
