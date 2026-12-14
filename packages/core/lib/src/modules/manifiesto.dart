import 'dart:io';

import 'package:yaml/yaml.dart';

import 'app_module.dart';

/// Contenido de un module.yaml.
class ManifiestoModulo {
  ManifiestoModulo({
    required this.id,
    required this.version,
    required this.entry,
    required this.depends,
    required this.provides,
    required this.requires,
    required this.permissions,
    required this.offline,
    this.providesBackend = const [],
    this.requiresBackend = const [],
  });

  final String id;
  final String version;

  /// Clase que implementa AppModule, exportada por `package:<paquete>/<paquete>.dart`.
  final String entry;
  final List<String> depends;

  /// Contratos de app (Dart) que provee / requiere: `provides.app` / `requires.app`.
  final List<String> provides;
  final List<String> requires;

  /// Contratos de backend (TypeScript): `provides.backend` / `requires.backend`.
  final List<String> providesBackend;
  final List<String> requiresBackend;
  final List<String> permissions;
  final bool offline;

  static ManifiestoModulo leer(String ruta) => desdeYaml(File(ruta).readAsStringSync(), ruta);

  static ManifiestoModulo desdeYaml(String texto, [String origen = 'module.yaml']) {
    final y = loadYaml(texto);
    if (y is! YamlMap) throw FormatException('$origen: se esperaba un mapa');
    String texto0(String k) {
      final v = y[k];
      if (v is! String || v.isEmpty) throw FormatException('$origen: falta "$k"');
      return v;
    }

    List<String> lista(String k) {
      final v = y[k];
      if (v == null) return const [];
      if (v is! YamlList) throw FormatException('$origen: "$k" debe ser una lista');
      return [for (final e in v) e.toString()];
    }

    /// provides/requires: { app: [...], backend: [...] } (ADR-015).
    List<String> grupo(String k, String g) {
      final v = y[k];
      if (v == null) return const [];
      if (v is! YamlMap) throw FormatException('$origen: "$k" debe ser un mapa { app: [...], backend: [...] }');
      final extra = v.keys.map((e) => e.toString()).where((e) => e != 'app' && e != 'backend');
      if (extra.isNotEmpty) throw FormatException('$origen: "$k" solo admite app y backend (sobra: ${extra.join(', ')})');
      final l = v[g];
      if (l == null) return const [];
      if (l is! YamlList) throw FormatException('$origen: "$k.$g" debe ser una lista');
      return [for (final e in l) e.toString()];
    }

    final offline = y['offline'];
    if (offline is! bool) throw FormatException('$origen: "offline" debe ser true o false');
    return ManifiestoModulo(
      id: texto0('id'),
      version: texto0('version'),
      entry: texto0('entry'),
      depends: lista('depends'),
      provides: grupo('provides', 'app'),
      requires: grupo('requires', 'app'),
      providesBackend: grupo('provides', 'backend'),
      requiresBackend: grupo('requires', 'backend'),
      permissions: lista('permissions'),
      offline: offline,
    );
  }

  /// Diferencias entre el module.yaml y la clase del módulo (para pruebas del módulo).
  List<String> diferenciasCon(AppModule m) {
    final d = <String>[];
    void cmp(String campo, Object a, Object b) {
      if (a.toString() != b.toString()) d.add('$campo: yaml=$a clase=$b');
    }

    List<String> ordenar(Iterable<Object> l) => [for (final e in l) e.toString()]..sort();
    cmp('id', id, m.id);
    cmp('version', version, m.version);
    cmp('depends', ordenar(depends), ordenar(m.dependsOn));
    cmp('provides', ordenar(provides), ordenar(m.provides));
    cmp('requires', ordenar(requires), ordenar(m.requires));
    cmp('permissions', ordenar(permissions), ordenar(m.permissions));
    cmp('offline', offline, m.supportsOffline);
    cmp('entry', entry, m.runtimeType.toString());
    return d;
  }
}
