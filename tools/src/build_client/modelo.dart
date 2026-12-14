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
final _monedaRe = RegExp(r'^[A-Z]{3}$');
const _clavesColor = {
  'primario', 'sobrePrimario', 'secundario', 'fondo', 'superficie', 'texto',
  'textoSecundario', 'borde', 'error', 'exito', 'advertencia',
};

/// Roles del core que pueden recibir permisos por defecto (module.yaml: default_roles).
const rolesCore = {'jefe', 'supervisor', 'analista', 'cobrador'};

/// Moneda del cliente: código ISO 4217 y decimales de su unidad mínima.
class MonedaCliente {
  const MonedaCliente(this.codigo, this.decimales);
  final String codigo;
  final int decimales;
}

/// Convierte un nodo YAML en valores Dart planos (Map/List/escalares), listos para JSON.
Object? yamlAPlano(Object? v) => switch (v) {
      final YamlMap m => <String, Object?>{for (final e in m.entries) e.key.toString(): yamlAPlano(e.value)},
      final YamlList l => <Object?>[for (final e in l) yamlAPlano(e)],
      _ => v,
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
    required this.moneda,
    required this.configModulos,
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

  final MonedaCliente moneda;

  /// `modulos.<id>.config`, por id de módulo. La valida el backend del módulo en
  /// crear-cliente / actualizar-cliente; aquí solo se verifica que el módulo esté aprobado.
  final Map<String, Map<String, Object?>> configModulos;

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

    var moneda = const MonedaCliente('', 0);
    final mon = y['moneda'];
    if (mon is! YamlMap) {
      problemas.add('$ruta: falta "moneda" (ej. { codigo: COP, decimales: 0 })');
    } else {
      final codigo = mon['codigo'];
      final dec = mon['decimales'];
      if (codigo is! String || !_monedaRe.hasMatch(codigo)) {
        problemas.add('$ruta: moneda.codigo debe ser un código ISO 4217 en mayúsculas (ej. COP)');
      }
      if (dec is! int || dec < 0 || dec > 4) problemas.add('$ruta: moneda.decimales debe ser un entero de 0 a 4');
      if (codigo is String && dec is int) moneda = MonedaCliente(codigo, dec);
    }

    final configModulos = <String, Map<String, Object?>>{};
    final cm = y['modulos'];
    if (cm != null) {
      if (cm is! YamlMap) {
        problemas.add('$ruta: "modulos" debe ser un mapa por id de módulo');
      } else {
        for (final e in cm.entries) {
          final id = e.key.toString();
          final v = e.value;
          final cfg = v is YamlMap ? v['config'] : null;
          if (v is! YamlMap || (cfg != null && cfg is! YamlMap)) {
            problemas.add('$ruta: modulos.$id debe ser { config: { ... } }');
            continue;
          }
          configModulos[id] = cfg == null ? <String, Object?>{} : yamlAPlano(cfg)! as Map<String, Object?>;
        }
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
      moneda: moneda,
      configModulos: configModulos,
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
    required this.defaultRoles,
    required this.offline,
    this.providesBackend = const [],
    this.requiresBackend = const [],
    this.backendDir,
  });

  final String paquete;
  final String dir;
  final String id;
  final String version;
  final String entry;
  final List<String> depends;

  /// Contratos de app (Dart): `provides.app` / `requires.app`.
  final List<String> provides;
  final List<String> requires;

  /// Contratos de backend (TypeScript): `provides.backend` / `requires.backend` (ADR-015).
  final List<String> providesBackend;
  final List<String> requiresBackend;
  final List<String> permissions;

  /// Permisos que reciben por defecto otros roles del core, además de jefe.
  final Map<String, List<String>> defaultRoles;
  final bool offline;

  /// Carpeta del backend del módulo (con index.ts), relativa a la raíz del repo y en formato
  /// posix; null si el módulo no trae backend. Se busca en `<módulo>/backend` y luego en
  /// `backend/modules/<id>`.
  final String? backendDir;

  Modulo conBackend(String? dir) => Modulo(
        paquete: paquete,
        dir: this.dir,
        id: id,
        version: version,
        entry: entry,
        depends: depends,
        provides: provides,
        requires: requires,
        permissions: permissions,
        defaultRoles: defaultRoles,
        offline: offline,
        providesBackend: providesBackend,
        requiresBackend: requiresBackend,
        backendDir: dir,
      );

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

    List<String> grupo(String k, String g) {
      final v = y[k];
      if (v == null) return const [];
      if (v is! YamlMap) {
        problemas.add('$ruta: "$k" debe ser un mapa { app: [...], backend: [...] }');
        return const [];
      }
      for (final extra in v.keys.map((e) => e.toString()).where((e) => e != 'app' && e != 'backend')) {
        problemas.add('$ruta: "$k" solo admite app y backend (sobra "$extra")');
      }
      final l = v[g];
      if (l == null) return const [];
      if (l is! YamlList) {
        problemas.add('$ruta: "$k.$g" debe ser una lista');
        return const [];
      }
      return [for (final e in l) e.toString()];
    }

    final permissions = lista('permissions');
    final defaultRoles = <String, List<String>>{};
    final dr = y['default_roles'];
    if (dr != null) {
      if (dr is! YamlMap) {
        problemas.add('$ruta: "default_roles" debe ser un mapa rol -> [permisos]');
      } else {
        for (final e in dr.entries) {
          final rol = e.key.toString();
          if (!rolesCore.contains(rol)) problemas.add('$ruta: default_roles.$rol no es un rol del core (${rolesCore.join(', ')})');
          final ps = e.value;
          if (ps is! YamlList) {
            problemas.add('$ruta: default_roles.$rol debe ser una lista');
            continue;
          }
          final asignados = [for (final x in ps) x.toString()];
          for (final x in asignados.where((x) => !permissions.contains(x))) {
            problemas.add('$ruta: default_roles.$rol incluye "$x", que no está en permissions');
          }
          defaultRoles[rol] = asignados;
        }
      }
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
      provides: grupo('provides', 'app'),
      requires: grupo('requires', 'app'),
      providesBackend: grupo('provides', 'backend'),
      requiresBackend: grupo('requires', 'backend'),
      permissions: permissions,
      defaultRoles: defaultRoles,
      offline: offline == true,
    );
    if (problemas.isNotEmpty) throw ErrorBuild(problemas);
    return m;
  }
}
