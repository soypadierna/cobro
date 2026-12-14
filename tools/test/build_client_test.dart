import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../src/build_client/build_client.dart';
import '../src/build_client/modelo.dart';
import '../src/build_client/validacion.dart';

/// Raíz real del repo: funciona con `dart test` desde tools/ o desde la raíz (dart test tools/test).
final raizRepo = p.basename(Directory.current.path) == 'tools' ? Directory.current.parent.path : Directory.current.path;

void escribir(String ruta, String contenido) => File(ruta)
  ..parent.createSync(recursive: true)
  ..writeAsStringSync(contenido);

String moduloYaml(
  String id, {
  List<String> depends = const [],
  List<String> provides = const [],
  List<String> requires = const [],
  List<String> providesBackend = const [],
  List<String> requiresBackend = const [],
}) =>
    '''
id: $id
version: 0.1.0
entry: ${id[0].toUpperCase()}${id.substring(1)}Module
depends: [${depends.join(', ')}]
provides: { app: [${provides.join(', ')}], backend: [${providesBackend.join(', ')}] }
requires: { app: [${requires.join(', ')}], backend: [${requiresBackend.join(', ')}] }
permissions: [$id.ver]
offline: false
''';

String clienteYaml(String slug, List<String> modulos) =>
    '''
slug: $slug
app_name: Prueba $slug
server_url: https://pais.test
logo: logo.png
icon: logo.png
moneda: { codigo: COP, decimales: 0 }
modules: [${modulos.join(', ')}]
''';

