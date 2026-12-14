import 'package:cobro_core/cobro_core.dart';
import 'package:material_ui/material_ui.dart';

/// Se muestra si los módulos del build no cuadran (no debería pasar: el build tool lo
/// valida). La app nunca se cae por esto.
class PantallaErrorConfiguracion extends StatelessWidget {
  const PantallaErrorConfiguracion({super.key, required this.errores});
  final List<String> errores;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Scaffold(
      body: SafeArea(
        child: CobroContenido(
          child: ListView(
            padding: EdgeInsets.symmetric(vertical: t.espacios.xl),
            children: [
              Icon(Icons.error_outline_rounded, size: t.medidas.iconoGrande, color: t.colores.error),
              SizedBox(height: t.espacios.l),
              const CobroTituloPantalla(TextosCore.errorConfiguracion, subtitulo: TextosCore.errorConfiguracionDetalle),
              SizedBox(height: t.espacios.l),
              for (final e in errores) ...[CobroMensaje(texto: e), SizedBox(height: t.espacios.s)],
            ],
          ),
        ),
      ),
    );
  }
}
