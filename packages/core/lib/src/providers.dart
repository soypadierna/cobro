import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auditoria/api_auditoria.dart';
import 'auth/cliente_api.dart';
import 'auth/servicio_auth.dart';
import 'auth/sesion.dart';
import 'config/build_config.dart';
import 'modules/registro_modulos.dart';
import 'sync/motor_sync.dart';

/// Providers del core. La shell los sobreescribe en main() con las instancias reales;
/// los módulos solo los leen.
final buildConfigProvider = Provider<BuildConfig>((ref) => throw UnimplementedError('buildConfigProvider'));
final registroModulosProvider = Provider<RegistroModulos>((ref) => throw UnimplementedError('registroModulosProvider'));
final servicioAuthProvider = Provider<ServicioAuth>((ref) => throw UnimplementedError('servicioAuthProvider'));
final clienteApiProvider = Provider<ClienteApi>((ref) => ref.watch(servicioAuthProvider).api);

/// Sesión actual (null si no hay). Se actualiza con los cambios de estado de auth.
final sesionProvider = Provider<Sesion?>((ref) {
  final auth = ref.watch(servicioAuthProvider);
  void escuchar() => ref.invalidateSelf();
  auth.estado.addListener(escuchar);
  ref.onDispose(() => auth.estado.removeListener(escuchar));
  return auth.sesion;
});

/// Motor de sync (disponible con sesión abierta y base local abierta).
final motorSyncProvider = Provider<MotorSync?>((ref) {
  final auth = ref.watch(servicioAuthProvider);
  if (ref.watch(sesionProvider) == null) return null;
  final base = auth.boveda.abierta;
  if (base == null) return null;
  final registro = ref.watch(registroModulosProvider);
  return MotorSync(
    base: base,
    api: auth.api,
    modulosOffline: registro.modulosOffline,
    participantes: registro.participantesSync,
    // La config de los módulos se lee al iniciar sesión y después de cada sync (ADR-022).
    alTerminar: auth.actualizarConfig,
  );
});

final apiAuditoriaProvider = Provider<ApiAuditoria>((ref) => ApiAuditoria(ref.watch(clienteApiProvider)));

/// Atajo para que un módulo obtenga un contrato de otro módulo.
T leerContrato<T extends Object>(Ref ref) => ref.read(registroModulosProvider).contrato<T>();
