import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Campos que se intentan extraer de un documento de identidad.
enum CampoDocumento { cedula, nombres, apellidos, fechaNacimiento }

/// De dónde salió un valor: código de barras, zona MRZ u OCR del texto.
enum FuenteExtraccion { codigo, mrz, ocr }

@immutable
class ValorExtraido {
  const ValorExtraido(this.valor, this.confianza, this.fuente);
  final String valor;

  /// 0..1. Por debajo de [umbralConfianza] la UI marca el campo para revisión.
  final double confianza;
  final FuenteExtraccion fuente;
}

/// Por debajo de esto, el campo se marca como dudoso.
const umbralConfianza = 0.8;

@immutable
class CodigoLeido {
  const CodigoLeido(this.formato, this.texto);

  /// 'PDF417', 'QRCode', ...
  final String formato;
  final String texto;
}

@immutable
class LineaOcr {
  const LineaOcr(this.texto, this.confianza);
  final String texto;
  final double? confianza;
}

/// Lo que se leyó de una imagen (ML Kit en Android o el servicio OCR del servidor).
@immutable
class LecturaDocumento {
  const LecturaDocumento({this.codigos = const [], this.lineas = const [], this.confianza, this.rostro});
  final List<CodigoLeido> codigos;
  final List<LineaOcr> lineas;

  /// Confianza media del OCR (null si el motor no la da).
  final double? confianza;

  /// Rostro más grande de la imagen (la foto del carnet), en píxeles; null si no hay.
  final RectanguloRostro? rostro;

  String get texto => lineas.map((l) => l.texto).join('\n');
}

/// Caja de un rostro en píxeles de la imagen leída.
@immutable
class RectanguloRostro {
  const RectanguloRostro(this.x, this.y, this.ancho, this.alto);
  final int x;
  final int y;
  final int ancho;
  final int alto;

  static RectanguloRostro? desdeJson(Object? j) {
    if (j is! Map) return null;
    final v = [j['x'], j['y'], j['ancho'], j['alto']];
    if (v.any((e) => e is! num)) return null;
    return RectanguloRostro(
      (v[0]! as num).round(),
      (v[1]! as num).round(),
      (v[2]! as num).round(),
      (v[3]! as num).round(),
    );
  }
}

/// Extrae datos de un documento de identidad de un país. Orden: código de barras / MRZ primero,
/// luego OCR + expresiones regulares. Los formatos no verificados con documentos reales quedan
/// como "OCR genérico + regex de número de cédula" (ver docs/modules/solicitud.md).
abstract class ExtractorDocumento {
  String get pais;
  Map<CampoDocumento, ValorExtraido> extraer(LecturaDocumento lectura);
}

ExtractorDocumento extractorPara(String pais) => switch (pais) {
      'CR' => ExtractorCostaRica(),
      _ => ExtractorColombia(),
    };

// ---------------------------------------------------------------------------------------------
// MRZ TD1 (ICAO Doc 9303, parte 5): 3 líneas de 30 caracteres. Estándar internacional, se valida
// con los dígitos de control. Se usa solo para nombres y fecha de nacimiento (campos estándar).
// ---------------------------------------------------------------------------------------------

@immutable
class Mrz {
  const Mrz({required this.apellidos, required this.nombres, required this.fechaNacimiento, required this.numeroDocumento});
  final String apellidos;
  final String nombres;

  /// AAAA-MM-DD
  final String fechaNacimiento;
  final String numeroDocumento;
}

int _valorMrz(String c) {
  final u = c.codeUnitAt(0);
  if (u >= 48 && u <= 57) return u - 48;
  if (u >= 65 && u <= 90) return u - 55;
  return 0; // '<'
}

/// Dígito de control ICAO 9303 (pesos 7, 3, 1).
int digitoControlMrz(String s) {
  const pesos = [7, 3, 1];
  var suma = 0;
  for (var i = 0; i < s.length; i++) {
    suma += _valorMrz(s[i]) * pesos[i % 3];
  }
  return suma % 10;
}

bool _control(String campo, String digito) => RegExp(r'^\d$').hasMatch(digito) && digitoControlMrz(campo) == int.parse(digito);

