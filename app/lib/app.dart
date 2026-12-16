import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'pantallas/cargando.dart';
import 'pantallas/error_configuracion.dart';
import 'pantallas/inicio.dart';
import 'pantallas/login.dart';

/// Raíz de la app: tema, router y guardas de sesión.
class CobroApp extends ConsumerStatefulWidget {
  const CobroApp({super.key});

  @override
  ConsumerState<CobroApp> createState() => _CobroAppState();
}

class _CobroAppState extends ConsumerState<CobroApp> {
  GoRouter? _router;

  GoRouter _crearRouter(ServicioAuth auth, RegistroModulos registro) => GoRouter(
        initialLocation: Rutas.inicio,
        refreshListenable: auth.estado,
        redirect: (context, state) {
          final ruta = state.matchedLocation;
          return switch (auth.estado.value) {
            Iniciando() => ruta == Rutas.cargando ? null : Rutas.cargando,
            SinSesion() => ruta == Rutas.login ? null : Rutas.login,
            ConSesion() => (ruta == Rutas.login || ruta == Rutas.cargando) ? Rutas.inicio : null,
          };
        },
        errorBuilder: (context, state) => const PantallaNoEncontrada(),
        routes: [
          GoRoute(path: Rutas.cargando, builder: (_, _) => const PantallaCargando()),
          GoRoute(path: Rutas.login, builder: (_, _) => const PantallaLogin()),
          GoRoute(path: Rutas.inicio, builder: (_, _) => const PantallaInicio()),
          ...registro.rutas,
        ],
      );

  @override
  void dispose() {
    _router?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(buildConfigProvider);
    final registro = ref.watch(registroModulosProvider);
    final tema = construirTemaCobro(overridesColores: config.themeOverrides);
    final temaOscuro = construirTemaCobro(overridesColores: config.themeOverrides, brillo: Brightness.dark);

    if (!registro.valido) {
      return MaterialApp(
        title: config.appName,
        theme: tema,
        darkTheme: temaOscuro,
        themeMode: ThemeMode.system,
        debugShowCheckedModeBanner: false,
        builder: (_, hijo) => CobroBarraSistema(child: hijo!),
        home: PantallaErrorConfiguracion(errores: registro.errores),
      );
    }
    final router = _router ??= _crearRouter(ref.read(servicioAuthProvider), registro);
    return MaterialApp.router(
      title: config.appName,
      theme: tema,
      darkTheme: temaOscuro,
      // El modo sigue al sistema y cambia sin reiniciar la app.
      themeMode: ThemeMode.system,
      debugShowCheckedModeBanner: false,
      builder: (_, hijo) => CobroBarraSistema(child: hijo!),
      // Textos de Material (selector de fecha, etc.) en español.
      locale: _espanol,
      supportedLocales: const [_espanol],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
    );
  }
}

const _espanol = Locale('es');

abstract final class Rutas {
  static const inicio = '/';
  static const login = '/login';
  static const cargando = '/cargando';
}
