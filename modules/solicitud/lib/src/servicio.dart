import 'package:cobro_core/cobro_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'almacen.dart';
import 'formato.dart';
import 'textos.dart';

/// Config del módulo para el cliente (llega en /me → config_modulos.solicitud).
@immutable
class ConfigSolicitud {
  const ConfigSolicitud({
    required this.metodos,
    required this.identificaciones,
    required this.documentosOpcionales,
    required this.montoMinimo,
    required this.montoMaximo,
    required this.paisDocumento,
    required this.paisTelefono,
    this.metodoPorDefecto,
    this.maxFiadores = 1,
    this.notasRapidas = const [],
    this.consentimientoVersion = versionConsentimiento,
    this.consentimientoTexto = TextosSolicitud.consentimiento,
  });

  /// Fiadores que admite una solicitud (max_fiadores, ADR-024).
  final int maxFiadores;

  /// Frases que se agregan a la nota con un toque (notas_rapidas).
  final List<String> notasRapidas;

  /// Texto legal que se muestra antes de enviar y su versión (se guarda con la solicitud).
  final String consentimientoVersion;
  final String consentimientoTexto;

  final List<String> metodos;

  /// Método preseleccionado (modulos.solicitud.config.metodo_por_defecto); siempre uno de [metodos].
  final String? metodoPorDefecto;

  /// Tipo de identificación -> imágenes requeridas (p. ej. dimex: solo el frente). ADR-019.
  /// En orden canónico ([ordenIdentificaciones]): el primero es el tipo por defecto.
  final Map<String, List<String>> identificaciones;

  /// Orden de los tipos conocidos. La config llega de un jsonb, que no conserva el orden de las
  /// claves ("dimex" saldría antes que "cedula").
  static const ordenIdentificaciones = ['cedula', 'dimex'];
  final List<String> documentosOpcionales;
  final BigInt montoMinimo;
  final BigInt montoMaximo;
  final String paisDocumento;

  /// País por defecto del teléfono (modulos.solicitud.config.pais_telefono).
  final String paisTelefono;

  /// Imágenes requeridas para un tipo de identificación (el primero admitido si no se conoce).
  List<String> requeridos(String? identificacion) =>
      identificaciones[identificacion] ?? identificaciones.values.firstOrNull ?? const [];

  /// Imágenes de identificación de cualquier tipo (frente, reverso).
  List<String> get documentosIdentificacion => {for (final v in identificaciones.values) ...v}.toList();

  List<String> get tiposDocumento => [...documentosIdentificacion, ...documentosOpcionales];

  /// Null si falta o es inválida (la app no permite crear solicitudes sin config).
  static ConfigSolicitud? desdeJson(Map<String, dynamic> j) {
    List<String>? lista(String k) => (j[k] as List<dynamic>?)?.map((e) => e.toString()).toList();
    final metodos = lista('metodos');
    final ids = j['identificaciones'];
    final min = j['monto_minimo'];
    final max = j['monto_maximo'];
    final paisDocumento = j['pais_documento'];
    final paisTelefono = j['pais_telefono'];
    // Sin valores fijos en la app: el servidor entrega la config completa (con sus defectos, ADR-022).
    if (metodos == null ||
        metodos.isEmpty ||
        ids is! Map ||
        ids.isEmpty ||
        min is! num ||
        max is! num ||
        paisDocumento is! String ||
        paisTelefono is! String) {
      return null;
    }
    int orden(String k) {
      final i = ordenIdentificaciones.indexOf(k);
      return i < 0 ? ordenIdentificaciones.length : i;
    }

    final claves = [for (final k in ids.keys) k.toString()]..sort((a, b) => orden(a).compareTo(orden(b)));
    return ConfigSolicitud(
      metodos: metodos,
      identificaciones: {
        for (final k in claves)
          if (ids[k] is List) k: [for (final t in ids[k] as List) t.toString()],
      },
      documentosOpcionales: lista('documentos_opcionales') ?? const [],
      montoMinimo: BigInt.from(min),
      montoMaximo: BigInt.from(max),
      paisDocumento: paisDocumento,
      paisTelefono: paisTelefono,
      // Uno que no esté en la lista no se usa (el backend ya lo rechaza al aplicar la config).
      metodoPorDefecto: metodos.contains(j['metodo_por_defecto']) ? j['metodo_por_defecto'] as String : null,
      // Un servidor anterior a ADR-024 no los manda: un fiador y el texto que traía la app.
      maxFiadores: (j['max_fiadores'] as num?)?.toInt() ?? 1,
      notasRapidas: lista('notas_rapidas') ?? const [],
      consentimientoVersion: j['consentimiento_version'] as String? ?? versionConsentimiento,
      consentimientoTexto: j['consentimiento_texto'] as String? ?? TextosSolicitud.consentimiento,
    );
  }
}

/// Resultado de "Enviar a revisión".
enum ResultadoEnvio { enviada, pendienteEnvio }

/// Arma el cuerpo de envío desde las tablas locales (también lo usa el sync).
Map<String, Object?> envioJson(SolicitudLocal s, List<DocumentoLocal> docs) => {
      'id': s.id,
      'tipo_identificacion': s.tipoIdentificacion,
      'cedula': s.cedula,
      'telefono': s.telefono,
      'nombres': s.nombres,
      'apellidos': s.apellidos,
      'fecha_nacimiento': s.fechaNacimiento,
      'monto_solicitado': s.montoSolicitado?.toString(),
      'metodo': s.metodo,
      'fiadores': [for (final f in s.fiadores) f.id],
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

  /// ¿Otra solicitud activa con esta [cedula]? Primero las pendientes de envío de este equipo y
  /// luego el servidor (la cédula va en el cuerpo, nunca en la URL). null: no se pudo saber (sin
  /// conexión); el servidor lo vuelve a validar al recibirla (`solicitud_duplicada`).
  Future<bool?> cedulaActiva(String cedula, {required String propia}) async {
    final limpia = cedulaLimpia(cedula);
    final locales = await almacen.listar();
    if (locales.any((s) => s.id != propia && s.estado == EstadoLocal.pendienteEnvio && cedulaLimpia(s.cedula) == limpia)) {
      return true;
    }
    try {
      final r = await api.post('/m/solicitud/cedula-activa', {'cedula': limpia, 'excluir': propia});
      return r['activa'] == true;
    } on ErrorConexion {
      return null;
    } on ErrorApi {
      return null;
    }
  }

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
