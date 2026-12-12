import 'dart:io';

import 'package:path/path.dart' as p;

import 'generadores.dart';
import 'modelo.dart';
import 'plataformas.dart';
import 'validacion.dart';

export 'modelo.dart' show ErrorBuild;

/// Valida y genera el build de un cliente. Primero valida TODO (cliente y demás clientes del
/// mismo servidor); solo si no hay errores escribe archivos.
Future<String> construirCliente({
  required String raiz,
  required String rutaYaml,
  bool pubGet = true,
  bool iconos = true,
}) async {
  final ruta = p.isAbsolute(rutaYaml) ? rutaYaml : p.join(raiz, rutaYaml);
  String mostrar(String r) => p.isWithin(raiz, r) ? p.relative(r, from: raiz) : r;
  final cliente = ConfigCliente.leer(ruta, mostrar: mostrar(ruta));
  final modulos = resolverModulos(raiz, cliente);
  validarModulos(cliente, modulos);
  final ordenados = ordenTopologico(modulos);

  // Clientes del mismo servidor (para el catálogo del backend).
  final hermanos = <ConfigCliente>[cliente];
  final porCliente = <String, List<Modulo>>{cliente.slug: modulos};
  final dirClientes = Directory(p.dirname(ruta));
  for (final f in dirClientes.listSync().whereType<File>().where((f) => f.path.endsWith('.yaml'))) {
    if (p.equals(f.path, ruta)) continue;
    final otro = ConfigCliente.leer(f.path, mostrar: mostrar(f.path));
    if (otro.serverUrl != cliente.serverUrl) continue;
    final mods = resolverModulos(raiz, otro);
    validarModulos(otro, mods);
    hermanos.add(otro);
    porCliente[otro.slug] = mods;
  }

  final app = p.join(raiz, 'app');
  final pubspecApp = File(p.join(app, 'pubspec.yaml'));
  final salidas = <String, String>{
    p.join(app, 'lib', 'modules.g.dart'): generarModulosDart(cliente, ordenados),
    p.join(app, 'lib', 'build_config.g.dart'): generarBuildConfigDart(cliente),
    pubspecApp.path: actualizarPubspec(pubspecApp.readAsStringSync(), raiz, ordenados),
    p.join(raiz, 'backend', 'core', 'modules.generated.ts'): generarModulosTs(raiz, hermanos, porCliente),
    for (final e in generarBrandingPlataformas(cliente).entries) p.join(app, e.key): e.value,
  };

  // --- Escritura (todo validado) ---
  for (final e in salidas.entries) {
    File(e.key)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(e.value);
  }
  final branding = Directory(p.join(app, 'assets', 'branding'))..createSync(recursive: true);
  File(cliente.logo).copySync(p.join(branding.path, 'logo.png'));

  final pasos = <String>[];
  if (pubGet) {
    await _correr('flutter', ['pub', 'get'], app);
    pasos.add('flutter pub get');
    if (iconos) {
      await _correr('dart', ['run', 'flutter_launcher_icons', '-f', 'cobro_icons.yaml'], app);
      pasos.add('íconos (Android, iOS, Windows)');
    }
  }

  return [
    'Build de "${cliente.slug}" generado.',
    '  App: ${cliente.appName} (${cliente.packageId})',
    '  Servidor: ${cliente.serverUrl}',
    '  Módulos: ${ordenados.map((m) => '${m.paquete} (${m.id})').join(', ')}${ordenados.isEmpty ? '(ninguno)' : ''}',
    '  Backend: catálogo de ${hermanos.length} cliente(s) del mismo servidor.',
    if (pasos.isNotEmpty) '  Pasos: ${pasos.join(', ')}',
    'Siguiente: cd app && flutter run -d windows  (o -d <android>)',
  ].join('\n');
}

Future<void> _correr(String cmd, List<String> args, String dir) async {
  final r = await Process.run(cmd, args, workingDirectory: dir, runInShell: true);
  if (r.exitCode != 0) {
    throw ErrorBuild(['Falló "$cmd ${args.join(' ')}" en $dir:\n${r.stdout}\n${r.stderr}']);
  }
}
