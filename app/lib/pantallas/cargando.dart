import 'package:cobro_core/cobro_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class PantallaCargando extends StatelessWidget {
  const PantallaCargando({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(child: CircularProgressIndicator(semanticsLabel: TextosCore.cargando)),
  );
}

class PantallaNoEncontrada extends StatelessWidget {
  const PantallaNoEncontrada({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(TextosCore.paginaNoEncontrada, style: t.tipografia.titulo.copyWith(color: t.colores.texto)),
            SizedBox(height: t.espacios.m),
            TextButton(onPressed: () => context.go('/'), child: const Text(TextosCore.volverAlInicio)),
          ],
        ),
      ),
    );
  }
}
