import 'dart:convert';

import 'package:path/path.dart' as p;

import 'modelo.dart';

const _avisoDart = '// GENERADO por tools/build_client. NO EDITAR A MANO.';

String _dartStr(String s) => "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";

/// app/lib/modules.g.dart
String generarModulosDart(ConfigCliente c, List<Modulo> ordenados) {
  final b = StringBuffer()
    ..writeln(_avisoDart)
    ..writeln('// Cliente: ${c.slug}. Módulos en orden de registro (dependencias primero).')
    ..writeln()
    ..writeln("import 'package:cobro_core/cobro_core.dart';");
  for (var i = 0; i < ordenados.length; i++) {
    final m = ordenados[i];
    b.writeln("import 'package:${m.paquete}/${m.paquete}.dart' as m$i;");
  }
  b
    ..writeln()
    ..writeln('/// Módulos aprobados para este build.')
    ..writeln('List<AppModule> get modulosHabilitados => <AppModule>[');
  for (var i = 0; i < ordenados.length; i++) {
    b.writeln('  m$i.${ordenados[i].entry}(),');
  }
  b.writeln('];');
  return b.toString();
}

/// app/lib/build_config.g.dart — SERVER_URL, TENANT_SLUG, nombre y tema del cliente.
String generarBuildConfigDart(ConfigCliente c) {
  final b = StringBuffer()
    ..writeln(_avisoDart)
    ..writeln()
    ..writeln("import 'package:cobro_core/cobro_core.dart';")
    ..writeln()
    ..writeln('const buildConfig = BuildConfig(')
    ..writeln('  serverUrl: ${_dartStr(c.serverUrl)},')
    ..writeln('  tenantSlug: ${_dartStr(c.slug)},')
    ..writeln('  appName: ${_dartStr(c.appName)},')
    ..writeln("  logoAsset: 'assets/branding/logo.png',")
    ..writeln('  moneda: Moneda(codigo: ${_dartStr(c.moneda.codigo)}, decimales: ${c.moneda.decimales}),');
  if (c.themeOverrides.isEmpty) {
    b.writeln('  themeOverrides: {},');
  } else {
    b.writeln('  themeOverrides: {');
    for (final e in c.themeOverrides.entries) {
      b.writeln('    ${_dartStr(e.key)}: ${_dartStr(e.value)},');
    }
    b.writeln('  },');
  }
  b.writeln(');');
  return b.toString();
}

const _inicioBloque = '  # BEGIN MODULOS (generado por tools/build_client; no editar a mano)';
const _finBloque = '  # END MODULOS';

/// Reemplaza el bloque de dependencias de módulos en app/pubspec.yaml.
String actualizarPubspec(String pubspec, String raiz, List<Modulo> modulos) {
  final i = pubspec.indexOf(_inicioBloque);
  final f = pubspec.indexOf(_finBloque);
  if (i < 0 || f < i) throw ErrorBuild(['app/pubspec.yaml no tiene el bloque "# BEGIN MODULOS ... # END MODULOS"']);
  final app = p.join(raiz, 'app');
  final lineas = [
    for (final m in modulos) ...[
      '  ${m.paquete}:',
      '    path: ${p.posix.joinAll(p.split(p.relative(m.dir, from: app)))}',
    ],
  ];
  return '${pubspec.substring(0, i)}$_inicioBloque\n${lineas.map((l) => '$l\n').join()}${pubspec.substring(f)}';
}

String _tsStr(String s) => jsonEncode(s);

/// backend/core/modules.generated.ts — unión de los módulos de todos los clientes del
/// mismo servidor (server_url); tenant_modules habilita los de cada cliente.
String generarModulosTs(String raiz, List<ConfigCliente> clientes, Map<String, List<Modulo>> porCliente) {
  final catalogo = <String, Modulo>{};
  for (final c in clientes) {
    for (final m in porCliente[c.slug]!) {
      final previo = catalogo[m.id];
      if (previo != null && (previo.paquete != m.paquete || previo.version != m.version)) {
        throw ErrorBuild([
          'El módulo "${m.id}" aparece como "${previo.paquete}@${previo.version}" y "${m.paquete}@${m.version}" '
              'en clientes del mismo servidor. Un servidor sirve una sola versión de cada módulo.',
        ]);
      }
      catalogo[m.id] = m;
    }
  }
  final ids = catalogo.keys.toList()..sort();
  bool tieneBackend(String id) => catalogo[id]!.backendDir != null;

  final b = StringBuffer()
    ..writeln('// GENERADO por tools/build_client. NO EDITAR A MANO.')
    ..writeln('// Catálogo de módulos de todos los clientes que comparten este servidor (mismo server_url).')
    ..writeln()
    ..writeln("import type { ModuloBackend, ModuloCatalogo } from './src/modules/tipos.js';");
  for (final id in ids.where(tieneBackend)) {
    b.writeln("import * as m_$id from '../../${catalogo[id]!.backendDir}/index.js';");
  }
  b
    ..writeln()
    ..writeln('export const catalogoModulos: ModuloCatalogo[] = [');
  for (final id in ids) {
    final m = catalogo[id]!;
    b
      ..writeln('  {')
      ..writeln('    id: ${_tsStr(m.id)},')
      ..writeln('    paquete: ${_tsStr(m.paquete)},')
      ..writeln('    version: ${_tsStr(m.version)},')
      ..writeln('    offline: ${m.offline},')
      ..writeln('    dependsOn: [${m.depends.map(_tsStr).join(', ')}],')
      ..writeln('    permisos: [${m.permissions.map(_tsStr).join(', ')}],')
      ..writeln('    backend: ${tieneBackend(id)},')
      ..writeln('    proveeBackend: [${m.providesBackend.map(_tsStr).join(', ')}],')
      ..writeln('    requiereBackend: [${m.requiresBackend.map(_tsStr).join(', ')}],');
    if (m.backendDir != null) b.writeln('    rutaBackend: ${_tsStr(m.backendDir!)},');
    if (m.defaultRoles.isNotEmpty) {
      b.writeln('    rolesPorDefecto: {');
      for (final e in m.defaultRoles.entries) {
        b.writeln('      ${e.key}: [${e.value.map(_tsStr).join(', ')}],');
      }
      b.writeln('    },');
    }
    b.writeln('  },');
  }
  b
    ..writeln('];')
    ..writeln()
    ..writeln('export const modulosBackend: Record<string, ModuloBackend> = {');
  for (final id in ids.where(tieneBackend)) {
    b.writeln('  ${_tsStr(id)}: m_$id,');
  }
  b.writeln('};');
  return b.toString();
}
