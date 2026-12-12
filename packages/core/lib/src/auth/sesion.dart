import 'package:flutter/foundation.dart';

/// Usuario autenticado. Los módulos consultan permisos aquí; la API los verifica de nuevo.
@immutable
class Sesion {
  const Sesion({
    required this.usuarioId,
    required this.usuario,
    required this.nombre,
    required this.rol,
    required this.permisos,
    required this.tenant,
    required this.modulos,
  });

  final String usuarioId;
  final String usuario;
  final String nombre;

  /// 'jefe' | 'supervisor' | 'analista' | 'cobrador'
  final String rol;
  final Set<String> permisos;
  final String tenant;

  /// Módulos habilitados para el cliente en el servidor.
  final List<String> modulos;

  bool tiene(String permiso) => permisos.contains(permiso);

  factory Sesion.desdeJson(Map<String, dynamic> j) {
    final u = j['usuario'] as Map<String, dynamic>;
    return Sesion(
      usuarioId: u['id'] as String,
      usuario: u['usuario'] as String,
      nombre: u['nombre'] as String,
      rol: u['rol'] as String,
      permisos: {for (final p in j['permisos'] as List<dynamic>) p as String},
      tenant: j['tenant'] as String,
      modulos: [for (final m in j['modulos'] as List<dynamic>) m as String],
    );
  }
}
