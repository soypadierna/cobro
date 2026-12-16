import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../formato.dart' show identificacionValida;

/// Campos que se intentan extraer de un documento de identidad.
enum CampoDocumento { cedula, nombres, apellidos, fechaNacimiento }

/// De dónde salió un valor: código de barras, zona MRZ u OCR del texto.
enum FuenteExtraccion { codigo, mrz, ocr }

/// Lado del carnet que muestra una imagen.
enum LadoDocumento { frente, reverso }

/// Tipos de identificación que reconocen los extractores (claves de `identificaciones` en la
/// config del módulo).
abstract final class TiposIdentificacion {
  /// Cédula nacional (CO: Registraduría; CR: Tribunal Supremo de Elecciones).
  static const cedula = 'cedula';

  /// Documento de identidad migratorio para extranjeros de Costa Rica (DGME).
  static const dimex = 'dimex';
}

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

/// Tope de un valor leído solo por OCR, sin dígito de control: siempre se pide revisarlo...
const _topeOcr = 0.79;

/// ...salvo que dos pasadas distintas del OCR lean lo mismo.
const _consenso = 0.85;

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

/// Lectura del OCR sobre una versión de la imagen (el servidor hace varias: gris, umbral
/// adaptativo y CLAHE).
@immutable
class PasadaOcr {
  const PasadaOcr(this.nombre, this.lineas, this.confianza);
  final String nombre;
  final List<LineaOcr> lineas;
  final double? confianza;
}

/// Lo que se leyó de una imagen (ML Kit en el equipo o el servicio OCR del servidor).
@immutable
class LecturaDocumento {
  const LecturaDocumento({
    this.codigos = const [],
    this.lineas = const [],
    this.confianza,
    this.pasadas = const [],
    this.rostro,
  });
  final List<CodigoLeido> codigos;
  final List<LineaOcr> lineas;

  /// Confianza media del OCR (null si el motor no la da).
  final double? confianza;

  /// Pasadas del OCR (servidor). Vacío = una sola: [lineas].
  final List<PasadaOcr> pasadas;

  /// Rostro más grande de la imagen (la foto del carnet), en píxeles; null si no hay.
  final RectanguloRostro? rostro;

  String get texto => lineas.map((l) => l.texto).join('\n');

  /// Una lectura por pasada (cada una con los códigos de la imagen).
  List<LecturaDocumento> get porPasada => pasadas.isEmpty
      ? [this]
      : [for (final p in pasadas) LecturaDocumento(codigos: codigos, lineas: p.lineas, confianza: p.confianza)];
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

/// Lo extraído de una imagen: campos, tipo de identificación y lado (null si no se reconocen).
@immutable
class ResultadoExtraccion {
  const ResultadoExtraccion({this.campos = const {}, this.identificacion, this.lado});
  final Map<CampoDocumento, ValorExtraido> campos;
  final String? identificacion;
  final LadoDocumento? lado;
}

/// Extrae datos de un documento de identidad de un país. Orden: código de barras / MRZ primero,
/// luego OCR + expresiones regulares. Cada pasada del OCR se extrae por separado y, por campo, gana
/// el valor de mayor confianza (con más confianza si dos pasadas leen lo mismo).
abstract class ExtractorDocumento {
  String get pais;

  /// Tipos de identificación que reconoce; el primero es el que se asume si no se reconoce.
  List<String> get identificaciones;

  /// Número de identificación con espacios para mostrarlo (nunca puntos ni guiones). Lo que no
  /// sean solo dígitos se devuelve tal cual.
  String formatear(String numero, String identificacion) {
    final limpio = numero.replaceAll(RegExp(r'[\s.\-]'), '');
    if (limpio.isEmpty || !RegExp(r'^\d+$').hasMatch(limpio)) return numero.trim();
    return formatearDigitos(limpio, identificacion);
  }

  @protected
  String formatearDigitos(String digitos, String identificacion);

  @protected
  ResultadoExtraccion extraerPasada(LecturaDocumento l);

