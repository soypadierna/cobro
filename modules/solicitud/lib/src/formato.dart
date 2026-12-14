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
