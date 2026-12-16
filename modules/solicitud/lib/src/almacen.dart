
import 'dart:convert';

import 'package:cobro_core/cobro_core.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

/// Estados locales. Los del servidor más: borrador, pendiente_envio (en el outbox) y
/// error_envio (el servidor rechazó la operación de sync).
abstract final class EstadoLocal {
  static const borrador = 'borrador';
  static const pendienteEnvio = 'pendiente_envio';
  static const errorEnvio = 'error_envio';
  static const devuelta = 'devuelta';
  static const enviada = 'enviada';
}

/// Fiador de una solicitud (ADR-024): el id del cliente y, para mostrarlo sin conexión, su nombre y
/// cédula.
@immutable
class FiadorLocal {
  const FiadorLocal({required this.id, required this.nombre, this.cedula = ''});
  final String id;
  final String nombre;
  final String cedula;

  Map<String, String> aJson() => {'id': id, 'nombre': nombre, 'cedula': cedula};
  static FiadorLocal desdeJson(Map<String, dynamic> j) =>
      FiadorLocal(id: j['id'] as String, nombre: j['nombre'] as String? ?? '', cedula: j['cedula'] as String? ?? '');

  @override
  bool operator ==(Object other) =>
      other is FiadorLocal && other.id == id && other.nombre == nombre && other.cedula == cedula;
  @override
  int get hashCode => Object.hash(id, nombre, cedula);
}

/// Tipos de teléfono (ADR-027). El primero de la lista es el principal.
abstract final class TiposTelefono {
  static const movil = 'movil';
  static const todos = ['movil', 'casa', 'trabajo', 'referencia', 'otro'];
}

/// Teléfono de una solicitud (ADR-027): tipo y número. En E.164 al enviar; en un borrador puede ir
/// incompleto (prefijo + dígitos).
@immutable
class TelefonoLocal {
  const TelefonoLocal({required this.tipo, required this.numero});
  final String tipo;
  final String numero;

  Map<String, String> aJson() => {'tipo': tipo, 'numero': numero};
  static TelefonoLocal desdeJson(Map<String, dynamic> j) =>
      TelefonoLocal(tipo: j['tipo'] as String? ?? TiposTelefono.movil, numero: j['numero'] as String? ?? '');

  @override
  bool operator ==(Object other) => other is TelefonoLocal && other.tipo == tipo && other.numero == numero;
  @override
  int get hashCode => Object.hash(tipo, numero);
}

@immutable
class SolicitudLocal {
  const SolicitudLocal({
    required this.id,
    required this.estado,
    this.accion,
    this.clienteId,
    this.cedula = '',
    this.telefonos = const [],
    this.tipoIdentificacion = 'cedula',
    this.nombres = '',
    this.apellidos = '',
    this.fechaNacimiento,
    this.montoSolicitado,
    this.montoAprobado,
    this.metodo,
    this.fiadores = const [],
    this.nota,
    this.consentimientoAt,
    this.consentimientoVersion,
    this.motivo,
    this.version,
    required this.creado,
    required this.actualizado,
  });

  final String id;
  final String estado;

  /// 'enviar' | 'reenviar' mientras esté en el outbox.
  final String? accion;
  final String? clienteId;
  final String cedula;

  /// En orden; el primero es el principal (ADR-027).
  final List<TelefonoLocal> telefonos;

  /// 'cedula' | 'dimex' (ADR-019): define las imágenes requeridas.
  final String tipoIdentificacion;
  final String nombres;
  final String apellidos;

  /// AAAA-MM-DD
  final String? fechaNacimiento;
  final BigInt? montoSolicitado;
  final BigInt? montoAprobado;
  final String? metodo;
  /// En orden (ADR-024).
  final List<FiadorLocal> fiadores;
  final String? nota;
  final DateTime? consentimientoAt;
  final String? consentimientoVersion;
  final String? motivo;
  final int? version;
  final DateTime creado;
  final DateTime actualizado;

