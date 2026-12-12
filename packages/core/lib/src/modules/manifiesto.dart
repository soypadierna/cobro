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
  });

  final String id;
  final String version;

  /// Clase que implementa AppModule, exportada por `package:<paquete>/<paquete>.dart`.
  final String entry;
  final List<String> depends;
  final List<String> provides;
  final List<String> requires;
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

    final offline = y['offline'];
    if (offline is! bool) throw FormatException('$origen: "offline" debe ser true o false');
    return ManifiestoModulo(
      id: texto0('id'),
      version: texto0('version'),
      entry: texto0('entry'),
      depends: lista('depends'),
      provides: lista('provides'),
      requires: lista('requires'),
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