  ResultadoExtraccion extraer(LecturaDocumento lectura) {
    final parciales = [for (final l in lectura.porPasada) extraerPasada(l)];
    final campos = <CampoDocumento, ValorExtraido>{};
    for (final campo in CampoDocumento.values) {
      final candidatos = [for (final p in parciales) ?p.campos[campo]];
      if (candidatos.isEmpty) continue;
      final mejor = candidatos.reduce((a, b) => b.confianza > a.confianza ? b : a);
      final iguales = candidatos.where((c) => claveComparacion(c.valor) == claveComparacion(mejor.valor));
      final confianza = iguales.length >= 2 && iguales.every((c) => c.confianza >= 0.4)
          ? math.max(mejor.confianza, _consenso)
          : mejor.confianza;
      // La MRZ no lleva tildes ni Ñ: si otra pasada leyó lo mismo con ellas (lo impreso), se usa esa.
      final valor = iguales.map((c) => c.valor).reduce((a, b) => _tildes(b) > _tildes(a) ? b : a);
      campos[campo] = ValorExtraido(valor, confianza, mejor.fuente);
    }
    final identificacion = _masComun([for (final p in parciales) ?p.identificacion]);
    return ResultadoExtraccion(
      campos: validarCampos(campos, pais: pais, tipo: identificacion ?? identificaciones.first),
      identificacion: identificacion,
      lado: _masComun([for (final p in parciales) ?p.lado]),
    );
  }
}

/// Confianza de un campo que no pasa su validación: queda dudoso (se pide revisar).
const confianzaInvalido = 0.4;

/// Validaciones cruzadas de lo extraído: un valor que no las pasa se marca dudoso, nunca se da
/// por bueno. Número con el formato del país y tipo; fecha real de una persona de 18 a 100 años;
/// nombres y apellidos solo con letras.
Map<CampoDocumento, ValorExtraido> validarCampos(
  Map<CampoDocumento, ValorExtraido> campos, {
  required String pais,
  required String tipo,
  DateTime? hoy,
}) {
  bool valido(CampoDocumento c, String v) => switch (c) {
        CampoDocumento.cedula => identificacionValida(v, pais: pais, tipo: tipo),
        CampoDocumento.fechaNacimiento => _fechaIsoValida(v, hoy ?? DateTime.now()),
        CampoDocumento.nombres || CampoDocumento.apellidos =>
          RegExp(r"^[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+(?:[ '\-][A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+)*$").hasMatch(v.trim()) &&
              !v.toUpperCase().split(RegExp(r"[ '\-]")).any(_sinEnie.contains),
      };
  return {
    for (final e in campos.entries)
      e.key: valido(e.key, e.value.valor)
          ? e.value
          : ValorExtraido(e.value.valor, math.min(e.value.confianza, confianzaInvalido), e.value.fuente),
  };
}

/// Apellidos que casi siempre llevan Ñ, escritos sin ella. La MRZ no tiene Ñ y ML Kit suele leer
/// la impresa como N: leídos así, se pide revisar (no se corrigen: "PENA" también existe).
const _sinEnie = {
  'NUNEZ', 'IBANEZ', 'PENA', 'MUNOZ', 'ZUNIGA', 'CASTANEDA', 'ORDONEZ', 'BOLANOS', 'AVENDANO', 'YANEZ',
  'MONTANO', 'PATINO', 'BRICENO', 'CARRENO', 'ACUNA', 'MUNIZ', 'PENALOZA', 'PENARANDA', 'SALDANA',
  'CEDENO', 'LONDONO', 'GUDINO', 'QUINONEZ', 'QUINONES', 'CASTANO', 'CABANAS', 'ORDUNA', 'MONTANEZ',
};

bool _fechaIsoValida(String iso, DateTime hoy) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso);
  return m != null && _fechaNacimientoValida(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!), hoy) != null;
}

/// Letras con tilde o Ñ (las que la MRZ pierde).
int _tildes(String s) {
  final base = sinTildes(s);
  final m = s.toUpperCase();
  var n = 0;
  for (var i = 0; i < m.length && i < base.length; i++) {
    if (m[i] != base[i]) n++;
  }
  return n;
}

String _grupos(String d, int n, {required bool desdeDerecha}) {
  final b = StringBuffer();
  for (var i = 0; i < d.length; i++) {
    final corte = desdeDerecha ? (d.length - i) % n == 0 : i % n == 0;
    if (i > 0 && corte) b.write(' ');
    b.write(d[i]);
  }
  return b.toString();
}