  String get nombreCompleto => '$nombres $apellidos'.trim();

  /// Los borradores anteriores a ADR-027 guardaban un solo teléfono (móvil) en su columna.
  static List<TelefonoLocal> _telefonos(QueryRow r) {
    final json = r.data['telefonos'] as String?;
    if (json != null) {
      return [for (final t in jsonDecode(json) as List<dynamic>) TelefonoLocal.desdeJson(t as Map<String, dynamic>)];
    }
    final uno = r.read<String?>('telefono');
    return uno == null ? const [] : [TelefonoLocal(tipo: TiposTelefono.movil, numero: uno)];
  }

  /// Los borradores anteriores a ADR-024 guardaban un solo fiador en sus propias columnas.
  static List<FiadorLocal> _fiadores(QueryRow r) {
    final json = r.data['fiadores'] as String?;
    if (json != null) {
      return [for (final f in jsonDecode(json) as List<dynamic>) FiadorLocal.desdeJson(f as Map<String, dynamic>)];
    }
    final id = r.read<String?>('fiador_cliente_id');
    return id == null ? const [] : [FiadorLocal(id: id, nombre: r.read<String?>('fiador_nombre') ?? id)];
  }

  static SolicitudLocal desdeFila(QueryRow r) {
    BigInt? big(String c) => r.read<String?>(c) == null ? null : BigInt.parse(r.read<String>(c));
    DateTime? fecha(String c) => r.read<String?>(c) == null ? null : DateTime.parse(r.read<String>(c));
    return SolicitudLocal(
      id: r.read<String>('id'),
      estado: r.read<String>('estado'),
      accion: r.read<String?>('accion'),
      clienteId: r.read<String?>('cliente_id'),
      cedula: r.read<String>('cedula'),
      telefonos: _telefonos(r),
      tipoIdentificacion: r.read<String?>('tipo_identificacion') ?? 'cedula',
      nombres: r.read<String>('nombres'),
      apellidos: r.read<String>('apellidos'),
      fechaNacimiento: r.read<String?>('fecha_nacimiento'),
      montoSolicitado: big('monto_solicitado'),
      montoAprobado: big('monto_aprobado'),
      metodo: r.read<String?>('metodo'),
      fiadores: _fiadores(r),
      nota: r.read<String?>('nota'),
      consentimientoAt: fecha('consentimiento_at'),
      consentimientoVersion: r.read<String?>('consentimiento_version'),
      motivo: r.read<String?>('motivo'),
      version: r.read<int?>('version'),
      creado: DateTime.parse(r.read<String>('creado')),
      actualizado: DateTime.parse(r.read<String>('actualizado')),
    );
  }
}

@immutable
class DocumentoLocal {
  const DocumentoLocal({
    required this.id,
    required this.solicitudId,
    required this.tipo,
    required this.origen,
    required this.sha256,
    this.capturadoAt,
    this.ocrConfianza,
    this.gpsLat,
    this.gpsLon,
    this.gpsPrecision,
    this.contenido,
    this.miniatura,
    this.subido = false,
    this.orden = 0,
  });

  final String id;
  final String solicitudId;
  final String tipo;
  final String origen;
  final String sha256;
  final DateTime? capturadoAt;
  final double? ocrConfianza;
  final double? gpsLat;
  final double? gpsLon;
  final double? gpsPrecision;

  /// JPEG comprimido (BLOB dentro de SQLCipher). Se borra cuando el servidor confirma.
  final Uint8List? contenido;
  final Uint8List? miniatura;
  final bool subido;
  final int orden;

  DocumentoLocal conTipo(String t) => DocumentoLocal(
        id: id,
        solicitudId: solicitudId,
        tipo: t,
        origen: origen,
        sha256: sha256,
        capturadoAt: capturadoAt,
        ocrConfianza: ocrConfianza,
        gpsLat: gpsLat,
        gpsLon: gpsLon,
        gpsPrecision: gpsPrecision,
        contenido: contenido,
        miniatura: miniatura,
        subido: subido,
        orden: orden,
      );

