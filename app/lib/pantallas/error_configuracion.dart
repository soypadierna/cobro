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
        child: ListView(
          padding: EdgeInsets.all(t.espacios.l),
          children: [
            Icon(Icons.error_outline, size: t.medidas.iconoGrande, color: t.colores.error),
            SizedBox(height: t.espacios.m),
            Text(TextosCore.errorConfiguracion, style: t.tipografia.titulo),
            SizedBox(height: t.espacios.s),
            Text(TextosCore.errorConfiguracionDetalle, style: t.tipografia.cuerpo),
            SizedBox(height: t.espacios.m),
            for (final e in errores) Text('• $e', style: t.tipografia.pequena),
          ],
        ),
      ),
    );
  }
}