/// Busca una MRZ TD1 en el texto y la valida. Null si no hay o los dígitos de control fallan.
Mrz? leerMrzTd1(String texto, {DateTime? hoy}) {
  final alfabeto = RegExp(r'^[A-Z0-9<]+$');
  final normalizadas = texto
      .split('\n')
      .map((l) => l.toUpperCase().replaceAll(' ', '').replaceAll('«', '<'))
      .where((l) => l.isNotEmpty && alfabeto.hasMatch(l))
      .toList();
  // El OCR suele partir una línea de la MRZ en el relleno ("I<UTO...<<<<<<" + "<<<<<<"):
  // se unen fragmentos contiguos si caben en 30. Los dígitos de control siguen validando.
  final unidas = <String>[];
  for (final l in normalizadas) {
    if (unidas.isNotEmpty &&
        unidas.last.length < 30 &&
        unidas.last.length + l.length <= 30 &&
        (unidas.last.endsWith('<') || l.startsWith('<'))) {
      unidas[unidas.length - 1] = unidas.last + l;
    } else {
      unidas.add(l);
    }
  }
  final candidatas = unidas
      .where((l) => l.length >= 26)
      .map((l) => l.length >= 30 ? l.substring(0, 30) : l.padRight(30, '<'))
      .toList();
  for (var i = 0; i + 2 < candidatas.length; i++) {
    final (l1, l2, l3) = (candidatas[i], candidatas[i + 1], candidatas[i + 2]);
    final numero = l1.substring(5, 14);
    final nacimiento = l2.substring(0, 6);
    if (!_control(numero, l1[14]) || !_control(nacimiento, l2[6])) continue;
    final compuesto = l1.substring(5, 30) + l2.substring(0, 7) + l2.substring(8, 15) + l2.substring(18, 29);
    if (!_control(compuesto, l2[29])) continue;
    final partes = l3.split('<<');
    final apellidos = partes.first.replaceAll('<', ' ').trim();
    final nombres = partes.length > 1 ? partes.sublist(1).join(' ').replaceAll('<', ' ').trim() : '';
    final yy = int.parse(nacimiento.substring(0, 2));
    final siglo = yy > ((hoy ?? DateTime.now()).year % 100) ? 1900 : 2000;
    return Mrz(
      apellidos: apellidos,
      nombres: nombres,
      fechaNacimiento: '${siglo + yy}-${nacimiento.substring(2, 4)}-${nacimiento.substring(4, 6)}',
      numeroDocumento: numero.replaceAll('<', ''),
    );
  }
  return null;
}

// ---------------------------------------------------------------------------------------------
// Genérico: regex sobre el texto del OCR y de los códigos.
// ---------------------------------------------------------------------------------------------

const _meses = {
  'ENE': 1, 'FEB': 2, 'MAR': 3, 'ABR': 4, 'MAY': 5, 'JUN': 6,
  'JUL': 7, 'AGO': 8, 'SEP': 9, 'SET': 9, 'OCT': 10, 'NOV': 11, 'DIC': 12,
};

/// Fecha de nacimiento genérica: solo si en el texto hay exactamente una fecha plausible
/// (persona de 18 a 100 años). Confianza baja: siempre se pide revisar.
ValorExtraido? fechaGenerica(LecturaDocumento l, {DateTime? hoy}) {
  final ahora = hoy ?? DateTime.now();
  final fechas = <String>{};
  final re = RegExp(r'\b(\d{1,2})[\s/\-.]+(\d{1,2}|[A-Z]{3})[\s/\-.]+(\d{4})\b');
  for (final m in re.allMatches(l.texto.toUpperCase())) {
    final d = int.parse(m[1]!);
    final mes = int.tryParse(m[2]!) ?? _meses[m[2]!];
    final a = int.parse(m[3]!);
    if (mes == null) continue;
    final f = DateTime.utc(a, mes, d);
    if (f.day != d || f.month != mes) continue;
    final edad = ahora.year - a;
    if (edad < 18 || edad > 100) continue;
    fechas.add('$a-${mes.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}');
  }
  return fechas.length == 1 ? ValorExtraido(fechas.single, 0.5, FuenteExtraccion.ocr) : null;
}

double _confianzaLineaMrzNombres(LecturaDocumento l, String apellidos) {
  final prefijo = apellidos.replaceAll(' ', '<');
  for (final linea in l.lineas) {
    final t = linea.texto.toUpperCase().replaceAll(' ', '').replaceAll('«', '<');
    if (t.contains('<') && t.startsWith(prefijo)) return linea.confianza ?? l.confianza ?? 0.5;
  }
  return l.confianza ?? 0.5;
}

double _confianzaLinea(LecturaDocumento l, String fragmento) {
  for (final linea in l.lineas) {
    if (linea.texto.contains(fragmento)) return linea.confianza ?? l.confianza ?? 0.5;
  }
  return l.confianza ?? 0.5;
}

/// Colombia. Verificado: MRZ TD1 (estándar ICAO) para nombres y fecha de nacimiento.
/// Pendiente (sin documentos reales para verificar): el formato del PDF417 de la cédula amarilla
/// y del QR de la cédula digital, y en qué campo de la MRZ va el número de cédula. Por eso el
/// número sale de "OCR genérico + regex" y siempre se marca para revisión.
class ExtractorColombia implements ExtractorDocumento {
  @override
  String get pais => 'CO';

