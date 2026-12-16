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

    Future<void> sincronizar() async {
      String? aviso;
      try {
        await motor!.sincronizar();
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
    }

    return Scaffold(
      body: SafeArea(
        child: CobroContenido(
          child: ListView(
            padding: EdgeInsets.only(top: t.espacios.navArriba, bottom: t.espacios.l),
            children: [
              Row(
                children: [
                  Image.asset(config.logoAsset, height: t.medidas.icono * 1.5, semanticLabel: config.appName),
                  const Spacer(),
                  if (motor != null && motor.modulosOffline.isNotEmpty) ...[
                    CobroBotonIcono(
                      icono: Icons.sync_rounded,
                      etiqueta: TextosCore.sincronizar,
                      alPresionar: sincronizar,
                    ),
                    SizedBox(width: t.espacios.s),
                  ],
                  CobroBotonIcono(
                    key: const Key('inicio.salir'),
                    icono: Icons.logout_rounded,
                    etiqueta: TextosCore.cerrarSesion,
                    alPresionar: () => ref.read(servicioAuthProvider).cerrarSesion(),
                  ),
                ],
              ),
              SizedBox(height: t.espacios.encabezadoArriba),
              if (sesion != null)
                CobroTituloPantalla(TextosCore.bienvenida(sesion.nombre), subtitulo: TextosCore.rol(sesion.rol)),
              const CobroSeccion(TextosCore.menu),
              if (entradas.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: t.espacios.textoSuelto),
                  child: Text(TextosCore.sinModulos, style: t.tipografia.secundario.copyWith(color: t.colores.textoSecundario)),
                )
              else
                CobroGrupo(
                  sangria: CobroGrupo.sangriaConIcono(t),
                  hijos: [
                    for (final e in entradas)
                      CobroFilaNavegable(
                        key: Key('menu.${e.ruta}'),
                        icono: e.icono,
                        titulo: e.titulo,
                        alTocar: () => context.push(e.ruta),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
