import 'dart:io';

import 'package:path/path.dart' as p;

import 'modelo.dart';

/// Carpetas donde se buscan los módulos de la app, en orden.
const carpetasModulos = ['modules', 'modules_mock'];

/// Localiza y lee los módulos aprobados de un cliente.
List<Modulo> resolverModulos(String raiz, ConfigCliente c) {
  final problemas = <String>[];
  final modulos = <Modulo>[];
  for (final paquete in c.modulos) {
    final dir = carpetasModulos.map((d) => p.join(raiz, d, paquete)).where((d) => Directory(d).existsSync()).firstOrNull;
    if (dir == null) {
      problemas.add('${c.archivo} aprueba el módulo "$paquete", pero no existe en ${carpetasModulos.join('/ ni ')}/');
      continue;
    }
    try {
      final m = Modulo.leer(paquete, dir);
      final candidatos = [p.join(dir, 'backend'), p.join(raiz, 'backend', 'modules', m.id)];
      final back = candidatos.where((d) => File(p.join(d, 'index.ts')).existsSync()).firstOrNull;
      modulos.add(m.conBackend(back == null ? null : p.posix.joinAll(p.split(p.relative(back, from: raiz)))));
    } on ErrorBuild catch (e) {
      problemas.addAll(e.problemas);
    }
  }
  if (problemas.isNotEmpty) throw ErrorBuild(problemas);
  return modulos;
}

/// Valida ids únicos, dependencias, proveedores de contratos y permisos.
void validarModulos(ConfigCliente c, List<Modulo> modulos) {
  final problemas = <String>[];
  final porId = <String, Modulo>{};
  for (final m in modulos) {
    final previo = porId[m.id];
    if (previo != null) {
      problemas.add('Los módulos "${previo.paquete}" y "${m.paquete}" tienen el mismo id "${m.id}"');
    }
    porId[m.id] = m;
  }
  // Dos grupos de contratos (ADR-015): app (Dart) y backend (TypeScript). Mismas reglas.
  final proveedores = <String, Modulo>{};
  final proveedoresBackend = <String, Modulo>{};
  for (final m in modulos) {
    for (final contrato in m.provides) {
      final otro = proveedores[contrato];
      if (otro != null) problemas.add('$contrato (app) lo proveen dos módulos: "${otro.paquete}" y "${m.paquete}"');
      proveedores[contrato] = m;
    }
    for (final contrato in m.providesBackend) {
      final otro = proveedoresBackend[contrato];
      if (otro != null) problemas.add('$contrato (backend) lo proveen dos módulos: "${otro.paquete}" y "${m.paquete}"');
      proveedoresBackend[contrato] = m;
    }
    if ((m.providesBackend.isNotEmpty || m.requiresBackend.isNotEmpty) && m.backendDir == null) {
      problemas.add('El módulo "${m.paquete}" declara contratos de backend pero no tiene backend '
          '(${p.posix.join(p.basename(p.dirname(m.dir)), m.paquete, 'backend', 'index.ts')} o backend/modules/${m.id}/index.ts)');
    }
  }
  for (final m in modulos) {
    for (final d in m.depends) {
      if (!porId.containsKey(d)) {
        problemas.add('El módulo "${m.paquete}" (id: ${m.id}) depende de "$d", que no está aprobado en ${c.archivo}. '
            'Agrega el módulo con id "$d" o quita "${m.paquete}".');
      }
    }
    for (final contrato in m.requires) {
      if (!proveedores.containsKey(contrato)) {
        problemas.add('El módulo "${m.paquete}" requiere $contrato (app) y ningún módulo aprobado en ${c.archivo} lo provee.');
      }
    }
    for (final contrato in m.requiresBackend) {
      if (!proveedoresBackend.containsKey(contrato)) {
        problemas.add('El módulo "${m.paquete}" requiere $contrato (backend) y ningún módulo aprobado en ${c.archivo} lo provee.');
      }
    }
    for (final permiso in m.permissions) {
      if (!permiso.startsWith('${m.id}.')) {
        problemas.add('El permiso "$permiso" del módulo "${m.paquete}" debe empezar con "${m.id}."');
      }
    }
  }
  for (final id in c.configModulos.keys) {
    if (!porId.containsKey(id)) {
      problemas.add('${c.archivo} trae modulos.$id.config, pero ningún módulo aprobado tiene el id "$id"');
    }
  }
  final ciclo = _buscarCiclo(porId);
  if (ciclo != null) problemas.add('Dependencia circular entre módulos: ${ciclo.join(' -> ')}');
  if (problemas.isNotEmpty) throw ErrorBuild(problemas);
}

List<String>? _buscarCiclo(Map<String, Modulo> porId) {
  final estado = <String, int>{}; // 1 visitando, 2 listo
  List<String>? visitar(String id, List<String> camino) {
    if (estado[id] == 2 || !porId.containsKey(id)) return null;
    if (estado[id] == 1) return [...camino.sublist(camino.indexOf(id)), id];
    estado[id] = 1;
    for (final d in porId[id]!.depends) {
      final c = visitar(d, [...camino, id]);
      if (c != null) return c;
    }
    estado[id] = 2;
    return null;
  }

  for (final id in porId.keys) {
    final c = visitar(id, []);
    if (c != null) return c;
  }
  return null;
}

/// Orden de registro: cada módulo después de sus dependencias.
List<Modulo> ordenTopologico(List<Modulo> modulos) {
  final porId = {for (final m in modulos) m.id: m};
  final salida = <Modulo>[];
  final listos = <String>{};
  void agregar(Modulo m) {
    if (listos.contains(m.id)) return;
    listos.add(m.id);
    for (final d in m.depends) {
      final dep = porId[d];
      if (dep != null) agregar(dep);
    }
    salida.add(m);
  }

  for (final m in modulos) {
    agregar(m);
  }
  return salida;
}