  Map<String, Object?> aJsonEnvio() => {
        'id': id,
        'tipo': tipo,
        'origen': origen,
        'capturado_at': capturadoAt?.toUtc().toIso8601String(),
        'sha256': sha256,
        'ocr_confianza': ocrConfianza,
        'gps': gpsLat == null || gpsLon == null ? null : {'lat': gpsLat, 'lon': gpsLon, 'precision_m': gpsPrecision},
      };

  static DocumentoLocal desdeFila(QueryRow r) => DocumentoLocal(
        id: r.read<String>('id'),
        solicitudId: r.read<String>('solicitud_id'),
        tipo: r.read<String>('tipo'),
        origen: r.read<String>('origen'),
        sha256: r.read<String>('sha256'),
        capturadoAt: r.read<String?>('capturado_at') == null ? null : DateTime.parse(r.read<String>('capturado_at')),
        ocrConfianza: r.read<double?>('ocr_confianza'),
        gpsLat: r.read<double?>('gps_lat'),
        gpsLon: r.read<double?>('gps_lon'),
        gpsPrecision: r.read<double?>('gps_precision'),
        contenido: r.read<Uint8List?>('contenido'),
        miniatura: r.read<Uint8List?>('miniatura'),
        subido: r.read<int>('subido') == 1,
        orden: r.read<int>('orden'),
      );
}

/// Tablas propias del módulo dentro de la base local cifrada (SQLCipher). Las imágenes van
/// como BLOB: nunca como archivos sueltos.
class AlmacenSolicitudes {
  AlmacenSolicitudes(this.base);
  final BaseLocal base;

  static final _listas = Expando<Future<void>>();

  Future<void> asegurar() => _listas[base] ??= _crear();

  Future<void> _crear() async {
    await base.customStatement('''
      CREATE TABLE IF NOT EXISTS sol_solicitudes (
        id TEXT PRIMARY KEY, estado TEXT NOT NULL, accion TEXT, cliente_id TEXT,
        cedula TEXT NOT NULL DEFAULT '', nombres TEXT NOT NULL DEFAULT '', apellidos TEXT NOT NULL DEFAULT '',
        fecha_nacimiento TEXT, monto_solicitado TEXT, monto_aprobado TEXT, metodo TEXT,
        fiador_cliente_id TEXT, fiador_nombre TEXT, nota TEXT, consentimiento_at TEXT, consentimiento_version TEXT,
        motivo TEXT, version INTEGER, creado TEXT NOT NULL, actualizado TEXT NOT NULL)''');
    await base.customStatement('''
      CREATE TABLE IF NOT EXISTS sol_documentos (
        id TEXT PRIMARY KEY, solicitud_id TEXT NOT NULL, tipo TEXT NOT NULL, origen TEXT NOT NULL,
        capturado_at TEXT, sha256 TEXT NOT NULL, ocr_confianza REAL, gps_lat REAL, gps_lon REAL, gps_precision REAL,
        contenido BLOB, miniatura BLOB, subido INTEGER NOT NULL DEFAULT 0, orden INTEGER NOT NULL DEFAULT 0)''');
    await base.customStatement('CREATE INDEX IF NOT EXISTS sol_documentos_sol ON sol_documentos (solicitud_id, orden)');
    // Columnas agregadas después de la primera versión de la tabla.
    final columnas = await base.customSelect('PRAGMA table_info(sol_solicitudes)').get();
    if (!columnas.any((c) => c.read<String>('name') == 'telefono')) {
      await base.customStatement('ALTER TABLE sol_solicitudes ADD COLUMN telefono TEXT');
    }
    if (!columnas.any((c) => c.read<String>('name') == 'tipo_identificacion')) {
      await base.customStatement("ALTER TABLE sol_solicitudes ADD COLUMN tipo_identificacion TEXT NOT NULL DEFAULT 'cedula'");
    }
    // Varios fiadores (ADR-024): JSON [{id, nombre, cedula}]. fiador_cliente_id queda para leer
    // borradores anteriores y se vacía al guardar.
    if (!columnas.any((c) => c.read<String>('name') == 'fiadores')) {
      await base.customStatement('ALTER TABLE sol_solicitudes ADD COLUMN fiadores TEXT');
    }
    // Varios teléfonos (ADR-027): JSON [{tipo, numero}]. telefono queda para leer borradores
    // anteriores y se vacía al guardar.
    if (!columnas.any((c) => c.read<String>('name') == 'telefonos')) {
      await base.customStatement('ALTER TABLE sol_solicitudes ADD COLUMN telefonos TEXT');
    }
  }

