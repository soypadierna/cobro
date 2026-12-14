import 'package:go_router/go_router.dart';

import '../sync/motor_sync.dart' show ParticipanteSync;
import 'app_module.dart';

/// Contrato pedido que nadie registró. No debería ocurrir: el build tool lo impide.
class ContratoNoDisponible implements Exception {
  ContratoNoDisponible(this.tipo);
  final Type tipo;
  @override
  String toString() => 'ContratoNoDisponible: $tipo';
}

/// Registro de contratos y módulos de un build.
///
/// El build tool ya valida dependencias y proveedores. Esta validación es una segunda
/// barrera: si algo no cuadra, la app muestra una pantalla de error, nunca se cae.
class RegistroModulos implements ModuleContext {
  RegistroModulos._(this.modulos, this.errores);

  final List<AppModule> modulos;

  /// Problemas de configuración encontrados (vacío si todo está bien).
  final List<String> errores;

  final Map<Type, Object> _contratos = {};
  final Map<String, ParticipanteSync> _participantes = {};

  /// Participantes del sync por módulo.
  Map<String, ParticipanteSync> get participantesSync => Map.unmodifiable(_participantes);

  @override
  void registrarParticipanteSync(ParticipanteSync participante) => _participantes[participante.modulo] = participante;

  bool get valido => errores.isEmpty;

  static RegistroModulos crear(List<AppModule> modulos) {
    final errores = validar(modulos);
    final r = RegistroModulos._(List.unmodifiable(modulos), errores);
    if (errores.isEmpty) {
      for (final m in modulos) {
        try {
          m.register(r);
        } catch (e) {
          r.errores.add('El módulo "${m.id}" falló al registrarse: $e');
        }
      }
      for (final m in modulos) {
        for (final t in m.provides) {
          if (!r._contratos.containsKey(t)) {
            r.errores.add('El módulo "${m.id}" declara proveer $t pero no lo registró');
          }
        }
      }
    }
    return r;
  }

  /// Valida ids únicos, dependencias y que cada contrato requerido tenga proveedor.
  static List<String> validar(List<AppModule> modulos) {
    final errores = <String>[];
    final ids = <String>{};
    for (final m in modulos) {
      if (!ids.add(m.id)) errores.add('Módulo duplicado: "${m.id}"');
    }
    final provistos = {for (final m in modulos) ...m.provides};
    for (final m in modulos) {
      for (final d in m.dependsOn) {
        if (!ids.contains(d)) errores.add('El módulo "${m.id}" depende de "$d", que no está en este build');
      }
      for (final t in m.requires) {
        if (!provistos.contains(t)) errores.add('El módulo "${m.id}" requiere $t y ningún módulo lo provee');
      }
      for (final p in m.permissions) {
        if (!p.startsWith('${m.id}.')) errores.add('El permiso "$p" del módulo "${m.id}" debe empezar con "${m.id}."');
      }
    }
    return errores;
  }

  @override
  void registrar<T extends Object>(T implementacion) {
    _contratos[T] = implementacion;
  }

  @override
  T contrato<T extends Object>() {
    final c = _contratos[T];
    if (c == null) throw ContratoNoDisponible(T);
    return c as T;
  }

  /// Contrato si existe (para UIs que lo usan de forma opcional).
  T? contratoOpcional<T extends Object>() => _contratos[T] as T?;

  List<RouteBase> get rutas => valido ? [for (final m in modulos) ...m.routes()] : const [];

  List<MenuEntry> menuPara(Set<String> permisos) => [
        if (valido)
          for (final m in modulos)
            for (final e in m.menuEntries())
              if (e.permiso == null || permisos.contains(e.permiso)) e,
      ];

  Set<String> get modulosOffline => {for (final m in modulos) if (m.supportsOffline) m.id};
}
