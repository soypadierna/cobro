import 'dart:convert';
import 'dart:io';

import 'package:cobro_app/app.dart';
import 'package:cobro_app/build_config.g.dart';
import 'package:cobro_app/modules.g.dart';
import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Response _json(Object o, [int s = 200]) =>
    http.Response(jsonEncode(o), s, headers: {'content-type': 'application/json'});

void main() {
  late Directory dir;
  late ServicioAuth auth;
  late SecretStoreMemoria secretos;
  var revocado = false;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('cobro_app_');
    secretos = SecretStoreMemoria();
    revocado = false;
    final cliente = MockClient((req) async {
      switch ('${req.method} ${req.url.path}') {
        case 'POST /auth/login':
          final b = jsonDecode(req.body) as Map<String, dynamic>;
          if ((b['credenciales'] as Map)['contrasena'] != 'clave-correcta') {
            return _json({'codigo': 'credenciales_invalidas'}, 401);
          }
          return _json({'access_token': 'a', 'refresh_token': 'r', 'expires_in': 900});
        case 'GET /me':
          if (revocado) return _json({'codigo': 'dispositivo_revocado'}, 401);
          return _json({
            'usuario': {'id': 'u1', 'usuario': 'jefe', 'nombre': 'Jefa Demo', 'rol': 'jefe'},
            'tenant': 'demo',
            'dispositivo_id': 'd1',
            'permisos': ['clientes.ver', 'revision.ver', 'revision.decidir', 'solicitud.crear', 'solicitud.ver_propias', 'solicitud.ver_todas'],
            'modulos': ['clientes', 'revision', 'solicitud'],
          });
      }
      return _json({'codigo': 'no_encontrado'}, 404);
    });
    auth = ServicioAuth(
      config: buildConfig,
      api: ClienteApi(config: buildConfig, http: cliente),
      secretos: secretos,
      boveda: BovedaLocal(secretos: secretos, rutaArchivo: '${dir.path}${Platform.pathSeparator}l.db'),
      proveedor: const PasswordAuthProvider(),
      dispositivo: const InfoDispositivo(nombre: 'prueba', plataforma: 'test'),
    );
  });
  tearDown(() async {
    await auth.boveda.abierta?.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> montar(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          buildConfigProvider.overrideWithValue(buildConfig),
          registroModulosProvider.overrideWithValue(RegistroModulos.crear(modulosHabilitados)),
          servicioAuthProvider.overrideWithValue(auth),
        ],
        child: const CobroApp(),
      ),
    );
    await tester.runAsync(auth.restaurar);
    await tester.pumpAndSettle();
  }

  Future<void> entrar(WidgetTester tester, String clave) async {
    await tester.enterText(find.byKey(const Key('login.usuario')), 'jefe');
    await tester.enterText(find.byKey(const Key('login.contrasena')), clave);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('login.entrar')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
  }

  testWidgets('login y menú con los módulos del build', (tester) async {
    await montar(tester);
    expect(find.text(buildConfig.appName), findsOneWidget);

    await entrar(tester, 'clave-incorrecta');
    expect(find.text(TextosCore.credencialesInvalidas), findsOneWidget);

    await entrar(tester, 'clave-correcta');
    expect(find.text(TextosCore.bienvenida('Jefa Demo')), findsOneWidget);
    for (final m in modulosHabilitados) {
      for (final e in m.menuEntries()) {
        expect(find.text(e.titulo), findsOneWidget);
      }
    }
  });

  testWidgets('el menú navega a la pantalla del módulo', (tester) async {
    await montar(tester);
    await entrar(tester, 'clave-correcta');
    final entrada = modulosHabilitados.first.menuEntries().first;
    await tester.tap(find.byKey(Key('menu.${entrada.ruta}')));
    await tester.pumpAndSettle();
    expect(find.byTooltip(TextosCore.volver), findsOneWidget);
  });

  testWidgets('dispositivo revocado vuelve al login y borra la clave local', (tester) async {
    await montar(tester);
    await entrar(tester, 'clave-correcta');
    expect(secretos.valores.containsKey(ClavesSecretas.claveBaseLocal), isTrue);
    revocado = true;
    await tester.runAsync(() async {
      try {
        await auth.api.get('/me');
      } on ErrorApi {
        // esperado
      }
    });
    await tester.pumpAndSettle();
    expect(find.text(TextosCore.dispositivoRevocado), findsOneWidget);
    expect(secretos.valores.containsKey(ClavesSecretas.claveBaseLocal), isFalse);
  });
}
