import 'dart:convert';
import 'dart:io';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'soporte.dart';

void main() {
  late Directory dir;
  late ServidorFalso srv;
  late SecretStoreMemoria secretos;
  late BovedaLocal boveda;
  late ServicioAuth auth;
  var refreshes = 0;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('cobro_auth_');
    srv = ServidorFalso();
    secretos = SecretStoreMemoria();
    boveda = BovedaLocal(secretos: secretos, rutaArchivo: '${dir.path}${Platform.pathSeparator}local.db');
    refreshes = 0;
    srv.en('POST /auth/login', (req) {
      final b = jsonDecode(req.body) as Map<String, dynamic>;
      final cred = b['credenciales'] as Map<String, dynamic>;
      if (cred['contrasena'] != 'buena') return json({'codigo': 'credenciales_invalidas'}, 401);
      expect(b['tenant'], 'demo');
      expect(b['metodo'], 'password');
      return json({'access_token': 'a0', 'refresh_token': 'r0', 'expires_in': 900});
    });
    srv.en('POST /auth/refresh', (req) {
      refreshes++;
      return json({'access_token': 'a$refreshes', 'refresh_token': 'r$refreshes', 'expires_in': 900});
    });
    srv.en('GET /me', (req) {
      if (req.headers['authorization'] == 'Bearer a0' || req.headers['authorization'] == 'Bearer a1') {
        return json(meJson());
      }
      return json({'codigo': 'token_invalido'}, 401);
    });
    auth = ServicioAuth(
      config: configPrueba,
      api: ClienteApi(config: configPrueba, http: srv.cliente),
      secretos: secretos,
      boveda: boveda,
      proveedor: const PasswordAuthProvider(),
      dispositivo: const InfoDispositivo(nombre: 'equipo', plataforma: 'test'),
    );
  });
  tearDown(() async {
    await boveda.abierta?.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('login guarda solo el refresh token y abre la sesión', () async {
    await auth.iniciarSesion({'usuario': 'jefe', 'contrasena': 'buena'});
    expect(auth.estado.value, isA<ConSesion>());
    expect(auth.sesion!.tiene('usuarios.ver'), isTrue);
    expect(secretos.valores[ClavesSecretas.refreshToken], 'r0');
    expect(secretos.valores.values, isNot(contains('a0')));
    expect(boveda.abierta, isNotNull);
    // Nada sensible en la URL.
    expect(srv.recibidas.every((r) => r.url.query.isEmpty), isTrue);
  });

  test('config de módulos: se vuelve a leer después del sync; sin conexión queda la anterior', () async {
    await auth.iniciarSesion({'usuario': 'jefe', 'contrasena': 'buena'});
    expect(auth.sesion!.configDe('solicitud'), isEmpty);
    Map<String, Object?> declarada(String metodo) => {
      'modulos': [
        {
          'id': 'solicitud',
          'version': 2,
          'campos': [
            {'clave': 'metodo_por_defecto', 'valor': metodo},
            {'clave': 'sin_valor', 'valor': null},
          ],
        },
      ],
    };
    srv.en('GET /config/modulos', (_) => json(declarada('Efectivo')));
    final antes = auth.sesion;
    await auth.actualizarConfig();
    expect(auth.sesion!.configDe('solicitud'), {'metodo_por_defecto': 'Efectivo'});
    expect(auth.sesion!.usuarioId, antes!.usuarioId);
    // Sin cambios: la misma sesión (no reconstruye lo que depende de ella).
    final igual = auth.sesion;
    await auth.actualizarConfig();
    expect(identical(auth.sesion, igual), isTrue);
    // Error del servidor: queda la que había.
    srv.en('GET /config/modulos', (_) => json({'codigo': 'error_interno'}, 500));
    await auth.actualizarConfig();
    expect(auth.sesion!.configDe('solicitud'), {'metodo_por_defecto': 'Efectivo'});
  });

  test('credenciales inválidas lanzan ErrorApi', () async {
    await expectLater(
      auth.iniciarSesion({'usuario': 'jefe', 'contrasena': 'mala'}),
      throwsA(isA<ErrorApi>().having((e) => e.codigo, 'codigo', 'credenciales_invalidas')),
    );
  });

  test('ante 401 renueva el token una vez y reintenta', () async {
    await auth.iniciarSesion({'usuario': 'jefe', 'contrasena': 'buena'});
    srv.en('GET /usuarios', (req) => req.headers['authorization'] == 'Bearer a1'
        ? json({'usuarios': <Object>[]})
        : json({'codigo': 'token_invalido'}, 401));
    final r = await auth.api.get('/usuarios');
    expect(r['usuarios'], isEmpty);
    expect(refreshes, 1);
    expect(secretos.valores[ClavesSecretas.refreshToken], 'r1');
  });

  test('restaurar recupera la sesión con el refresh guardado', () async {
    secretos.valores[ClavesSecretas.refreshToken] = 'r0';
    await auth.restaurar();
    expect(auth.estado.value, isA<ConSesion>());
    // Sin la base abierta, MotorSync (y los módulos offline) no existen tras reabrir la app.
    expect(boveda.abierta, isNotNull);
  });

  test('dispositivo revocado: borra la clave de la base local, el archivo y los tokens', () async {
    await auth.iniciarSesion({'usuario': 'jefe', 'contrasena': 'buena'});
    final ruta = boveda.rutaArchivo;
    await boveda.abierta!.guardarAjuste('x', 'y');
    final idAnterior = secretos.valores[ClavesSecretas.dispositivoId];
    srv.en('GET /usuarios', (req) => json({'codigo': 'dispositivo_revocado'}, 401));

    await expectLater(auth.api.get('/usuarios'), throwsA(isA<ErrorApi>()));

    expect(secretos.valores.containsKey(ClavesSecretas.claveBaseLocal), isFalse);
    expect(secretos.valores.containsKey(ClavesSecretas.refreshToken), isFalse);
    expect(File(ruta).existsSync(), isFalse);
    expect((auth.estado.value as SinSesion).motivo, 'dispositivo_revocado');
    expect(await auth.dispositivoId(), isNot(idAnterior));
  });

  test('refresh con dispositivo revocado también borra todo', () async {
    await auth.iniciarSesion({'usuario': 'jefe', 'contrasena': 'buena'});
    srv.en('POST /auth/refresh', (req) => json({'codigo': 'dispositivo_revocado'}, 401));
    expect(await auth.renovar(), isFalse);
    expect(secretos.valores.containsKey(ClavesSecretas.claveBaseLocal), isFalse);
    expect(auth.estado.value, isA<SinSesion>());
  });

  test('refresh inválido cierra la sesión sin borrar la base', () async {
    await auth.iniciarSesion({'usuario': 'jefe', 'contrasena': 'buena'});
    srv.en('POST /auth/refresh', (req) => json({'codigo': 'token_invalido'}, 401));
    expect(await auth.renovar(), isFalse);
    expect((auth.estado.value as SinSesion).motivo, 'sesion_expirada');
    expect(secretos.valores.containsKey(ClavesSecretas.claveBaseLocal), isTrue);
  });

  test('cerrar sesión borra el refresh token', () async {
    await auth.iniciarSesion({'usuario': 'jefe', 'contrasena': 'buena'});
    srv.en('POST /auth/logout', (req) => json({'ok': true}));
    await auth.cerrarSesion();
    expect(secretos.valores.containsKey(ClavesSecretas.refreshToken), isFalse);
    expect(auth.estado.value, isA<SinSesion>());
  });
}
