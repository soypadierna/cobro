import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Barras del sistema (Android/iOS) sin franja propia: transparentes, así se ve el fondo de la
/// pantalla, con íconos y hora en contraste (oscuros sobre fondo claro, claros sobre oscuro). En
/// escritorio no hace nada.
SystemUiOverlayStyle estiloBarraSistema(Brightness brillo) {
  final oscuro = brillo == Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: oscuro ? Brightness.light : Brightness.dark,
    statusBarBrightness: brillo, // iOS: el brillo del fondo, no el de los íconos
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: oscuro ? Brightness.light : Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );
}

/// La app dibuja detrás de las barras del sistema (edge-to-edge). Se llama una vez al arrancar.
Future<void> activarBordeABorde() => SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

/// Aplica [estiloBarraSistema] según el tema actual; va en `MaterialApp.builder` y se actualiza
/// sola al cambiar el modo claro/oscuro.
class CobroBarraSistema extends StatelessWidget {
  const CobroBarraSistema({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: estiloBarraSistema(Theme.of(context).brightness),
    child: child,
  );
}