T? _masComun<T>(List<T> v) {
  if (v.isEmpty) return null;
  final cuenta = <T, int>{};
  for (final x in v) {
    cuenta[x] = (cuenta[x] ?? 0) + 1;
  }
  return cuenta.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

ExtractorDocumento extractorPara(String pais) => switch (pais) {
      'CR' => ExtractorCostaRica(),
      _ => ExtractorColombia(),
    };

/// Mayúsculas sin tildes (la MRZ no las tiene: PEÑA -> PENA). Conserva la longitud.
String sinTildes(String s) {
  const de = 'ÁÀÄÂÉÈËÊÍÌÏÎÓÒÖÔÚÙÜÛÑ';
  const a = 'AAAAEEEEIIIIOOOOUUUUN';
  final b = StringBuffer();
  for (final c in s.toUpperCase().split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : a[i]);
  }
  return b.toString();
}

/// Para comparar valores leídos: sin tildes, sin espacios ni signos.
String claveComparacion(String s) => sinTildes(s).replaceAll(RegExp(r'[^A-Z0-9]'), '');

// ---------------------------------------------------------------------------------------------
// MRZ TD1 (ICAO Doc 9303, parte 5): 3 líneas de 30 caracteres. Estándar internacional, se valida
// con los dígitos de control.
// ---------------------------------------------------------------------------------------------

@immutable
class Mrz {
  const Mrz({
    required this.pais,
    required this.apellidos,
    required this.nombres,
    required this.fechaNacimiento,
    required this.numeroDocumento,
    required this.compuestoValido,
    required this.nombresCompletos,
    required this.lineaNombres,
  });

  /// Estado emisor (p. ej. CRI, COL).
  final String pais;
  final String apellidos;
  final String nombres;

  /// AAAA-MM-DD
  final String fechaNacimiento;
  final String numeroDocumento;

  /// También cuadra el dígito de control compuesto. Si no, solo cuadran número y fecha (el OCR
  /// suele meter o perder un carácter en la zona opcional).
  final bool compuestoValido;

  /// La línea 3 termina en relleno: los nombres no están truncados a 30 caracteres.
  final bool nombresCompletos;

  /// La línea 3 tal como se leyó (para buscar su confianza).
  final String lineaNombres;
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

/// Confusiones típicas del OCR en campos que solo pueden ser dígitos.
const _comoDigito = {'O': '0', 'Q': '0', 'D': '0', 'I': '1', 'L': '1', 'Z': '2', 'S': '5', 'G': '6', 'B': '8'};
String _digitos(String s) => s.split('').map((c) => _comoDigito[c] ?? c).join();

/// Busca una MRZ TD1 en el texto y la valida. Null si no hay o los dígitos de control del número
/// o de la fecha de nacimiento fallan.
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
  final leidas = unidas.where((l) => l.length >= 26).toList();
  final candidatas = [for (final l in leidas) l.length >= 30 ? l.substring(0, 30) : l.padRight(30, '<')];
  for (var i = 0; i + 2 < candidatas.length; i++) {
    var (l1, l2, l3) = (candidatas[i], candidatas[i + 1], candidatas[i + 2]);
    final pais = l1.substring(2, 5);
    // Los dígitos de control y las fechas solo son dígitos; en Costa Rica el número también.
    l1 = pais == 'CRI'
        ? l1.substring(0, 5) + _digitos(l1.substring(5, 15)) + l1.substring(15)
        : l1.substring(0, 14) + _digitos(l1[14]) + l1.substring(15);
    l2 = _digitos(l2.substring(0, 7)) + l2[7] + _digitos(l2.substring(8, 15)) + l2.substring(15, 29) + _digitos(l2[29]);
    final numero = l1.substring(5, 14);
    final nacimiento = l2.substring(0, 6);
    if (!_control(numero, l1[14]) || !_control(nacimiento, l2[6])) continue;
    final compuesto = l1.substring(5, 30) + l2.substring(0, 7) + l2.substring(8, 15) + l2.substring(18, 29);
    final partes = l3.split('<<');
    final apellidos = partes.first.replaceAll('<', ' ').trim();
    final nombres = partes.length > 1 ? partes.sublist(1).join(' ').replaceAll('<', ' ').trim() : '';
    final yy = int.parse(nacimiento.substring(0, 2));
    final siglo = yy > ((hoy ?? DateTime.now()).year % 100) ? 1900 : 2000;
    return Mrz(
      pais: pais,
      apellidos: apellidos,
      nombres: nombres,
      fechaNacimiento: '${siglo + yy}-${nacimiento.substring(2, 4)}-${nacimiento.substring(4, 6)}',
      numeroDocumento: numero.replaceAll('<', ''),
      compuestoValido: _control(compuesto, l2[29]),
      // Completos solo si lo leído termina en relleno: una línea que acaba en letra está truncada
      // (o el OCR perdió un carácter y se rellenó aquí: tampoco se sabe si sigue).
      nombresCompletos: leidas[i + 2].endsWith('<'),
      lineaNombres: l3,
    );
  }
  return null;
}

