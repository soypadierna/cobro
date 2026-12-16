import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../config/build_config.dart';
import '../storage/boveda_local.dart';
import '../storage/secret_store.dart';
import 'auth_provider.dart';
import 'cliente_api.dart';
import 'sesion.dart';

/// Estado de autenticación que observa la shell (router, pantallas).
@immutable
sealed class EstadoAuth {
  const EstadoAuth();
}

final class Iniciando extends EstadoAuth {
  const Iniciando();
}

final class SinSesion extends EstadoAuth {
  const SinSesion({this.motivo});

  /// Código del motivo, ej. 'dispositivo_revocado' (la UI lo traduce con TextosCore).
  final String? motivo;
}

final class ConSesion extends EstadoAuth {
  const ConSesion(this.sesion);
  final Sesion sesion;
}

/// Datos del equipo que se envían al iniciar sesión.
@immutable
class InfoDispositivo {
  const InfoDispositivo({required this.nombre, required this.plataforma});
  final String nombre;

  /// 'android' | 'windows' | 'ios' | 'macos' | 'linux' | 'test'
  final String plataforma;

  static InfoDispositivo actual() {
    final plataforma = switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.windows => 'windows',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => 'linux',
    };
    String nombre;
    try {
      nombre = Platform.localHostname;
    } on Exception {
      nombre = plataforma;
    }
    return InfoDispositivo(nombre: nombre.isEmpty ? plataforma : nombre, plataforma: plataforma);
  }
}

/// Sesión, tokens y dispositivo. El access token vive solo en memoria; el refresh token,
/// en el SecretStore. Si el servidor revoca el dispositivo, borra la base local y su clave.
class ServicioAuth implements FuenteTokens {
  ServicioAuth({
    required this.config,
    required this.api,
    required this.secretos,
    required this.boveda,
    required this.proveedor,
    InfoDispositivo? dispositivo,
  }) : _info = dispositivo ?? InfoDispositivo.actual() {
    api.tokens = this;
  }

  final BuildConfig config;
  final ClienteApi api;
  final SecretStore secretos;
  final BovedaLocal boveda;
  final AuthProvider proveedor;
  final InfoDispositivo _info;

  final ValueNotifier<EstadoAuth> estado = ValueNotifier(const Iniciando());
  String? _access;
  Future<bool>? _renovando;

  Sesion? get sesion => switch (estado.value) { ConSesion(:final sesion) => sesion, _ => null };

  Future<String> dispositivoId() async {
    final actual = await secretos.leer(ClavesSecretas.dispositivoId);
    if (actual != null) return actual;
    final nuevo = const Uuid().v4();
    await secretos.escribir(ClavesSecretas.dispositivoId, nuevo);
    return nuevo;
  }

  /// Al abrir la app: intenta recuperar la sesión con el refresh token guardado.
  Future<void> restaurar() async {
    try {
      final refresh = await secretos.leer(ClavesSecretas.refreshToken);
      if (refresh == null || !await renovar()) {
        if (estado.value is! SinSesion) estado.value = const SinSesion();
        return;
      }
      // Igual que al iniciar sesión: sin la base local abierta no hay sync ni módulos offline.
      await boveda.abrir();
      await _cargarSesion();
    } on ErrorConexion {
      estado.value = const SinSesion(motivo: 'sin_conexion');
    }
  }

  /// Inicia sesión con el método del [proveedor]. Lanza [ErrorApi] o [ErrorConexion].
  Future<void> iniciarSesion(Map<String, Object?> credenciales) async {
    final Map<String, dynamic> r;
    try {
      r = await api.postPublico('/auth/login', {
        'tenant': config.tenantSlug,
        'metodo': proveedor.metodo,
        'credenciales': credenciales,
        'dispositivo': {'id': await dispositivoId(), 'nombre': _info.nombre, 'plataforma': _info.plataforma},
      });
    } on ErrorApi catch (e) {
      if (e.codigo == 'dispositivo_revocado') await dispositivoRevocado();
      rethrow;
    }
    await _guardarTokens(r);
    await boveda.abrir();
    await _cargarSesion();
  }

  Future<void> cerrarSesion() async {
    try {
      if (_access != null) await api.post('/auth/logout');
    } on Exception {
      // Sin conexión: igual se borra la sesión local; el servidor la expira.
    }
    _access = null;
    await secretos.borrar(ClavesSecretas.refreshToken);
    estado.value = const SinSesion();
  }

  @override
  Future<String?> accessToken() async => _access;

  @override
  Future<bool> renovar() => _renovando ??= _renovar().whenComplete(() => _renovando = null);

  Future<bool> _renovar() async {
    final refresh = await secretos.leer(ClavesSecretas.refreshToken);
    if (refresh == null) return false;
    try {
      final r = await api.postPublico('/auth/refresh', {'tenant': config.tenantSlug, 'refresh_token': refresh});
      await _guardarTokens(r);
      return true;
    } on ErrorApi catch (e) {
      if (e.codigo == 'dispositivo_revocado') {
        await dispositivoRevocado();
      } else if (e.status == 401) {
        _access = null;
        await secretos.borrar(ClavesSecretas.refreshToken);
        estado.value = const SinSesion(motivo: 'sesion_expirada');
      }
      return false;
    }
  }

  /// Revocación: la clave de la base local se borra y el archivo queda ilegible.
  /// También se descarta el id del dispositivo (el revocado no puede volver a entrar).
  @override
  Future<void> dispositivoRevocado() async {
    _access = null;
    await boveda.destruir();
    await secretos.borrar(ClavesSecretas.refreshToken);
    await secretos.borrar(ClavesSecretas.dispositivoId);
    estado.value = const SinSesion(motivo: 'dispositivo_revocado');
  }

  Future<void> _guardarTokens(Map<String, dynamic> r) async {
    _access = r['access_token'] as String;
    await secretos.escribir(ClavesSecretas.refreshToken, r['refresh_token'] as String);
  }

  /// Vuelve a leer la config de los módulos (después de cada sync): el jefe pudo cambiarla.
  /// Sin conexión o con error, queda la que había.
  Future<void> actualizarConfig() async {
    final s = sesion;
    if (s == null) return;
    final Map<String, dynamic> r;
    try {
      r = await api.get('/config/modulos');
    } on ErrorConexion {
      return;
    } on ErrorApi {
      return;
    }
    final nueva = Sesion.configDesdeDeclarada(r, s.configModulos);
    // Solo si cambió: una sesión nueva reconstruye lo que depende de ella.
    if (jsonEncode(nueva) == jsonEncode(s.configModulos) || sesion != s) return;
    estado.value = ConSesion(s.conConfig(nueva));
  }

  Future<void> _cargarSesion() async {
    final me = await api.get('/me');
    estado.value = ConSesion(Sesion.desdeJson(me));
  }

  void dispose() => estado.dispose();
}
