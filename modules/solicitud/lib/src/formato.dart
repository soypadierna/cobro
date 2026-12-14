/// Montos: enteros en la unidad mínima de la moneda del cliente (nunca double).
library;

String _agrupar(String digitos) {
  final b = StringBuffer();
  for (var i = 0; i < digitos.length; i++) {
    if (i > 0 && (digitos.length - i) % 3 == 0) b.write('.');
    b.write(digitos[i]);
  }
  return b.toString();
}

/// "COP 1.500.000" (decimales 0) o "CRC 1.500,50" (decimales 2).
String formatearMonto(BigInt minimo, {required String moneda, required int decimales}) {
  final negativo = minimo.isNegative;
  final s = minimo.abs().toString().padLeft(decimales + 1, '0');
  final entero = s.substring(0, s.length - decimales);
  final frac = decimales == 0 ? '' : ',${s.substring(s.length - decimales)}';
  return '${negativo ? '-' : ''}$moneda ${_agrupar(entero)}$frac';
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

String _soloDigitos(String s) => s.replaceAll(RegExp(r'\D'), '');

/// Cédula separada solo con espacios según el país del documento (nunca puntos ni guiones).
/// CR (9 dígitos): "1 1234 0567". CO: miles desde la derecha, "1 234 567 890".
/// Si no son solo dígitos (p. ej. DIMEX con letras) se devuelve tal cual.
String formatearCedula(String cedula, String pais) {
  final limpia = cedula.replaceAll(RegExp(r'[\s.\-]'), '');
  if (limpia.isEmpty || _soloDigitos(limpia) != limpia) return cedula.trim();
  if (pais == 'CR' && limpia.length == 9) {
    return '${limpia.substring(0, 1)} ${limpia.substring(1, 5)} ${limpia.substring(5)}';
  }
  if (pais == 'CR') return limpia;
  final b = StringBuffer();
  for (var i = 0; i < limpia.length; i++) {
    if (i > 0 && (limpia.length - i) % 3 == 0) b.write(' ');
    b.write(limpia[i]);
  }
  return b.toString();
}

/// La cédula como se envía y se compara: sin espacios, puntos ni guiones.
String cedulaLimpia(String cedula) => cedula.replaceAll(RegExp(r'[\s.\-]'), '');

const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sept', 'oct', 'nov', 'dic'];

/// "1988-03-14" → "14 mar 1988" (d MMM yyyy, español).
String fechaCorta(String iso) {
  final f = DateTime.tryParse(iso);
  return f == null ? iso : '${f.day} ${_meses[f.month - 1]} ${f.year}';
}

String fechaIso(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-${f.month.toString().padLeft(2, '0')}-${f.day.toString().padLeft(2, '0')}';