/// Hay líneas con forma de MRZ (aunque no validen): la imagen es un reverso.
/// Lado de una imagen por su contenido: con código de barras o MRZ es el reverso; si no, lo que
/// diga el extractor del país (etiquetas del frente); si no, rostro y texto son el frente. El rostro
/// solo no basta: el reverso de la cédula de Costa Rica trae una foto pequeña.
LadoDocumento? ladoPorContenido(LecturaDocumento l, ResultadoExtraccion r) {
  if (l.codigos.isNotEmpty || l.porPasada.any(pareceMrz)) return LadoDocumento.reverso;
  if (r.lado != null) return r.lado;
  if (l.rostro != null && l.lineas.isNotEmpty) return LadoDocumento.frente;
  return null;
}

bool pareceMrz(LecturaDocumento l) => l.lineas.any(
      (x) =>
          RegExp(r'<{3,}').hasMatch(x.texto) ||
          RegExp(r'^[1I]?D[CG]R[1I]').hasMatch(x.texto.replaceAll(' ', '').toUpperCase()),
    );

// ---------------------------------------------------------------------------------------------
// Genérico: regex sobre el texto del OCR y de los códigos.
// ---------------------------------------------------------------------------------------------

const _meses = {
  'ENE': 1, 'FEB': 2, 'MAR': 3, 'ABR': 4, 'MAY': 5, 'JUN': 6,
  'JUL': 7, 'AGO': 8, 'SEP': 9, 'SET': 9, 'OCT': 10, 'NOV': 11, 'DIC': 12,
};

/// AAAA-MM-DD si la fecha existe y es de una persona de 18 a 100 años.
String? _fechaNacimientoValida(int d, int mes, int a, DateTime hoy) {
  final f = DateTime.utc(a, mes, d);
  if (f.day != d || f.month != mes || f.year != a) return null;
  final edad = hoy.year - a;
  if (edad < 18 || edad > 100) return null;
  return '$a-${mes.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
}

/// Fecha de nacimiento genérica: solo si en el texto hay exactamente una fecha plausible
/// (persona de 18 a 100 años). Confianza baja: siempre se pide revisar.
ValorExtraido? fechaGenerica(LecturaDocumento l, {DateTime? hoy}) {
  final ahora = hoy ?? DateTime.now();
  final fechas = <String>{};
  final re = RegExp(r'\b(\d{1,2})[\s/\-.]+(\d{1,2}|[A-Z]{3})[\s/\-.]+(\d{4})\b');
  for (final m in re.allMatches(l.texto.toUpperCase())) {
    final mes = int.tryParse(m[2]!) ?? _meses[m[2]!];
    if (mes == null) continue;
    final f = _fechaNacimientoValida(int.parse(m[1]!), mes, int.parse(m[3]!), ahora);
    if (f != null) fechas.add(f);
  }
  return fechas.length == 1 ? ValorExtraido(fechas.single, 0.5, FuenteExtraccion.ocr) : null;
}

