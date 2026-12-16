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
    this.configModulos = const {},
    this.moneda,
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

  /// Config de cada módulo para este cliente (la editada por el jefe o la semilla del yaml, ADR-022).
  /// Se lee al iniciar sesión y después de cada sync.
  final Map<String, Map<String, dynamic>> configModulos;

  /// Moneda del cliente según el servidor (debe coincidir con la del build).
  final ({String codigo, int decimales})? moneda;

  Map<String, dynamic> configDe(String modulo) => configModulos[modulo] ?? const {};

  bool tiene(String permiso) => permisos.contains(permiso);

  /// La misma sesión con otra config de módulos.
  Sesion conConfig(Map<String, Map<String, dynamic>> config) => Sesion(
    usuarioId: usuarioId,
    usuario: usuario,
    nombre: nombre,
    rol: rol,
    permisos: permisos,
    tenant: tenant,
    modulos: modulos,
    configModulos: config,
    moneda: moneda,
  );

  /// Config de cada módulo desde `GET /config/modulos` (los valores de sus campos; un campo sin
  /// valor no va). Los módulos sin config declarada no vienen ahí: quedan como estaban.
  static Map<String, Map<String, dynamic>> configDesdeDeclarada(
    Map<String, dynamic> r,
    Map<String, Map<String, dynamic>> actual,
  ) => {
    ...actual,
    for (final m in (r['modulos'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
      m['id'] as String: {
        for (final c in (m['campos'] as List<dynamic>).cast<Map<String, dynamic>>())
          if (c['valor'] != null) c['clave'] as String: c['valor'],
      },
  };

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
      configModulos: {
        for (final e in ((j['config_modulos'] as Map<String, dynamic>?) ?? const {}).entries)
          e.key: (e.value as Map).cast<String, dynamic>(),
      },
      moneda: switch (j['moneda']) {
        {'codigo': final String c, 'decimales': final int d} => (codigo: c, decimales: d),
        _ => null,
      },
    );
  }
}
