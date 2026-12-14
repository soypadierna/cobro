import 'package:flutter/services.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

/// Teléfono del solicitante (ADR-018): se valida con los metadatos de libphonenumber por país y
/// se guarda en E.164. Países con bandera empaquetada en cobro_core.
const paisesTelefono = ['CO', 'CR'];

IsoCode _iso(String pais) => IsoCode.values.byName(pais.toUpperCase());

String _digitos(String texto) => texto.replaceAll(RegExp(r'\D'), '');

/// "+57", "+506".
String prefijoTelefono(String pais) => '+${PhoneNumber(isoCode: _iso(pais), nsn: '').countryCode}';

/// E.164 ("+50660000000") si el número es válido para el país; null si no.
String? telefonoE164(String pais, String texto) {
  final nsn = _digitos(texto);
  if (nsn.isEmpty) return null;
  final n = PhoneNumber(isoCode: _iso(pais), nsn: nsn);
  return n.isValid() ? n.international : null;
}

/// País y número nacional formateado desde un E.164 guardado (borrador o corrección).
/// En un borrador puede estar incompleto ("+506600"): se reconoce por el prefijo del país.
(String, String)? telefonoDesdeE164(String e164) {
  for (final pais in paisesTelefono) {
    final prefijo = prefijoTelefono(pais);
    if (!e164.startsWith(prefijo)) continue;
    final nsn = _digitos(e164.substring(prefijo.length));
    return (pais, nsn.isEmpty ? '' : FormateadorTelefono(pais).formatear(nsn));
  }
  return null;
}

/// Lo que se guarda en el borrador: prefijo + dígitos, aunque aún no sea válido.
String? telefonoBorrador(String pais, String texto) {
  final nsn = _digitos(texto);
  return nsn.isEmpty ? null : '${prefijoTelefono(pais)}$nsn';
}

/// Formatea el número nacional mientras se escribe ("6000 0000", "300 1234567").
class FormateadorTelefono extends TextInputFormatter {
  FormateadorTelefono(this.pais);
  final String pais;

  static const _maxDigitos = 12;

  String formatear(String texto) {
    var d = _digitos(texto);
    if (d.length > _maxDigitos) d = d.substring(0, _maxDigitos);
    if (d.isEmpty) return '';
    final t = PhoneNumber(isoCode: _iso(pais), nsn: d).format(format: PhoneNumberFormat.national);
    // formatNsn solo agrupa; si cambiara los dígitos, se deja sin formato.
    return _digitos(t) == d ? t : d;
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue anterior, TextEditingValue nuevo) {
    final texto = formatear(nuevo.text);
    return TextEditingValue(text: texto, selection: TextSelection.collapsed(offset: texto.length));
  }
}
