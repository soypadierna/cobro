import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Almacén de secretos (clave de la base local, refresh token, id de dispositivo).
abstract class SecretStore {
  Future<String?> leer(String clave);
  Future<void> escribir(String clave, String valor);
  Future<void> borrar(String clave);
}

/// Implementación real: Keystore (Android), Keychain (iOS), DPAPI (Windows).
class SecretStoreSeguro implements SecretStore {
  SecretStoreSeguro([FlutterSecureStorage? storage])
      : _s = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
            );

  final FlutterSecureStorage _s;

  @override
  Future<String?> leer(String clave) => _s.read(key: clave);
  @override
  Future<void> escribir(String clave, String valor) => _s.write(key: clave, value: valor);
  @override
  Future<void> borrar(String clave) => _s.delete(key: clave);
}

/// Implementación en memoria para pruebas.
class SecretStoreMemoria implements SecretStore {
  final Map<String, String> valores = {};
  @override
  Future<String?> leer(String clave) async => valores[clave];
  @override
  Future<void> escribir(String clave, String valor) async => valores[clave] = valor;
  @override
  Future<void> borrar(String clave) async => valores.remove(clave);
}

abstract final class ClavesSecretas {
  static const claveBaseLocal = 'cobro.db_key';
  static const refreshToken = 'cobro.refresh_token';
  static const dispositivoId = 'cobro.dispositivo_id';
}