  Future<List<SolicitudLocal>> listar() async {
    await asegurar();
    final r = await base.customSelect('SELECT * FROM sol_solicitudes ORDER BY actualizado DESC').get();
    return r.map(SolicitudLocal.desdeFila).toList();
  }

  Future<SolicitudLocal?> obtener(String id) async {
    await asegurar();
    final r = await base.customSelect('SELECT * FROM sol_solicitudes WHERE id = ?', variables: [Variable(id)]).getSingleOrNull();
    return r == null ? null : SolicitudLocal.desdeFila(r);
  }

  Future<List<DocumentoLocal>> documentos(String solicitudId) async {
    await asegurar();
    final r = await base.customSelect('SELECT * FROM sol_documentos WHERE solicitud_id = ? ORDER BY orden, id',
        variables: [Variable(solicitudId)]).get();
    return r.map(DocumentoLocal.desdeFila).toList();
  }

  Future<void> guardar(SolicitudLocal s) async {
    await asegurar();
    final ahora = DateTime.now().toUtc().toIso8601String();
    await base.customInsert(
      '''INSERT INTO sol_solicitudes (id, estado, accion, cliente_id, cedula, nombres, apellidos, fecha_nacimiento,
           monto_solicitado, monto_aprobado, metodo, fiador_cliente_id, fiador_nombre, nota, consentimiento_at,
           consentimiento_version, motivo, version, creado, actualizado, telefono, tipo_identificacion, fiadores,
           telefonos)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT (id) DO UPDATE SET estado = excluded.estado, accion = excluded.accion,
           cliente_id = excluded.cliente_id, cedula = excluded.cedula, nombres = excluded.nombres,
           apellidos = excluded.apellidos, fecha_nacimiento = excluded.fecha_nacimiento,
           monto_solicitado = excluded.monto_solicitado, monto_aprobado = excluded.monto_aprobado,
           metodo = excluded.metodo, fiador_cliente_id = excluded.fiador_cliente_id,
           fiador_nombre = excluded.fiador_nombre, nota = excluded.nota,
           consentimiento_at = excluded.consentimiento_at, consentimiento_version = excluded.consentimiento_version,
           motivo = excluded.motivo, version = excluded.version, actualizado = excluded.actualizado,
           telefono = excluded.telefono, tipo_identificacion = excluded.tipo_identificacion,
           fiadores = excluded.fiadores, telefonos = excluded.telefonos''',
      variables: [
        Variable(s.id),
        Variable(s.estado),
        Variable(s.accion),
        Variable(s.clienteId),
        Variable(s.cedula),
        Variable(s.nombres),
        Variable(s.apellidos),
        Variable(s.fechaNacimiento),
        Variable(s.montoSolicitado?.toString()),
        Variable(s.montoAprobado?.toString()),
        Variable(s.metodo),
        const Variable<String>(null),
        const Variable<String>(null),
        Variable(s.nota),
        Variable(s.consentimientoAt?.toUtc().toIso8601String()),
        Variable(s.consentimientoVersion),
        Variable(s.motivo),
        Variable(s.version),
        Variable(s.creado.toUtc().toIso8601String()),
        Variable(ahora),
        const Variable<String>(null),
        Variable(s.tipoIdentificacion),
        Variable(jsonEncode([for (final f in s.fiadores) f.aJson()])),
        Variable(jsonEncode([for (final t in s.telefonos) t.aJson()])),
      ],
    );
  }

