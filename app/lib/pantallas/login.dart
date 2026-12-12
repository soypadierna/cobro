import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Pantalla de inicio de sesión. El formulario lo aporta el AuthProvider activo.
class PantallaLogin extends ConsumerStatefulWidget {
  const PantallaLogin({super.key});

  @override
  ConsumerState<PantallaLogin> createState() => _PantallaLoginState();
}

class _PantallaLoginState extends ConsumerState<PantallaLogin> {
  bool _ocupado = false;
  String? _error;

  static String mensajeDe(String? codigo) => switch (codigo) {
        null => '',
        'credenciales_invalidas' => TextosCore.credencialesInvalidas,
        'demasiados_intentos' => TextosCore.demasiadosIntentos,
        'dispositivo_revocado' => TextosCore.dispositivoRevocado,
        'sesion_expirada' => TextosCore.sesionExpirada,
        'sin_conexion' => TextosCore.sinConexion,
        _ => TextosCore.errorInesperado,
      };

  Future<void> _enviar(Map<String, Object?> credenciales) async {
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await ref.read(servicioAuthProvider).iniciarSesion(credenciales);
    } on ErrorApi catch (e) {
      _error = mensajeDe(e.codigo);
    } on ErrorConexion {
      _error = TextosCore.sinConexion;
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final config = ref.watch(buildConfigProvider);
    final auth = ref.watch(servicioAuthProvider);
    final motivo = switch (auth.estado.value) { SinSesion(:final motivo) => motivo, _ => null };
    final mensaje = _error ?? (motivo == null ? null : mensajeDe(motivo));

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(t.espacios.l),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: t.medidas.anchoFormulario),
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(t.espacios.l),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Image.asset(config.logoAsset, height: t.medidas.iconoGrande, semanticLabel: config.appName),
                    SizedBox(height: t.espacios.m),
                    Text(config.appName, style: t.tipografia.titulo, textAlign: TextAlign.center),
                    SizedBox(height: t.espacios.xs),
                    Text(TextosCore.iniciarSesion,
                        style: t.tipografia.cuerpo.copyWith(color: t.colores.textoSecundario),
                        textAlign: TextAlign.center),
                    SizedBox(height: t.espacios.l),
                    if (mensaje != null && mensaje.isNotEmpty) ...[
                      Text(mensaje,
                          key: const Key('login.error'),
                          style: t.tipografia.etiqueta.copyWith(color: t.colores.error)),
                      SizedBox(height: t.espacios.m),
                    ],
                    auth.proveedor.construirFormulario(enviar: _enviar, ocupado: _ocupado),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
