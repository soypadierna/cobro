import 'package:cobro_core/cobro_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'almacen.dart';

/// Config del módulo para el cliente (llega en /me → config_modulos.solicitud).
@immutable
class ConfigSolicitud {
  const ConfigSolicitud({
    required this.metodos,
    required this.documentosRequeridos,
    required this.documentosOpcionales,
    required this.montoMinimo,
    required this.montoMaximo,
    required this.paisDocumento,
    this.paisTelefono = 'CO',
  });

  final List<String> metodos;
  final List<String> documentosRequeridos;
  final List<String> documentosOpcionales;
  final BigInt montoMinimo;
  final BigInt montoMaximo;
  final String paisDocumento;

  /// País por defecto del teléfono (modulos.solicitud.config.pais_telefono).
  final String paisTelefono;

  List<String> get tiposDocumento => [...documentosRequeridos, ...documentosOpcionales];

  /// Null si falta o es inválida (la app no permite crear solicitudes sin config).
  static ConfigSolicitud? desdeJson(Map<String, dynamic> j) {
    List<String>? lista(String k) => (j[k] as List<dynamic>?)?.map((e) => e.toString()).toList();
    final metodos = lista('metodos');
    final req = lista('documentos_requeridos');
    final min = j['monto_minimo'];
    final max = j['monto_maximo'];
    if (metodos == null || metodos.isEmpty || req == null || min is! num || max is! num) return null;
    return ConfigSolicitud(
      metodos: metodos,
      documentosRequeridos: req,
      documentosOpcionales: lista('documentos_opcionales') ?? const [],
      montoMinimo: BigInt.from(min),
      montoMaximo: BigInt.from(max),
      paisDocumento: (j['pais_documento'] as String?) ?? 'CO',
      paisTelefono: (j['pais_telefono'] as String?) ?? (j['pais_documento'] as String?) ?? 'CO',
    );
  }
}

/// Resultado de "Enviar a revisión".
enum ResultadoEnvio { enviada, pendienteEnvio }

/// Arma el cuerpo de envío desde las tablas locales (también lo usa el sync).
Map<String, Object?> envioJson(SolicitudLocal s, List<DocumentoLocal> docs) => {
      'id': s.id,
      'cedula': s.cedula,
      'telefono': s.telefono,
      'nombres': s.nombres,
      'apellidos': s.apellidos,
      'fecha_nacimiento': s.fechaNacimiento,
      'monto_solicitado': s.montoSolicitado?.toString(),
      'metodo': s.metodo,
      'fiador_cliente_id': s.fiadorClienteId,
      'nota': (s.nota?.trim().isEmpty ?? true) ? null : s.nota!.trim(),
      'consentimiento': {
        'aceptado': true,
        'at': s.consentimientoAt?.toUtc().toIso8601String(),
        'version': s.consentimientoVersion,
      },
      'documentos': [for (final d in docs) d.aJsonEnvio()],
    };

/// Sube los documentos que falten (PUT idempotente por id).
Future<void> subirDocumentos(AlmacenSolicitudes almacen, ClienteApi api, List<DocumentoLocal> docs) async {
  for (final d in docs) {
    if (d.subido || d.contenido == null) continue;
    await api.enviarArchivo('PUT', '/m/solicitud/documentos/${d.id}', d.contenido!, nombre: '${d.id}.jpg', mime: 'image/jpeg');
    await almacen.marcarSubido(d.id);
  }
}

class ServicioSolicitudesApp {
  ServicioSolicitudesApp({required this.almacen, required this.api, required this.motor});

  final AlmacenSolicitudes almacen;
  final ClienteApi api;
  final MotorSync motor;

  /// Envía en línea; sin conexión, la deja en el outbox (pendiente_envio).
  /// Los errores de validación del servidor (ErrorApi 4xx) se propagan para mostrarlos.
  Future<ResultadoEnvio> enviar(String id, {required bool reenvio}) async {
    final s = (await almacen.obtener(id))!;
    final docs = await almacen.documentos(id);
    final accion = reenvio ? 'reenviar' : 'enviar';
    try {
      await subirDocumentos(almacen, api, docs);
      final r = reenvio
          ? await api.post('/m/solicitud/solicitudes/$id/reenviar', envioJson(s, docs))
          : await api.post('/m/solicitud/solicitudes', envioJson(s, docs));
      await almacen.aplicarServidor(id,
          estado: r['estado'] as String, version: r['version'] as int, motivo: r['motivo'] as String?);
      await almacen.borrarImagenes(id);
      return ResultadoEnvio.enviada;
    } on ErrorConexion {
      // Sin conexión: al outbox. Los datos se arman al sincronizar desde las tablas del módulo.
      await motor.encolar(
        modulo: 'solicitud',
        entidad: 'solicitud',
        entidadId: id,
        operacion: 'upsert',
        datos: {'accion': accion},
      );
      await almacen.cambiarEstado(id, EstadoLocal.pendienteEnvio, accion: accion);
      return ResultadoEnvio.pendienteEnvio;
    }
  }
}

/// Participación del módulo en el sync del core (ver ParticipanteSync).
class ParticipanteSolicitudes implements ParticipanteSync {
  @override
  String get modulo => 'solicitud';

  @override
  Future<Map<String, Object?>?> prepararEnvio(BaseLocal base, ClienteApi api, OutboxData op) async {
    final almacen = AlmacenSolicitudes(base);
    final s = await almacen.obtener(op.entidadId);
    if (s == null) return null;
    final docs = await almacen.documentos(s.id);
    // Primero los documentos (idempotente por UUIDv7), luego la operación.
    await subirDocumentos(almacen, api, docs);
    return {'accion': s.accion ?? 'enviar', 'solicitud': envioJson(s, docs)};
  }

  @override
  Future<void> alResolver(BaseLocal base, OutboxData op, Map<String, dynamic> resultado) async {
    final almacen = AlmacenSolicitudes(base);
    if (resultado['estado'] == 'aplicada') {
      // El estado real (enviada o devuelta) llega enseguida por /sync/pull.
      await almacen.aplicarServidor(op.entidadId, estado: EstadoLocal.enviada, version: resultado['version'] as int);
      await almacen.borrarImagenes(op.entidadId);
    } else {
      await almacen.cambiarEstado(op.entidadId, EstadoLocal.errorEnvio, motivo: resultado['motivo'] as String?);
    }
  }

  @override
  Future<void> alRecibir(BaseLocal base, Map<String, dynamic> cambio) async {
    if (cambio['entidad'] != 'solicitud' || cambio['datos'] == null) return;
    final d = cambio['datos'] as Map<String, dynamic>;
    BigInt? big(Object? v) => v == null ? null : BigInt.parse(v.toString());
    await AlmacenSolicitudes(base).aplicarServidor(
      cambio['entidad_id'] as String,
      estado: d['estado'] as String,
      version: (d['version'] as num).toInt(),
      montoSolicitado: big(d['monto_solicitado']),
      montoAprobado: big(d['monto_aprobado']),
      motivo: d['motivo'] as String?,
    );
  }
}

/// Servicio con la sesión actual (null sin sesión o sin base local).
final servicioSolicitudesProvider = Provider<ServicioSolicitudesApp?>((ref) {
  final motor = ref.watch(motorSyncProvider);
  if (motor == null) return null;
  return ServicioSolicitudesApp(almacen: AlmacenSolicitudes(motor.base), api: motor.api, motor: motor);
});

final configSolicitudProvider = Provider<ConfigSolicitud?>((ref) {
  final s = ref.watch(sesionProvider);
  return s == null ? null : ConfigSolicitud.desdeJson(s.configDe('solicitud'));
});