void main() {
  late Directory raiz;

  setUp(() {
    raiz = Directory.systemTemp.createTempSync('cobro_build_');
    final r = raiz.path;
    escribir(p.join(r, 'modules_mock', 'uno_mock', 'module.yaml'), moduloYaml('uno', provides: ['UnoContract']));
    escribir(
      p.join(r, 'modules_mock', 'dos_mock', 'module.yaml'),
      moduloYaml('dos', depends: ['uno'], provides: ['DosContract'], requires: ['UnoContract']),
    );
    escribir(p.join(r, 'app', 'pubspec.yaml'), '''
name: app
dependencies:
  # BEGIN MODULOS (generado por tools/build_client; no editar a mano)
  viejo:
    path: ../x
  # END MODULOS
''');
    escribir(p.join(r, 'backend', 'core', 'modules.generated.ts'), '');
    File(p.join(r, 'clients', 'logo.png'))
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync([0x89, 0x50, 0x4e, 0x47]);
  });
  tearDown(() => raiz.deleteSync(recursive: true));

  Future<String> construir(String slug) =>
      construirCliente(raiz: raiz.path, rutaYaml: p.join('clients', '$slug.yaml'), pubGet: false);

  String leer(String rel) => File(p.join(raiz.path, rel)).readAsStringSync();

  test('genera modules.g.dart, build_config.g.dart, pubspec, backend y branding', () async {
    escribir(p.join(raiz.path, 'clients', 'acme.yaml'), clienteYaml('acme', ['dos_mock', 'uno_mock']));
    await construir('acme');

    final mods = leer('app/lib/modules.g.dart');
    // Orden de registro: dependencias primero.
    expect(mods.indexOf('m0.UnoModule()'), lessThan(mods.indexOf('m1.DosModule()')));
    expect(mods, contains("import 'package:uno_mock/uno_mock.dart' as m0;"));

    final cfg = leer('app/lib/build_config.g.dart');
    expect(cfg, contains("serverUrl: 'https://pais.test'"));
    expect(cfg, contains("tenantSlug: 'acme'"));
    expect(cfg, contains("appName: 'Prueba acme'"));

    final pub = leer('app/pubspec.yaml');
    expect(pub, isNot(contains('viejo')));
    expect(pub, contains('  uno_mock:\n    path: ../modules_mock/uno_mock'));

    final ts = leer('backend/core/modules.generated.ts');
    expect(ts, contains('permisos: ["uno.ver"]'));

    expect(leer('app/android/cobro_build.properties'), contains('applicationId=com.cobro.acme'));
    expect(leer('app/windows/runner/cobro_build.h'), contains('COBRO_APP_NAME_W L"Prueba acme"'));
    expect(leer('app/ios/Flutter/CobroBuild.xcconfig'), contains('PRODUCT_BUNDLE_IDENTIFIER=com.cobro.acme'));
    expect(File(p.join(raiz.path, 'app', 'assets', 'branding', 'logo.png')).existsSync(), isTrue);
  });

  test('falla con mensaje claro si falta una dependencia, y no escribe nada', () async {
    escribir(p.join(raiz.path, 'clients', 'acme.yaml'), clienteYaml('acme', ['dos_mock']));
    await expectLater(
      construir('acme'),
      throwsA(
        isA<ErrorBuild>().having(
          (e) => e.toString(),
          'mensaje',
          allOf(contains('"dos_mock" (id: dos) depende de "uno"'), contains('requiere UnoContract')),
        ),
      ),
    );
    expect(File(p.join(raiz.path, 'app', 'lib', 'modules.g.dart')).existsSync(), isFalse);
    expect(leer('app/pubspec.yaml'), contains('viejo'));
  });

  test('falla si un módulo aprobado no existe en disco', () async {
    escribir(p.join(raiz.path, 'clients', 'acme.yaml'), clienteYaml('acme', ['fantasma']));
    await expectLater(
      construir('acme'),
      throwsA(isA<ErrorBuild>().having((e) => e.toString(), 'm', contains('"fantasma", pero no existe'))),
    );
  });

  test('valida slug, server_url y theme_overrides', () async {
    escribir(p.join(raiz.path, 'clients', 'acme.yaml'), '''
slug: acme
app_name: X
server_url: http://servidor.publico
logo: logo.png
icon: logo.png
theme_overrides:
  rosado: "#FFF"
modules: []
''');
    await expectLater(
      construir('acme'),
      throwsA(
        isA<ErrorBuild>().having(
          (e) => e.toString(),
          'mensaje',
          allOf(contains('https://'), contains('rosado'), contains('#RRGGBB')),
        ),
      ),
    );
  });

  test('el backend recibe la unión de los clientes del mismo servidor', () async {
    escribir(p.join(raiz.path, 'clients', 'acme.yaml'), clienteYaml('acme', ['uno_mock']));
    escribir(p.join(raiz.path, 'clients', 'beta.yaml'), clienteYaml('beta', ['uno_mock', 'dos_mock']));
    escribir(
      p.join(raiz.path, 'clients', 'otro.yaml'),
      clienteYaml('otro', ['uno_mock']).replaceFirst('https://pais.test', 'https://otro-pais.test'),
    );
    await construir('acme');
    final ts = leer('backend/core/modules.generated.ts');
    // acme solo aprueba uno_mock, pero beta (mismo servidor) aprueba dos_mock: el catálogo trae ambos.
    expect(ts, contains('id: "uno"'));
    expect(ts, contains('id: "dos"'));
  });

  test('moneda y config por módulo: van al build y se validan', () async {
    escribir(
      p.join(raiz.path, 'clients', 'acme.yaml'),
      '${clienteYaml('acme', ['uno_mock']).replaceFirst('COP, decimales: 0', 'CRC, decimales: 2')}modulos:\n  uno:\n    config: { limite: 3 }\n',
    );
    await construir('acme');
    expect(leer('app/lib/build_config.g.dart'), contains("moneda: Moneda(codigo: 'CRC', decimales: 2)"));

    escribir(p.join(raiz.path, 'clients', 'acme.yaml'), clienteYaml('acme', ['uno_mock']).replaceFirst('COP', 'cop'));
    await expectLater(
      construir('acme'),
      throwsA(isA<ErrorBuild>().having((e) => e.toString(), 'm', contains('moneda.codigo'))),
    );
    escribir(
      p.join(raiz.path, 'clients', 'acme.yaml'),
      '${clienteYaml('acme', ['uno_mock'])}modulos:\n  otro:\n    config: {}\n',
    );
    await expectLater(
      construir('acme'),
      throwsA(isA<ErrorBuild>().having((e) => e.toString(), 'm', contains('modulos.otro.config'))),
    );
  });

  test('valida los contratos de backend igual que los de app', () async {
    escribir(
      p.join(raiz.path, 'modules_mock', 'tres_mock', 'module.yaml'),
      moduloYaml('tres', requiresBackend: ['UnoBackendContract']),
    );
    escribir(p.join(raiz.path, 'modules_mock', 'tres_mock', 'backend', 'index.ts'), 'export {};\n');
    escribir(
      p.join(raiz.path, 'modules_mock', 'cuatro_mock', 'module.yaml'),
      moduloYaml('cuatro', providesBackend: ['CuatroBackendContract']),
    );
    escribir(p.join(raiz.path, 'clients', 'acme.yaml'), clienteYaml('acme', ['tres_mock', 'cuatro_mock']));
    await expectLater(
      construir('acme'),
      throwsA(
        isA<ErrorBuild>().having(
          (e) => e.toString(),
          'm',
          allOf(
            contains('requiere UnoBackendContract (backend)'),
            contains('"cuatro_mock" declara contratos de backend pero no tiene backend'),
          ),
        ),
      ),
    );

    // Con proveedor, el catálogo del backend importa el backend del módulo.
    escribir(
      p.join(raiz.path, 'modules_mock', 'cuatro_mock', 'module.yaml'),
      moduloYaml('cuatro', providesBackend: ['UnoBackendContract']),
    );
    escribir(p.join(raiz.path, 'modules_mock', 'cuatro_mock', 'backend', 'index.ts'), 'export {};\n');
    await construir('acme');
    final ts = leer('backend/core/modules.generated.ts');
    expect(ts, contains("import * as m_cuatro from '../../modules_mock/cuatro_mock/backend/index.js';"));
    expect(ts, contains('requiereBackend: ["UnoBackendContract"]'));
  });

  group('repo real', () {
    // Solo valida (no escribe): ConfigCliente.leer + resolverModulos + validarModulos.
    void validar(String yaml) {
      final tmp = Directory.systemTemp.createTempSync('cobro_demo_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final assets = p.join(raizRepo, 'clients', 'assets').replaceAll(r'\', '/');
      final ruta = p.join(tmp.path, 'demo.yaml');
      File(ruta).writeAsStringSync(
        yaml.replaceAll('logo: assets/', 'logo: $assets/').replaceAll('icon: assets/', 'icon: $assets/'),
      );
      final c = ConfigCliente.leer(ruta, mostrar: 'demo.yaml');
      validarModulos(c, resolverModulos(raizRepo, c));
    }

    final original = File(p.join(raizRepo, 'clients', 'demo.yaml')).readAsStringSync();

    test('demo.yaml real es válido', () => validar(original));

    test('demo.yaml sin clientes_mock falla con mensajes claros (app y backend)', () {
      final sinClientes = original.replaceAll(RegExp(r'^\s*- clientes_mock\s*\n', multiLine: true), '');
      expect(sinClientes, isNot(contains('clientes_mock')));
      expect(
        () => validar(sinClientes),
        throwsA(
          isA<ErrorBuild>().having(
            (e) => e.toString(),
            'mensaje',
            allOf(
              contains('solicitud'),
              contains('depende de "clientes"'),
              contains('ClientesContract'),
              contains('ClientesBackendContract'),
            ),
          ),
        ),
      );
    });

    test('demo.yaml sin revision_mock sigue siendo válido (nadie lo requiere)', () {
      final sinRevision = original.replaceAll(RegExp(r'^\s*- revision_mock\s*\n', multiLine: true), '');
      expect(sinRevision, isNot(contains('- revision_mock')));
      validar(sinRevision);
    });
  });
}
