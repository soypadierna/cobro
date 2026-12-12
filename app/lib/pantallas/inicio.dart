import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Inicio: menú con las entradas de los módulos del build, filtradas por permisos.
class PantallaInicio extends ConsumerWidget {
  const PantallaInicio({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final config = ref.watch(buildConfigProvider);
    final sesion = ref.watch(sesionProvider);
    final registro = ref.watch(registroModulosProvider);
    final entradas = registro.menuPara(sesion?.permisos ?? const {});
    final motor = ref.watch(motorSyncProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(config.appName),
        actions: [
          if (motor != null && motor.modulosOffline.isNotEmpty)
            IconButton(
              tooltip: TextosCore.sincronizar,
              icon: const Icon(Icons.sync),
              onPressed: () async {
                String? aviso;
                try {
                  await motor.sincronizar();
                } on ErrorConexion {
                  aviso = TextosCore.sinConexion;
                } on ErrorApi catch (e) {
                  // Dispositivo revocado: la sesión ya se cerró y la pantalla de login lo explica.
                  if (e.codigo != 'dispositivo_revocado') aviso = TextosCore.errorInesperado;
                } on Exception {
                  aviso = TextosCore.errorInesperado;
                }
                if (aviso != null && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(aviso)));
                }
              },
            ),
          IconButton(
            key: const Key('inicio.salir'),
            tooltip: TextosCore.cerrarSesion,
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(servicioAuthProvider).cerrarSesion(),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.all(t.espacios.m),
        children: [
          if (sesion != null) ...[
            Text(TextosCore.bienvenida(sesion.nombre), style: t.tipografia.titulo),
            Text(TextosCore.rol(sesion.rol), style: t.tipografia.pequena.copyWith(color: t.colores.textoSecundario)),
            SizedBox(height: t.espacios.l),
          ],
          Text(TextosCore.menu, style: t.tipografia.subtitulo),
          SizedBox(height: t.espacios.s),
          if (entradas.isEmpty)
            Text(TextosCore.sinModulos, style: t.tipografia.cuerpo)
          else
            for (final e in entradas)
              Padding(
                padding: EdgeInsets.only(bottom: t.espacios.s),
                child: Card(
                  child: ListTile(
                    key: Key('menu.${e.ruta}'),
                    leading: Icon(e.icono, size: t.medidas.icono, color: t.colores.primario),
                    title: Text(e.titulo, style: t.tipografia.etiqueta),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(e.ruta),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
