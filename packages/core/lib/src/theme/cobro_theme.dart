import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Tema neutro de placeholder. El estilo visual definitivo (mockup) se aplicará cambiando
/// solo este archivo y tokens.dart; los módulos no se tocan.
const CobroTokens tokensBase = CobroTokens(
  colores: CobroColores(
    primario: Color(0xFF3D4A5C),
    sobrePrimario: Color(0xFFFFFFFF),
    secundario: Color(0xFF6B7A8F),
    fondo: Color(0xFFF5F6F8),
    superficie: Color(0xFFFFFFFF),
    texto: Color(0xFF1F2933),
    textoSecundario: Color(0xFF616E7C),
    borde: Color(0xFFD3D8DE),
    error: Color(0xFFB3261E),
    exito: Color(0xFF2E7D32),
    advertencia: Color(0xFFB26A00),
  ),
  espacios: CobroEspacios(xs: 4, s: 8, m: 16, l: 24, xl: 40),
  radios: CobroRadios(s: 4, m: 8, l: 16),
  tipografia: CobroTipografia(
    titulo: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, height: 1.25),
    subtitulo: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.3),
    cuerpo: TextStyle(fontSize: 15, fontWeight: FontWeight.w400, height: 1.4),
    etiqueta: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, height: 1.3),
    pequena: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, height: 1.3),
  ),
  medidas: CobroMedidas(icono: 20, iconoGrande: 48, anchoFormulario: 420, alturaBoton: 44),
);

/// Convierte "#RRGGBB" o "#AARRGGBB" en Color. Lanza FormatException si no es válido.
Color colorDesdeHex(String hex) {
  final limpio = hex.replaceFirst('#', '');
  if (!RegExp(r'^([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(limpio)) {
    throw FormatException('Color inválido: $hex');
  }
  return Color(int.parse(limpio.length == 6 ? 'FF$limpio' : limpio, radix: 16));
}

/// Construye el ThemeData de la app. [overridesColores] viene del yaml del cliente
/// (theme_overrides), ej. {'primario': '#0B5FFF'}.
ThemeData construirTemaCobro({Map<String, String> overridesColores = const {}}) {
  final desconocidas = overridesColores.keys.where((k) => !CobroColores.claves.contains(k));
  if (desconocidas.isNotEmpty) {
    throw ArgumentError('theme_overrides con claves desconocidas: ${desconocidas.join(', ')}');
  }
  final tokens = tokensBase.copyWith(
    colores: tokensBase.colores.copiarCon({
      for (final e in overridesColores.entries) e.key: colorDesdeHex(e.value),
    }),
  );
  final c = tokens.colores;
  final t = tokens.tipografia;
  final esquema = ColorScheme.fromSeed(seedColor: c.primario).copyWith(
    primary: c.primario,
    onPrimary: c.sobrePrimario,
    secondary: c.secundario,
    surface: c.superficie,
    onSurface: c.texto,
    error: c.error,
    outline: c.borde,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: c.fondo,
    textTheme: TextTheme(
      titleLarge: t.titulo.copyWith(color: c.texto),
      titleMedium: t.subtitulo.copyWith(color: c.texto),
      bodyMedium: t.cuerpo.copyWith(color: c.texto),
      bodySmall: t.pequena.copyWith(color: c.textoSecundario),
      labelLarge: t.etiqueta,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.primario,
      foregroundColor: c.sobrePrimario,
      titleTextStyle: t.subtitulo.copyWith(color: c.sobrePrimario),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: tokens.radios.bordeM),
      contentPadding: EdgeInsets.symmetric(horizontal: tokens.espacios.m, vertical: tokens.espacios.s),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: Size.fromHeight(tokens.medidas.alturaBoton),
        shape: RoundedRectangleBorder(borderRadius: tokens.radios.bordeM),
        textStyle: t.etiqueta,
      ),
    ),
    cardTheme: CardThemeData(
      color: c.superficie,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: tokens.radios.bordeL, side: BorderSide(color: c.borde)),
    ),
    extensions: [tokens],
  );
}
