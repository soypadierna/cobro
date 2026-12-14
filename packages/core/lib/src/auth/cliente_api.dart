import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;

import '../config/build_config.dart';

/// Error devuelto por la API con su código estable (ej. 'dispositivo_revocado').
class ErrorApi implements Exception {
  ErrorApi(this.status, this.codigo, [this.mensaje]);
  final int status;
  final String codigo;

  /// Mensaje del servidor para mostrar (nunca trae datos sensibles).
  final String? mensaje;
  @override
  String toString() => 'ErrorApi($status, $codigo)';
}

/// No hubo respuesta del servidor.
class ErrorConexion implements Exception {
  @override
  String toString() => 'ErrorConexion';
}

/// Fuente de access tokens; el [ServicioAuth] la implementa.
abstract class FuenteTokens {
  Future<String?> accessToken();

  /// Intenta renovar el access token. Devuelve false si no se pudo.
  Future<bool> renovar();

  /// El servidor revocó este dispositivo: hay que borrar todo lo local.
  Future<void> dispositivoRevocado();
}

/// Cliente HTTP de la API. Agrega el token, renueva una vez ante 401 y dispara el
/// borrado local si el dispositivo fue revocado. Nunca pone datos sensibles en la URL.
class ClienteApi {
  ClienteApi({required this.config, http.Client? http}) : _http = http ?? _crearHttp();

  final BuildConfig config;
  final http.Client _http;
  FuenteTokens? tokens;

  static http.Client _crearHttp() => http.Client();

  Future<Map<String, dynamic>> get(String ruta, {Map<String, String>? query}) =>
      _enviar('GET', ruta, query: query);

  Future<Map<String, dynamic>> post(String ruta, [Object? cuerpo]) => _enviar('POST', ruta, cuerpo: cuerpo);

  /// Envía un archivo (multipart, campo "archivo") con [metodo] (PUT o POST). Devuelve el JSON.
  Future<Map<String, dynamic>> enviarArchivo(String metodo, String ruta, List<int> bytes,
          {String nombre = 'archivo', String mime = 'application/octet-stream'}) async =>
      _decodificar(await _conRenovacion((token) => _ejecutarArchivo(metodo, ruta, bytes, nombre, mime, token)));

  /// Descarga binaria (p. ej. la imagen de un documento). No se guarda en disco.
  Future<List<int>> getBytes(String ruta) async {
    final r = await _conRenovacion((token) => _ejecutar('GET', ruta, token: token));
    if (r.statusCode >= 200 && r.statusCode < 300) return r.bodyBytes;
    throw _error(r);
  }

  Future<http.Response> _conRenovacion(Future<http.Response> Function(String? token) peticion) async {
    final fuente = tokens;
    var r = await peticion(await fuente?.accessToken());
    if (r.statusCode == 401 && fuente != null) {
      final codigo = _codigo(r);
      if (codigo == 'dispositivo_revocado') {
        await fuente.dispositivoRevocado();
        throw ErrorApi(401, codigo);
      }
      if (await fuente.renovar()) r = await peticion(await fuente.accessToken());
    }
    return r;
  }

  Future<http.Response> _ejecutarArchivo(
      String metodo, String ruta, List<int> bytes, String nombre, String mime, String? token) async {
    final req = http.MultipartRequest(metodo, config.uri(ruta, null));
    req.headers['accept'] = 'application/json';
    if (token != null) req.headers['authorization'] = 'Bearer $token';
    final partes = mime.split('/');
    req.files.add(http.MultipartFile.fromBytes('archivo', bytes,
        filename: nombre, contentType: MediaType(partes.first, partes.length > 1 ? partes[1] : 'octet-stream')));
    try {
      return await http.Response.fromStream(await _http.send(req));
    } on Exception {
      throw ErrorConexion();
    }
  }

  /// Petición sin token (login, refresh).
  Future<Map<String, dynamic>> postPublico(String ruta, Object cuerpo) async {
    final r = await _ejecutar('POST', ruta, cuerpo: cuerpo, token: null);
    return _decodificar(r);
  }

  Future<Map<String, dynamic>> _enviar(String metodo, String ruta, {Object? cuerpo, Map<String, String>? query}) async =>
      _decodificar(await _conRenovacion((token) => _ejecutar(metodo, ruta, cuerpo: cuerpo, query: query, token: token)));

  Future<http.Response> _ejecutar(
    String metodo,
    String ruta, {
    Object? cuerpo,
    Map<String, String>? query,
    String? token,
  }) async {
    final req = http.Request(metodo, config.uri(ruta, query));
    req.headers['accept'] = 'application/json';
    if (token != null) req.headers['authorization'] = 'Bearer $token';
    if (cuerpo != null) {
      req.headers['content-type'] = 'application/json';
      req.body = jsonEncode(cuerpo);
    }
    try {
      return await http.Response.fromStream(await _http.send(req));
    } on Exception {
      throw ErrorConexion();
    }
  }

  Map<String, dynamic> _decodificar(http.Response r) {
    if (r.statusCode >= 200 && r.statusCode < 300) {
      if (r.body.isEmpty) return const {};
      final d = jsonDecode(r.body);
      return d is Map<String, dynamic> ? d : {'datos': d};
    }
    throw _error(r);
  }

  ErrorApi _error(http.Response r) {
    String? mensaje;
    try {
      final d = jsonDecode(r.body);
      if (d is Map && d['mensaje'] is String) mensaje = d['mensaje'] as String;
    } on FormatException {
      // cuerpo no JSON
    }
    return ErrorApi(r.statusCode, _codigo(r), mensaje);
  }

  String _codigo(http.Response r) {
    try {
      final d = jsonDecode(r.body);
      if (d is Map && d['codigo'] is String) return d['codigo'] as String;
    } on FormatException {
      // cuerpo no JSON
    }
    return 'http_${r.statusCode}';
  }
}
