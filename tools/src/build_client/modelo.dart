import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// Error de build con mensaje para humanos. El build tool termina con código 1.
class ErrorBuild implements Exception {
  ErrorBuild(this.problemas);
  final List<String> problemas;

  @override
  String toString() => [
        'ERROR: el build no se generó.',
        for (final pr in problemas) '  - $pr',
      ].join('\n');
}

final _slugRe = RegExp(r'^[a-z][a-z0-9]{1,30}$');
final _packageRe = RegExp(r'^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*){2,}$');
final _colorRe = RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');
const _clavesColor = {
  'primario', 'sobrePrimario', 'secundario', 'fondo', 'superficie', 'texto',
  'textoSecundario', 'borde', 'error', 'exito', 'advertencia',
};

/// `clients/<slug>.yaml`
class ConfigCliente {
  ConfigCliente({
    required this.archivo,
    required this.slug,
    required this.appName,
    required this.packageId,
    required this.serverUrl,
    required this.logo,
    required this.icon,
    required this.themeOverrides,
    required this.modulos,
  });

  final String archivo;
  final String slug;
  final String appName;
  final String packageId;
  final String serverUrl;

  /// Rutas absolutas.
  final String logo;
  final String icon;
  final Map<String, String> themeOverrides;

  /// Nombres de paquete de los módulos aprobados (ej. clientes_mock).
  final List<String> modulos;

  static ConfigCliente leer(String rutaArchivo, {String? mostrar}) {
    final f = File(rutaArchivo);
    final ruta = (mostrar ?? rutaArchivo).replaceAll(r'\', '/');
    if (!f.existsSync()) throw ErrorBuild(['No existe $ruta']);
    final dir = p.dirname(f.absolute.path);
    final problemas = <String>[];
    final Object? doc;
    try {
      doc = loadYaml(f.readAsStringSync());
    } on YamlException catch (e) {
      throw ErrorBuild(['$ruta no es YAML válido: ${e.message}']);
    }
    final YamlMap y = doc is YamlMap ? doc : throw ErrorBuild(['$ruta: se esperaba un mapa']);

    String texto(String k, {String? defecto}) {
      final v = y[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
      if (defecto != null) return defecto;
      problemas.add('$ruta: falta "$k"');
      return '';
    }

    final slug = texto('slug');
    if (slug.isNotEmpty && !_slugRe.hasMatch(slug)) {
      problemas.add('$ruta: slug "$slug" inválido (minúsculas y dígitos, empieza con letra)');
    }
    final esperado = p.basenameWithoutExtension(rutaArchivo);
    if (slug.isNotEmpty && slug != esperado) problemas.add('$ruta: el slug debe coincidir con el nombre del archivo ($esperado)');

    final packageId = texto('package_id', defecto: 'com.cobro.$slug');
    if (!_packageRe.hasMatch(packageId)) problemas.add('$ruta: package_id "$packageId" inválido');

    final serverUrl = texto('server_url');
    final uri = Uri.tryParse(serverUrl);
    final local = {'localhost', '127.0.0.1', '10.0.2.2'};
    if (uri == null || !(uri.scheme == 'https' || (uri.scheme == 'http' && local.contains(uri.host)))) {
      problemas.add('$ruta: server_url debe ser https:// (http solo para localhost en desarrollo)');
    }

    String archivo(String k) {
      final v = texto(k);
      if (v.isEmpty) return '';
      final abs = p.normalize(p.join(dir, v));
      if (!File(abs).existsSync()) problemas.add('$ruta: "$k" apunta a un archivo inexistente ($v)');
      if (p.extension(abs).toLowerCase() != '.png') problemas.add('$ruta: "$k" debe ser PNG');
      return abs;
    }

    final logo = archivo('logo');
    final icon = archivo('icon');

    final overrides = <String, String>{};
    final to = y['theme_overrides'];
    if (to != null) {
      if (to is! YamlMap) {
        problemas.add('$ruta: theme_overrides debe ser un mapa');
      } else {
        for (final e in to.entries) {
          final k = e.key.toString();
          final v = e.value.toString();
          if (!_clavesColor.contains(k)) problemas.add('$ruta: theme_overrides.$k no es un token de color conocido');
          if (!_colorRe.hasMatch(v)) problemas.add('$ruta: theme_overrides.$k debe ser "#RRGGBB"');
          overrides[k] = v;
        }
      }
    }

    final mods = y['modules'];
    final modulos = <String>[];
    if (mods is! YamlList) {
      problemas.add('$ruta: "modules" debe ser una lista (puede estar vacía: [])');
    } else {
      for (final m in mods) {
        final s = m.toString();
        if (modulos.contains(s)) problemas.add('$ruta: módulo repetido "$s"');
        modulos.add(s);
      }
    }

    if (problemas.isNotEmpty) throw ErrorBuild(problemas);
    return ConfigCliente(
      archivo: ruta,
      slug: slug,
      appName: texto('app_name'),
      packageId: packageId,
      serverUrl: serverUrl,
      logo: logo,
      icon: icon,
      themeOverrides: overrides,
      modulos: modulos,
    );
  }
}

/// module.yaml de un módulo + dónde vive.
class Modulo {
  Modulo({
    required this.paquete,
    required this.dir,
    required this.id,
    required this.version,
    required this.entry,
    required this.depends,
    required this.provides,
    required this.requires,
    required this.permissions,
    required this.offline,
  });

  final String paquete;
  final String dir;
  final String id;
  final String version;
  final String entry;
  final List<String> depends;
  final List<String> provides;
  final List<String> requires;
  final List<String> permissions;
  final bool offline;

  static Modulo leer(String paquete, String dir) {
    final ruta = p.join(dir, 'module.yaml');
    final f = File(ruta);
    if (!f.existsSync()) throw ErrorBuild(['El módulo "$paquete" no tiene module.yaml ($ruta)']);
    final doc = loadYaml(f.readAsStringSync());
    final YamlMap y = doc is YamlMap ? doc : throw ErrorBuild(['$ruta: se esperaba un mapa']);
    final problemas = <String>[];
    String texto(String k) {
      final v = y[k];
      if (v is String && v.isNotEmpty) return v;
      problemas.add('$ruta: falta "$k"');
      return '';
    }

    List<String> lista(String k) {
      final v = y[k];
      if (v == null) return const [];
      if (v is! YamlList) {
        problemas.add('$ruta: "$k" debe ser una lista');
        return const [];
      }
      return [for (final e in v) e.toString()];
    }

    final offline = y['offline'];
    if (offline is! bool) problemas.add('$ruta: "offline" debe ser true o false');
    final m = Modulo(
      paquete: paquete,
      dir: dir,
      id: texto('id'),
      version: texto('version'),
      entry: texto('entry'),
      depends: lista('depends'),
      provides: lista('provides'),
      requires: lista('requires'),
      permissions: lista('permissions'),
      offline: offline == true,
    );
    if (problemas.isNotEmpty) throw ErrorBuild(problemas);
    return m;
  }
}
