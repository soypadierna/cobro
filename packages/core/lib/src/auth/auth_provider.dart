import 'package:material_ui/material_ui.dart';

import '../textos/textos_core.dart';
import '../theme/tokens.dart';

/// Método de login intercambiable (ADR-005). Define el formulario y las credenciales que
/// se envían a /auth/login. Cambiar de método no toca los módulos: ellos solo ven [Sesion].
abstract class AuthProvider {
  /// Debe coincidir con un AuthProvider del backend.
  String get metodo;

  /// Formulario de credenciales. Llama a [enviar] con el mapa de credenciales.
  Widget construirFormulario({
    required Future<void> Function(Map<String, Object?> credenciales) enviar,
    required bool ocupado,
  });
}

/// Provisional: usuario y contraseña.
class PasswordAuthProvider implements AuthProvider {
  const PasswordAuthProvider();

  @override
  String get metodo => 'password';

  @override
  Widget construirFormulario({
    required Future<void> Function(Map<String, Object?> credenciales) enviar,
    required bool ocupado,
  }) =>
      _FormularioPassword(enviar: enviar, ocupado: ocupado);
}

class _FormularioPassword extends StatefulWidget {
  const _FormularioPassword({required this.enviar, required this.ocupado});
  final Future<void> Function(Map<String, Object?>) enviar;
  final bool ocupado;

  @override
  State<_FormularioPassword> createState() => _FormularioPasswordState();
}

class _FormularioPasswordState extends State<_FormularioPassword> {
  final _form = GlobalKey<FormState>();
  final _usuario = TextEditingController();
  final _contrasena = TextEditingController();

  @override
  void dispose() {
    _usuario.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    await widget.enviar({'usuario': _usuario.text.trim(), 'contrasena': _contrasena.text});
  }

  String? _obligatorio(String? v) => (v == null || v.isEmpty) ? TextosCore.campoObligatorio : null;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const Key('login.usuario'),
            controller: _usuario,
            decoration: const InputDecoration(labelText: TextosCore.usuario),
            autofillHints: const [AutofillHints.username],
            textInputAction: TextInputAction.next,
            validator: _obligatorio,
          ),
          SizedBox(height: t.espacios.m),
          TextFormField(
            key: const Key('login.contrasena'),
            controller: _contrasena,
            decoration: const InputDecoration(labelText: TextosCore.contrasena),
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            onFieldSubmitted: (_) => _enviar(),
            validator: _obligatorio,
          ),
          SizedBox(height: t.espacios.l),
          FilledButton(
            key: const Key('login.entrar'),
            onPressed: widget.ocupado ? null : _enviar,
            child: const Text(TextosCore.entrar),
          ),
        ],
      ),
    );
  }
}
