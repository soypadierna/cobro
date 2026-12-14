import 'dart:convert';

import 'package:cobro_core/cobro_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const configPrueba = BuildConfig(
  serverUrl: 'https://api.prueba.test',
  tenantSlug: 'demo',
  appName: 'Cobro Prueba',
  logoAsset: 'assets/branding/logo.png',
  moneda: Moneda(codigo: 'COP', decimales: 0),
);

/// Servidor falso: cada ruta "METODO /ruta" responde con una función.
class ServidorFalso {
  final Map<String, http.Response Function(http.Request)> rutas = {};
  final List<http.Request> recibidas = [];

  void en(String clave, http.Response Function(http.Request) f) => rutas[clave] = f;

  MockClient get cliente => MockClient((req) async {
        recibidas.add(req);
        final f = rutas['${req.method} ${req.url.path}'];
        if (f == null) return http.Response('{"codigo":"no_encontrado"}', 404);
        return f(req);
      });
}

http.Response json(Object cuerpo, [int status = 200]) =>
    http.Response(jsonEncode(cuerpo), status, headers: {'content-type': 'application/json'});

Map<String, Object?> meJson({List<String> permisos = const ['usuarios.ver']}) => {
      'usuario': {'id': 'u1', 'usuario': 'jefe', 'nombre': 'Jefe', 'rol': 'jefe'},
      'tenant': 'demo',
      'dispositivo_id': 'd1',
      'permisos': permisos,
      'modulos': ['clientes'],
    };
