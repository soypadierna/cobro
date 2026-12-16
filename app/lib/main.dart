import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'build_config.g.dart';
import 'modules.g.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await activarBordeABorde();

  final registro = RegistroModulos.crear(modulosHabilitados);
  final secretos = SecretStoreSeguro();
  final dir = await getApplicationSupportDirectory();
  final boveda = BovedaLocal(secretos: secretos, rutaArchivo: p.join(dir.path, 'cobro_local.db'));
  final auth = ServicioAuth(
    config: buildConfig,
    api: ClienteApi(config: buildConfig),
    secretos: secretos,
    boveda: boveda,
    // El método de login definitivo se decidirá después: cambiar solo esta línea (ADR-005).
    proveedor: const PasswordAuthProvider(),
  );

  runApp(ProviderScope(
    overrides: [
      buildConfigProvider.overrideWithValue(buildConfig),
      registroModulosProvider.overrideWithValue(registro),
      servicioAuthProvider.overrideWithValue(auth),
    ],
    child: const CobroApp(),
  ));

  await auth.restaurar();
  if (auth.sesion != null) await boveda.abrir();
}