double _confianzaLineaMrzNombres(LecturaDocumento l, String lineaNombres) {
  final prefijo = lineaNombres.replaceAll(RegExp(r'<+$'), '');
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

/// Nombres y apellidos de la MRZ. La línea 3 no tiene dígito de control: vale lo que el OCR de
/// esa línea (p. ej. Tesseract leyó "MARIA" como "MARTA").
void _nombresMrz(Mrz mrz, LecturaDocumento l, Map<CampoDocumento, ValorExtraido> r) {
  var cn = math.min(0.95, _confianzaLineaMrzNombres(l, mrz.lineaNombres));
  // Truncados a 30 caracteres: hay que completarlos (con lo impreso) o revisarlos.
  if (!mrz.nombresCompletos) cn = math.min(cn, 0.6);
  if (mrz.apellidos.isNotEmpty) r[CampoDocumento.apellidos] = ValorExtraido(mrz.apellidos, cn, FuenteExtraccion.mrz);
  if (mrz.nombres.isNotEmpty) r[CampoDocumento.nombres] = ValorExtraido(mrz.nombres, cn, FuenteExtraccion.mrz);
}

// ---------------------------------------------------------------------------------------------
// Etiquetas impresas (frente de la cédula de CR y DIMEX).
// ---------------------------------------------------------------------------------------------

const _particulas = {'DE', 'LA', 'DEL', 'LAS', 'LOS', 'DA', 'DO', 'DI', 'DU', 'EL', 'Y', 'E', 'MC', 'MAC', 'VAN', 'VON'};
final _letras = RegExp(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]');

/// Limpia un nombre leído por OCR: solo palabras en mayúsculas (sin la basura del fondo del
/// carnet). "lSABEL" -> "ISABEL" (l minúscula por I); "SOLANO=" -> "SOLANO"; "añera", "7", ".-"
/// fuera.
String limpiarNombre(String s) {
  final palabras = <String>[];
  for (var p in s.trim().split(RegExp(r'\s+'))) {
    // La I mayúscula pegada a la etiqueta ("Nombre:ISABEL") sale como ¡, | o !.
    p = p.replaceFirstMapped(RegExp(r'^[¡|!]([A-ZÁÉÍÓÚÜÑ]{2,})$'), (m) => 'I${m[1]}');
    while (p.isNotEmpty && !_letras.hasMatch(p[0])) {
      p = p.substring(1);
    }
    while (p.isNotEmpty && !_letras.hasMatch(p[p.length - 1])) {
      p = p.substring(0, p.length - 1);
    }
    if (p.length > 1 && p.startsWith('l') && p.substring(1) == p.substring(1).toUpperCase()) p = 'I${p.substring(1)}';
    if (p.isEmpty || p != p.toUpperCase() || !RegExp(r'^[A-ZÁÉÍÓÚÜÑ]+$').hasMatch(p)) continue;
    if (p.length < 3 && !_particulas.contains(p)) continue;
    palabras.add(p);
  }
  // Una partícula sola al final es basura del fondo ("ROJAS VARGAS Y").
  while (palabras.isNotEmpty && _particulas.contains(palabras.last)) {
    palabras.removeLast();
  }
  return palabras.join(' ');
}

/// Valor de una etiqueta: lo que sigue en la misma línea o, si no hay nada y [siguiente], la
/// línea siguiente.
ValorExtraido? _valorEtiqueta(LecturaDocumento l, RegExp etiqueta, {bool siguiente = true}) {
  final lineas = l.lineas;
  for (var i = 0; i < lineas.length; i++) {
    // sinTildes conserva la longitud: la posición vale para el texto original (con Ñ y tildes).
    final m = etiqueta.firstMatch(sinTildes(lineas[i].texto));
    if (m == null) continue;
    // El \W* de la etiqueta se come la I leída como ¡, | o !: se le devuelve al valor.
    var fin = m.end;
    while (fin > m.start && '¡|!'.contains(lineas[i].texto[fin - 1])) {
      fin--;
    }
    final resto = limpiarNombre(lineas[i].texto.substring(fin));
    if (resto.isNotEmpty) return ValorExtraido(resto, lineas[i].confianza ?? l.confianza ?? 0.5, FuenteExtraccion.ocr);
    if (siguiente && i + 1 < lineas.length) {
      final v = limpiarNombre(lineas[i + 1].texto);
      if (v.isNotEmpty) return ValorExtraido(v, lineas[i + 1].confianza ?? l.confianza ?? 0.5, FuenteExtraccion.ocr);
    }
  }
  return null;
}

/// Completa nombres de la MRZ (sin tildes, truncados a 30 caracteres) con lo impreso:
/// "LUIS FERNAN" + "LUIS FERNANDO" -> "LUIS FERNANDO". Una palabra impresa se usa solo si es la
/// de la MRZ (sin tildes: así recupera la Ñ) o, la última, si la continúa. Si no, manda la MRZ.
/// `completo`: la última palabra impresa es la de la MRZ o la continúa (la MRZ solo trunca la
/// última): confirma que el resultado no está truncado.
({String texto, bool completo}) completarConImpreso(String mrz, String impreso) {
  final m = mrz.split(' ');
  final p = impreso.split(' ');
  if (p.length != m.length) return (texto: mrz, completo: false);
  final r = <String>[];
  for (var i = 0; i < m.length; i++) {
    final s = sinTildes(p[i]);
    r.add(s == m[i] || (i == m.length - 1 && s.startsWith(m[i])) ? p[i] : m[i]);
  }
  return (texto: r.join(' '), completo: sinTildes(p.last).startsWith(m.last));
}

/// Colombia. Verificado: MRZ TD1 (estándar ICAO) para nombres y fecha de nacimiento.
/// Pendiente (sin documentos reales para verificar): el formato del PDF417 de la cédula amarilla
/// y del QR de la cédula digital, y en qué campo de la MRZ va el número de cédula. Por eso el
/// número sale de "OCR genérico + regex" y siempre se marca para revisión.
class ExtractorColombia extends ExtractorDocumento {
  @override
  String get pais => 'CO';

  @override
  List<String> get identificaciones => const [TiposIdentificacion.cedula];

  /// Miles desde la derecha: "1 234 567 890".
  @override
  String formatearDigitos(String d, String identificacion) => _grupos(d, 3, desdeDerecha: true);

  static final _cedula = RegExp(r'(?<![\d.])(\d{1,3}(?:\.\d{3}){1,3}|\d{6,10})(?![\d.])');

  @override
  ResultadoExtraccion extraerPasada(LecturaDocumento l) {
    final r = <CampoDocumento, ValorExtraido>{};
    final mrz = leerMrzTd1(l.texto);
    if (mrz != null) {
      _nombresMrz(mrz, l, r);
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
      for (final linea in l.lineas.where((x) => !x.texto.contains('<'))) {
        final m = _cedula.firstMatch(linea.texto);
        if (m == null) continue;
        final digitos = m[1]!.replaceAll('.', '');
        if (digitos.length < 6 || digitos.length > 10) continue;
        r[CampoDocumento.cedula] =
            ValorExtraido(digitos, (_confianzaLinea(l, m[1]!) * 0.9).clamp(0, _topeOcr), FuenteExtraccion.ocr);
        break;
      }
    }
    if (!r.containsKey(CampoDocumento.fechaNacimiento)) {
      final f = fechaGenerica(l);
      if (f != null) r[CampoDocumento.fechaNacimiento] = f;
    }
    return ResultadoExtraccion(
      campos: r,
      identificacion: r.isEmpty ? null : TiposIdentificacion.cedula,
      lado: mrz != null || pareceMrz(l) ? LadoDocumento.reverso : (r.isEmpty ? null : LadoDocumento.frente),
    );
  }
}

/// Costa Rica. Verificado con cédulas reales (frente y reverso) y el frente de un DIMEX:
/// - Cédula del TSE. Frente: número "1 2345 0678" y etiquetas "Nombre:", "1°Apellido:",
///   "2°Apellido:", "F. Nac: dd/mm/aaaa". Reverso: MRZ TD1 "IDCRI&lt;número de 9&gt;&lt;control&gt;..." (el
///   número de la MRZ es la cédula, protegido por su dígito de control) y "Nombre:" con el nombre
///   completo, que completa los nombres truncados de la MRZ y les devuelve la Ñ.
/// - DIMEX (DGME, extranjeros). Frente: "Apellidos" y "Nombre" con el valor en la línea
///   siguiente, "Documento No. <11 o 12 dígitos>" y "F.nac dd mm aaaa". Sin código ni MRZ: todo
///   es OCR y se pide revisar, salvo que dos pasadas lean lo mismo.
/// El QR del reverso de la cédula no se decodifica (contenido no documentado).
class ExtractorCostaRica extends ExtractorDocumento {
  @override
  String get pais => 'CR';

  @override
  List<String> get identificaciones => const [TiposIdentificacion.cedula, TiposIdentificacion.dimex];

  /// Cédula (9 dígitos): "1 1234 0567". DIMEX: de a 4 desde la izquierda, "1558 1234 5678".
  @override
  String formatearDigitos(String d, String identificacion) {
    if (identificacion == TiposIdentificacion.dimex) return _grupos(d, 4, desdeDerecha: false);
    if (d.length == 9) return '${d.substring(0, 1)} ${d.substring(1, 5)} ${d.substring(5)}';
    return d;
  }

  static final _cedula = RegExp(r'(?<![\d<])([1-9])[\s.\-]?(\d{4})[\s.\-]?(\d{4})(?![\d<])');
  static final _dimex = RegExp(r'(?<!\d)(1\d{10,11})(?!\d)');
  static final _esDimex = RegExp(r'MIGRACI|EXTRANJER|DGME|DIMEX|RESIDENTE|EXPEDIENTE');
  static final _esCedula = RegExp(r'TRIBUNAL|ELECCIONES|CEDULA DE IDENTIDAD|\dAPEL+I?DO\b|\d\W{1,2}APEL+I?DO\b');
  static final _nacimiento = RegExp(r'N[AE]C\W{0,3}(\d{2})\W?(\d{2})\W?(\d{4})');
  static final _fechaSinEtiqueta = RegExp(r'(?<!\d)(\d{2})[\s/.\-]?(\d{2})[\s/.\-]?(\d{4})(?!\d)');
  static final _vigencia = RegExp(r'VENC|VIGEN|EMISI|EXPEDI|CADUC');

  /// Cédula del QR del reverso: una URL de verificación del TSE con el número en `cedula`. Se lee
  /// aquí, en el equipo; la URL nunca se abre. Solo de ese emisor (otro QR no cuenta).
  static String? cedulaDeQr(List<CodigoLeido> codigos) {
    for (final c in codigos) {
      final u = Uri.tryParse(c.texto.trim());
      if (u == null || u.scheme != 'https' || !(u.host == 'tse.go.cr' || u.host.endsWith('.tse.go.cr'))) continue;
      final n = u.queryParameters['cedula'];
      if (n != null && RegExp(r'^[1-9]\d{8}$').hasMatch(n)) return n;
    }
    return null;
  }

  @override
  ResultadoExtraccion extraerPasada(LecturaDocumento l) {
    final r = <CampoDocumento, ValorExtraido>{};
    final texto = sinTildes(l.texto);
    final mrz = leerMrzTd1(l.texto);
    final qr = cedulaDeQr(l.codigos);
    final reverso = mrz != null || qr != null || pareceMrz(l);
    final dimex = qr == null && _esDimex.hasMatch(texto);
    final identificacion = dimex
        ? TiposIdentificacion.dimex
        : (qr != null || mrz?.pais == 'CRI' || _esCedula.hasMatch(texto) ? TiposIdentificacion.cedula : null);

    // Fecha: la de la MRZ (con dígito de control) o la de la etiqueta "Nac".
    if (mrz != null) {
      r[CampoDocumento.fechaNacimiento] = ValorExtraido(mrz.fechaNacimiento, 0.95, FuenteExtraccion.mrz);
    } else {
      for (final linea in l.lineas) {
        final m = _nacimiento.firstMatch(sinTildes(linea.texto));
        if (m == null) continue;
        final f = _fechaNacimientoValida(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), DateTime.now());
        if (f == null) continue;
        r[CampoDocumento.fechaNacimiento] =
            ValorExtraido(f, math.min(linea.confianza ?? l.confianza ?? 0.5, _topeOcr), FuenteExtraccion.ocr);
        break;
      }
      // El DIMEX la imprime sin etiqueta (en la línea de la nacionalidad), junto a la de emisión y
      // la de vencimiento: vale solo si es la única fecha de una persona de 18 a 100 años, fuera de
      // las líneas de vencimiento/emisión. Sin etiqueta, se pide revisar.
      if (!r.containsKey(CampoDocumento.fechaNacimiento)) {
        final fechas = <String, double>{};
        for (final linea in l.lineas) {
          final t = sinTildes(linea.texto);
          if (_vigencia.hasMatch(t)) continue;
          for (final m in _fechaSinEtiqueta.allMatches(t)) {
            final f = _fechaNacimientoValida(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), DateTime.now());
            if (f != null) fechas[f] = linea.confianza ?? l.confianza ?? 0.5;
          }
        }
        if (fechas.length == 1) {
          r[CampoDocumento.fechaNacimiento] = ValorExtraido(
            fechas.keys.single,
            math.min(fechas.values.single, 0.6),
            FuenteExtraccion.ocr,
          );
        }
      }
    }

    // Número: el del QR (código primero), el de la MRZ (dígito de control) o el impreso.
    final numeroMrz = mrz != null && mrz.pais == 'CRI' && RegExp(r'^[1-9]\d{8}$').hasMatch(mrz.numeroDocumento)
        ? mrz.numeroDocumento
        : null;
    if (qr != null) {
      // Si la MRZ dice otro número, alguno está mal: se pide revisar.
      r[CampoDocumento.cedula] =
          ValorExtraido(qr, numeroMrz == null || numeroMrz == qr ? 0.97 : 0.5, FuenteExtraccion.codigo);
    } else if (numeroMrz != null) {
      r[CampoDocumento.cedula] = ValorExtraido(numeroMrz, 0.95, FuenteExtraccion.mrz);
    } else {
      for (final linea in l.lineas.where((x) => !x.texto.contains('<'))) {
        final m = dimex ? _dimex.firstMatch(linea.texto) : _cedula.firstMatch(linea.texto);
        if (m == null) continue;
        r[CampoDocumento.cedula] = ValorExtraido(
          dimex ? m[1]! : '${m[1]}${m[2]}${m[3]}',
          ((linea.confianza ?? l.confianza ?? 0.5) * 0.9).clamp(0, _topeOcr),
          FuenteExtraccion.ocr,
        );
        break;
      }
    }

    // Nombres y apellidos.
    if (mrz != null) {
      _nombresMrz(mrz, l, r);
      // "Nombre:" del reverso = nombre completo (nombres + apellidos): completa la MRZ.
      final completo = _valorEtiqueta(l, RegExp(r'NO\w{0,3}RE\b\W*'), siguiente: false);
      final nApellidos = mrz.apellidos.split(' ').length;
      final palabras = completo?.valor.split(' ') ?? const <String>[];
      if (completo != null && mrz.nombres.isNotEmpty && palabras.length > nApellidos) {
        final corte = palabras.length - nApellidos;
        final nombres = completarConImpreso(mrz.nombres, palabras.sublist(0, corte).join(' '));
        final apellidos = completarConImpreso(mrz.apellidos, palabras.sublist(corte).join(' '));
        // Una línea 3 llena hasta el carácter 30 puede estar truncada: lo impreso lo confirma.
        final completos = mrz.nombresCompletos || nombres.completo;
        final cn = math.min(0.95, _confianzaLineaMrzNombres(l, mrz.lineaNombres));
        final c = completos ? cn : math.min(cn, 0.6);
        r[CampoDocumento.nombres] = ValorExtraido(nombres.texto, c, FuenteExtraccion.mrz);
        r[CampoDocumento.apellidos] = ValorExtraido(apellidos.texto, c, FuenteExtraccion.mrz);
      }
    } else if (!reverso) {
      final nombres = _valorEtiqueta(l, RegExp(r'NOMBRES?\b\W*'), siguiente: dimex);
      if (nombres != null) r[CampoDocumento.nombres] = nombres;
      if (dimex) {
        final apellidos = _valorEtiqueta(l, RegExp(r'APEL+I?DOS?\b\W*'));
        if (apellidos != null) r[CampoDocumento.apellidos] = apellidos;
      } else {
        // "1°Apellido:" y "2°Apellido:" (el OCR lee el ° como ”, " o nada).
        final primero = _valorEtiqueta(l, RegExp(r'1\W{0,2}APEL+I?DO\b\W*'), siguiente: false);
        final segundo = _valorEtiqueta(l, RegExp(r'2\W{0,2}APEL+I?DO\b\W*'), siguiente: false);
        final partes = [?primero, ?segundo];
        if (partes.isNotEmpty) {
          r[CampoDocumento.apellidos] = ValorExtraido(
            partes.map((p) => p.valor).join(' '),
            // Falta uno de los dos: se pide revisar y no le gana a una pasada que leyó ambos.
            partes.length == 2 ? partes.map((p) => p.confianza).reduce(math.min) : math.min(partes.single.confianza, 0.3),
            FuenteExtraccion.ocr,
          );
        }
      }
    }

    return ResultadoExtraccion(
      campos: r,
      identificacion: identificacion,
      lado: reverso ? LadoDocumento.reverso : (r.isNotEmpty || identificacion != null ? LadoDocumento.frente : null),
    );
  }
}