  /// Estado que llega del servidor (respuesta en línea o /sync/pull). Crea la fila si no existe
  /// (p. ej. la solicitud se creó desde otro equipo).
  Future<void> aplicarServidor(
    String id, {
    required String estado,
    required int version,
    BigInt? montoSolicitado,
    BigInt? montoAprobado,
    String? motivo,
  }) async {
    await asegurar();
    final ahora = DateTime.now().toUtc().toIso8601String();
    await base.customInsert(
      '''INSERT INTO sol_solicitudes (id, estado, monto_solicitado, monto_aprobado, motivo, version, creado, actualizado)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT (id) DO UPDATE SET estado = excluded.estado, monto_aprobado = excluded.monto_aprobado,
           motivo = excluded.motivo, version = excluded.version, actualizado = excluded.actualizado,
           accion = NULL, monto_solicitado = COALESCE(excluded.monto_solicitado, sol_solicitudes.monto_solicitado)
         WHERE sol_solicitudes.version IS NULL OR sol_solicitudes.version <= excluded.version''',
      variables: [
        Variable(id),
        Variable(estado),
        Variable(montoSolicitado?.toString()),
        Variable(montoAprobado?.toString()),
        Variable(motivo),
        Variable(version),
        Variable(ahora),
        Variable(ahora),
      ],
    );
  }

  Future<void> cambiarEstado(String id, String estado, {String? accion, String? motivo}) async {
    await asegurar();
    await base.customUpdate(
      'UPDATE sol_solicitudes SET estado = ?, accion = ?, motivo = ?, actualizado = ? WHERE id = ?',
      variables: [Variable(estado), Variable(accion), Variable(motivo), Variable(DateTime.now().toUtc().toIso8601String()), Variable(id)],
    );
  }

  Future<void> guardarDocumento(DocumentoLocal d) async {
    await asegurar();
    await base.customInsert(
      '''INSERT OR REPLACE INTO sol_documentos (id, solicitud_id, tipo, origen, capturado_at, sha256, ocr_confianza,
           gps_lat, gps_lon, gps_precision, contenido, miniatura, subido, orden)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
      variables: [
        Variable(d.id),
        Variable(d.solicitudId),
        Variable(d.tipo),
        Variable(d.origen),
        Variable(d.capturadoAt?.toUtc().toIso8601String()),
        Variable(d.sha256),
        Variable(d.ocrConfianza),
        Variable(d.gpsLat),
        Variable(d.gpsLon),
        Variable(d.gpsPrecision),
        Variable(d.contenido),
        Variable(d.miniatura),
        Variable(d.subido ? 1 : 0),
        Variable(d.orden),
      ],
    );
  }

  Future<void> quitarDocumento(String id) async {
    await asegurar();
    await base.customStatement('DELETE FROM sol_documentos WHERE id = ?', [id]);
  }

  Future<void> marcarSubido(String id) async {
    await base.customUpdate('UPDATE sol_documentos SET subido = 1 WHERE id = ?', variables: [Variable(id)]);
  }

  /// El servidor confirmó la solicitud: se borran las imágenes locales.
  Future<void> borrarImagenes(String solicitudId) async {
    await asegurar();
    await base.customUpdate(
      'UPDATE sol_documentos SET contenido = NULL, miniatura = NULL, subido = 1 WHERE solicitud_id = ?',
      variables: [Variable(solicitudId)],
    );
  }

  Future<void> eliminar(String solicitudId) async {
    await asegurar();
    await base.customStatement('DELETE FROM sol_documentos WHERE solicitud_id = ?', [solicitudId]);
    await base.customStatement('DELETE FROM sol_solicitudes WHERE id = ?', [solicitudId]);
  }
}
