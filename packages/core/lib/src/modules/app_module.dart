import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../sync/motor_sync.dart' show ParticipanteSync;

/// Entrada del menú principal que aporta un módulo.
@immutable
class MenuEntry {
  const MenuEntry({required this.titulo, required this.icono, required this.ruta, this.permiso});

  final String titulo;
  final IconData icono;
  final String ruta;

  /// Si se indica, la entrada solo aparece para usuarios con ese permiso.
  /// (La API vuelve a verificarlo: la UI nunca es la única barrera.)
  final String? permiso;
}

/// Lo que recibe un módulo para registrar y consumir contratos.
abstract class ModuleContext {
  /// Registra la implementación de un contrato que el módulo provee.
  void registrar<T extends Object>(T implementacion);

  /// Obtiene la implementación de un contrato requerido (de otro módulo).
  T contrato<T extends Object>();

  /// Un módulo offline con tablas propias participa del sync (ver [ParticipanteSync]).
  void registrarParticipanteSync(ParticipanteSync participante);
}

/// Contrato que cumple cada módulo. Un módulo solo importa `cobro_core`, nunca a otro módulo.
abstract class AppModule {
  String get id;
  String get version;

  /// ids de módulos de los que depende.
  List<String> get dependsOn;

  /// Contratos que implementa.
  List<Type> get provides;

  /// Contratos que consume.
  List<Type> get requires;

  /// Permisos que declara, ej. 'solicitud.crear'.
  List<String> get permissions;

  bool get supportsOffline;

  List<RouteBase> routes();
  List<MenuEntry> menuEntries();

  /// Registra las implementaciones de los contratos que provee.
  void register(ModuleContext ctx);
}