  static final _cedula = RegExp(r'(?<![\d.])(\d{1,3}(?:\.\d{3}){1,3}|\d{6,10})(?![\d.])');

  @override
  Map<CampoDocumento, ValorExtraido> extraer(LecturaDocumento l) {
    final r = <CampoDocumento, ValorExtraido>{};
    final mrz = leerMrzTd1(l.texto);
    if (mrz != null) {
      // La línea de nombres de la MRZ no tiene dígito de control: vale lo que el OCR de esa línea
      // (p. ej. Tesseract leyó "MARIA" como "MARTA"). La fecha sí está protegida.
      final cn = math.min(0.95, _confianzaLineaMrzNombres(l, mrz.apellidos));
      if (mrz.apellidos.isNotEmpty) r[CampoDocumento.apellidos] = ValorExtraido(mrz.apellidos, cn, FuenteExtraccion.mrz);
      if (mrz.nombres.isNotEmpty) r[CampoDocumento.nombres] = ValorExtraido(mrz.nombres, cn, FuenteExtraccion.mrz);
      r[CampoDocumento.fechaNacimiento] = ValorExtraido(mrz.fechaNacimiento, 0.95, FuenteExtraccion.mrz);
    }
    // Número de cédula: primero en los códigos (formato no verificado: confianza baja), luego OCR.
    for (final c in l.codigos) {
      final m = RegExp(r'(?<!\d)\d{6,10}(?!\d)').firstMatch(c.texto);
      if (m != null) {
        r[CampoDocumento.cedula] = ValorExtraido(m[0]!, 0.6, FuenteExtraccion.codigo);
        break;
      }
    }
    if (!r.containsKey(CampoDocumento.cedula)) {
      final lineasMrz = mrz == null ? const <String>{} : l.texto.split('\n').where((x) => x.contains('<')).toSet();
      for (final linea in l.lineas.where((x) => !lineasMrz.contains(x.texto))) {
        final m = _cedula.firstMatch(linea.texto);
        if (m == null) continue;
        final digitos = m[1]!.replaceAll('.', '');
        if (digitos.length < 6 || digitos.length > 10) continue;
        r[CampoDocumento.cedula] = ValorExtraido(digitos, (_confianzaLinea(l, m[1]!) * 0.9).clamp(0, 0.79), FuenteExtraccion.ocr);
        break;
      }
    }
    if (!r.containsKey(CampoDocumento.fechaNacimiento)) {
      final f = fechaGenerica(l);
      if (f != null) r[CampoDocumento.fechaNacimiento] = f;
    }
    return r;
  }
}

/// Costa Rica. Pendiente (sin documentos reales para verificar): el código de barras de la
/// cédula. Se usa "OCR genérico + regex de número de cédula" (9 dígitos, p. ej. 1-0234-0567).
class ExtractorCostaRica implements ExtractorDocumento {
  @override
  String get pais => 'CR';

  static final _cedula = RegExp(r'(?<!\d)([1-9])[\s\-]?(\d{4})[\s\-]?(\d{4})(?!\d)');

  @override
  Map<CampoDocumento, ValorExtraido> extraer(LecturaDocumento l) {
    final r = <CampoDocumento, ValorExtraido>{};
    final mrz = leerMrzTd1(l.texto);
    if (mrz != null) {
      // La línea de nombres de la MRZ no tiene dígito de control: vale lo que el OCR de esa línea
      // (p. ej. Tesseract leyó "MARIA" como "MARTA"). La fecha sí está protegida.
      final cn = math.min(0.95, _confianzaLineaMrzNombres(l, mrz.apellidos));
      if (mrz.apellidos.isNotEmpty) r[CampoDocumento.apellidos] = ValorExtraido(mrz.apellidos, cn, FuenteExtraccion.mrz);
      if (mrz.nombres.isNotEmpty) r[CampoDocumento.nombres] = ValorExtraido(mrz.nombres, cn, FuenteExtraccion.mrz);
      r[CampoDocumento.fechaNacimiento] = ValorExtraido(mrz.fechaNacimiento, 0.95, FuenteExtraccion.mrz);
    }
    for (final linea in l.lineas) {
      final m = _cedula.firstMatch(linea.texto);
      if (m == null) continue;
      r[CampoDocumento.cedula] =
          ValorExtraido('${m[1]}${m[2]}${m[3]}', (_confianzaLinea(l, m[0]!) * 0.9).clamp(0, 0.79), FuenteExtraccion.ocr);
      break;
    }
    if (!r.containsKey(CampoDocumento.fechaNacimiento)) {
      final f = fechaGenerica(l);
      if (f != null) r[CampoDocumento.fechaNacimiento] = f;
    }
    return r;
  }
}
