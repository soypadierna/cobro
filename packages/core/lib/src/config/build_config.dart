import 'package:flutter/foundation.dart';

/// Configuración embebida en cada build de cliente (generada por tools/build_client en
/// app/lib/build_config.g.dart). Ningún módulo usa el nombre de la app en duro: lo lee de aquí.
@immutable
class BuildConfig {
  const BuildConfig({
    required this.serverUrl,
    required this.tenantSlug,
    required this.appName,
    required this.logoAsset,
    this.themeOverrides = const {},
  });

  final String serverUrl;
  final String tenantSlug;
  final String appName;
  final String logoAsset;

  /// Colores del tema por cliente, ej. {'primario': '#0B5FFF'}.
  final Map<String, String> themeOverrides;

  Uri uri(String ruta, [Map<String, String>? query]) {
    final base = Uri.parse(serverUrl);
    return base.replace(
      path: '${base.path.endsWith('/') ? base.path.substring(0, base.path.length - 1) : base.path}$ruta',
      queryParameters: query,
    );
  }
}
