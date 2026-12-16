/// Montos: enteros en la unidad mínima de la moneda del cliente (nunca double).
library;

import 'extraccion/extractor.dart';

String _agrupar(String digitos) {
  final b = StringBuffer();
  for (var i = 0; i < digitos.length; i++) {
    if (i > 0 && (digitos.length - i) % 3 == 0) b.write('.');
    b.write(digitos[i]);
  }
  return b.toString();
}

/// Símbolo de las monedas conocidas (código ISO 4217 de la config del cliente). Una moneda que no
/// esté aquí se muestra con su código.
const simbolosMoneda = {'CRC': '₡', 'COP': r'$', 'USD': r'$', 'EUR': '€'};

/// Lo que va antes del monto: "₡", "$" o el código y un espacio ("PEN ").
String prefijoMoneda(String moneda) => simbolosMoneda[moneda] ?? '$moneda ';

/// "₡1.500.000" (CRC, decimales 0), "$1.500.000" (COP) o "PEN 1.500,50" (decimales 2).
String formatearMonto(BigInt minimo, {required String moneda, required int decimales}) {
  final negativo = minimo.isNegative;
  final s = minimo.abs().toString().padLeft(decimales + 1, '0');
  final entero = s.substring(0, s.length - decimales);
  final frac = decimales == 0 ? '' : ',${s.substring(s.length - decimales)}';
  return '${negativo ? '-' : ''}${prefijoMoneda(moneda)}${_agrupar(entero)}$frac';
}

/// Lo que el usuario escribe (unidades enteras, con o sin puntos) → unidad mínima.
BigInt? montoDesdeTexto(String texto, {required int decimales}) {
  final d = texto.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.isEmpty || d.length > 15) return null;
  return BigInt.parse(d) * BigInt.from(10).pow(decimales);
}

/// Formato de miles mientras se escribe.
String agruparMiles(String texto) {
  final d = texto.replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^0+(?=\d)'), '');
  return d.isEmpty ? '' : _agrupar(d);
}

/// "17/05/1990" → "1990-05-17" (null si no es una fecha válida).
String? fechaIsoDesde(String ddmmaaaa) {
  final m = RegExp(r'^\s*(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4})\s*$').firstMatch(ddmmaaaa);
  if (m == null) return null;
  final (d, mes, a) = (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  final f = DateTime.utc(a, mes, d);
  if (f.year != a || f.month != mes || f.day != d) return null;
  return '${a.toString().padLeft(4, '0')}-${mes.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
}

String fechaDdMmAaaa(String iso) {
  final p = iso.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
}

/// Número de identificación con espacios según el país y el tipo: lo define el extractor de cada
/// país (CR cédula "1 1234 0567", CR DIMEX "1558 1234 5678", CO "1 234 567 890").
String formatearCedula(String cedula, String pais, {String tipo = TiposIdentificacion.cedula}) =>
    extractorPara(pais).formatear(cedula, tipo);

/// La cédula como se envía y se compara: sin espacios, puntos ni guiones.
String cedulaLimpia(String cedula) => cedula.replaceAll(RegExp(r'[\s.\-]'), '');

/// Formato del número de identificación según país y tipo (el mismo que valida el servidor,
/// ADR-019). CR cédula: 9 dígitos sin cero inicial. CR DIMEX: 11 o 12 dígitos que empiezan en 1.
/// CO cédula: 6 a 10 dígitos.
bool identificacionValida(String numero, {required String pais, required String tipo}) {
  final n = numero.replaceAll(RegExp(r'[^0-9A-Za-z]'), '');
  final formato = switch ((pais, tipo)) {
    ('CR', 'dimex') => RegExp(r'^1\d{10,11}$'),
    ('CR', _) => RegExp(r'^[1-9]\d{8}$'),
    _ => RegExp(r'^\d{6,10}$'),
  };
  return formato.hasMatch(n);
}

const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sept', 'oct', 'nov', 'dic'];

/// "1988-03-14" → "14 mar 1988" (d MMM yyyy, español).
String fechaCorta(String iso) {
  final f = DateTime.tryParse(iso);
  return f == null ? iso : '${f.day} ${_meses[f.month - 1]} ${f.year}';
}

String fechaIso(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';

/// Nombre en forma de título ("MARÍA FERNANDA DE LA O" -> "María Fernanda de la O"). Las
/// partículas (de, del, la, las, los, y) quedan en minúscula salvo al inicio.
String nombrePropio(String s) {
  const particulas = {'de', 'del', 'la', 'las', 'los', 'y'};
  final palabras = s.trim().toLowerCase().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  return [
    for (var i = 0; i < palabras.length; i++)
      i > 0 && particulas.contains(palabras[i])
          ? palabras[i]
          : palabras[i].split('-').map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1)).join('-'),
  ].join(' ');
}
