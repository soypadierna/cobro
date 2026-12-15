import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Familia tipográfica empaquetada en cobro_core (assets/fonts, licencia OFL). Nunca se
/// descarga en runtime.
const String familiaCobro = 'Figtree';
const String paqueteFuente = 'cobro_core';

TextStyle _estilo(double tamano, FontWeight peso, {double alto = 1.3, double tracking = 0}) => TextStyle(
  fontFamily: familiaCobro,
  package: paqueteFuente,
  fontSize: tamano,
  fontWeight: peso,
  height: alto,
  letterSpacing: tracking,
);

/// Sistema visual de Cobro (ADR-017). Cambiar el estilo = cambiar este archivo y tokens.dart;
/// los módulos no se tocan.
final CobroTokens tokensBase = CobroTokens(
  colores: const CobroColores(
    primario: Color(0xFF3B6BEB),
    sobrePrimario: Color(0xFFFFFFFF),
    fondo: Color(0xFFFFFFFF),
    superficie: Color(0xFFF6F6F7),
    texto: Color(0xFF111113),
    textoSecundario: Color(0xFF8E8E93),
    textoTerciario: Color(0xFFB4B4B9),
    // Saturación 81.5 % (la del primario), luminosidad ajustada a contraste ≥ 4.5:1.
    error: Color(0xFFD70015),
    exito: Color(0xFF1E7A46),
    advertencia: Color(0xFFA45F11),
    advertenciaIndicador: Color(0xFFC77700),
    avisoFondo: Color(0xFFFFF3DC),
    iconoSecundario: Color(0xFF8E8E93),
    linea: Color(0xFFE5E5EA),
    lineaCampo: Color(0xFFE2E2E6),
    avatarFondo: Color(0xFFE3E8F0),
    avatarIcono: Color(0xFFAEB7C5),
    textoDeshabilitado: Color(0xFF9A9AA0),
    velo: Color(0x9E000000), // negro al 62 %
    sombra: Color(0x33000000),
    botonCirculo: Color(0xFFE3E3E8),
    chevron: Color(0xFFC4C4C8),
    buscador: Color(0xFFEEEEF0),
    avatarDegradado: Color(0xFFCDD5E1),
    botonSobreImagen: Color(0x73000000), // negro al 45 %
  ),
  espacios: const CobroEspacios(
    xs: 4,
    s: 8,
    sm: 12,
    m: 16,
    l: 24,
    xl: 32,
    margenPantalla: 24,
    pantallaArriba: 28,
    pantallaAbajo: 32,
    fila: 14,
    modal: 18,
    bloqueTexto: 22,
    perfilAbajo: 26,
    textoGrupo: 6,
    montoArriba: 30,
  ),
  radios: const CobroRadios(
    s: 8, m: 16, tarjeta: 24, botonIcono: 28, bloque: 20, miniatura: 18, botonCarga: 26,
    menu: 14, modalGrande: 28, miniaturaFila: 12, buscador: 12,
  ),
  tipografia: CobroTipografia(
    tituloPantalla: _estilo(32, FontWeight.w800, alto: 1.1, tracking: -0.5),
    titulo: _estilo(22, FontWeight.w700, alto: 1.2, tracking: -0.3),
    subtitulo: _estilo(17, FontWeight.w600),
    cuerpo: _estilo(17, FontWeight.w400, alto: 1.35),
    secundario: _estilo(15, FontWeight.w400, alto: 1.35),
    etiqueta: _estilo(17, FontWeight.w600),
    pequena: _estilo(13, FontWeight.w500),
    destacado: _estilo(17, FontWeight.w700, alto: 1.25),
    seccionPequena: _estilo(15, FontWeight.w700),
    cuerpoMenor: _estilo(16, FontWeight.w400),
    nota: _estilo(14, FontWeight.w400),
    boton: _estilo(17, FontWeight.w600),
    tituloBarra: _estilo(17, FontWeight.w700),
    tituloModal: _estilo(28, FontWeight.w800, alto: 1.15, tracking: -0.3),
    subtituloModal: _estilo(22, FontWeight.w400, alto: 1.25),
    fila: _estilo(16, FontWeight.w400),
    legal: _estilo(13, FontWeight.w400, alto: 1.45),
    montoGrande: _estilo(48, FontWeight.w800, alto: 1.1, tracking: -1),
    chip: _estilo(14, FontWeight.w600),
    textoLargo: _estilo(17, FontWeight.w400, alto: 1.4),
  ),
  medidas: const CobroMedidas(
    icono: 24,
    iconoGrande: 48,
    botonIcono: 56,
    anchoFormulario: 480,
    alturaBoton: 50,
    alturaCampo: 64,
    alturaFila: 56,
    miniatura: 48,
    barraNav: 44,
    barraNavTexto: 90,
    botonNav: 32,
    botonCirculo: 28,
    iconoCirculo: 13,
    iconoNav: 16,
    iconoChevron: 13,
    fila: 46,
    filaOpcion: 56,
    filaPersona: 60,
    filaResultado: 62,
    filaDocumento: 68,
    avatarPerfil: 144,
    avatarFila: 36,
    miniaturaFila: 48,
    buscador: 40,
    anchoMenu: 220,
    punto: 8,
    banderaFila: 18,
    alturaNota: 200,
    margenModalGrande: 54,
  ),
  efectos: const CobroEfectos(
    duracionModal: Duration(milliseconds: 480),
    curvaModal: Cubic(0.32, 0.72, 0, 1),
    duracionFundido: Duration(milliseconds: 200),
    escalaFondoModal: 0.92,
    desplazamientoFondoModal: 14,
    radioModal: 20,
    anchoModal: 480,
    fondoModal: Color(0xFF000000),
    veloModal: Color(0x2E000000), // negro al 18 %
    asaModal: Color(0xFFD5D5DA),
    anchoAsa: 38,
    altoAsa: 5,
    analisisInicio: Color(0xFF3B6BEB),
    analisisFin: Color(0xFF8B5CF6),
    duracionBarrido: Duration(milliseconds: 1600),
    duracionGiro: Duration(milliseconds: 2400),
    duracionResultado: Duration(milliseconds: 300),
    grosorBordeAnalisis: 2.5,
    duracionEntradaPerfil: Duration(milliseconds: 600),
    retardoEntradaPerfil: Duration(milliseconds: 180),
    escalaInicialPerfil: 0.5,
    duracionEnderezar: Duration(milliseconds: 700),
    duracionGiroCarga: Duration(milliseconds: 900),
    desenfoqueSobreImagen: 8,
    sombraMenu: Color(0x2E000000),
    fondoMenu: Color(0xF5FFFFFF),
    opacidadDeshabilitada: 0.45,
  ),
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
    colores: tokensBase.colores.copiarCon({for (final e in overridesColores.entries) e.key: colorDesdeHex(e.value)}),
  );
  final c = tokens.colores;
  final t = tokens.tipografia;
  final r = tokens.radios;
  final e = tokens.espacios;
  final m = tokens.medidas;
  final sinBorde = OutlineInputBorder(borderRadius: r.bordeTarjeta, borderSide: BorderSide.none);
  final esquema = ColorScheme.fromSeed(seedColor: c.primario).copyWith(
    primary: c.primario,
    onPrimary: c.sobrePrimario,
    surface: c.fondo,
    onSurface: c.texto,
    onSurfaceVariant: c.textoSecundario,
    surfaceContainerLowest: c.fondo,
    surfaceContainerLow: c.superficie,
    surfaceContainer: c.superficie,
    surfaceContainerHigh: c.superficie,
    surfaceContainerHighest: c.superficie,
    surfaceTint: Colors.transparent,
    error: c.error,
    outline: c.textoTerciario,
    outlineVariant: c.superficie,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    fontFamily: 'packages/$paqueteFuente/$familiaCobro',
    scaffoldBackgroundColor: c.fondo,
    splashFactory: InkSparkle.splashFactory,
    textTheme: TextTheme(
      headlineMedium: t.tituloPantalla.copyWith(color: c.texto),
      titleLarge: t.titulo.copyWith(color: c.texto),
      titleMedium: t.subtitulo.copyWith(color: c.texto),
      bodyLarge: t.cuerpo.copyWith(color: c.texto),
      bodyMedium: t.cuerpo.copyWith(color: c.texto),
      bodySmall: t.secundario.copyWith(color: c.textoSecundario),
      labelLarge: t.etiqueta,
      labelMedium: t.secundario,
      labelSmall: t.pequena,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.fondo,
      foregroundColor: c.texto,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: t.subtitulo.copyWith(color: c.texto),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.superficie,
      border: sinBorde,
      enabledBorder: sinBorde,
      focusedBorder: sinBorde,
      errorBorder: sinBorde,
      focusedErrorBorder: sinBorde,
      disabledBorder: sinBorde,
      contentPadding: EdgeInsets.symmetric(horizontal: e.l, vertical: (m.alturaCampo - 24) / 2),
      hintStyle: t.cuerpo.copyWith(color: c.textoTerciario),
      labelStyle: t.cuerpo.copyWith(color: c.textoSecundario),
      floatingLabelStyle: t.secundario.copyWith(color: c.textoSecundario),
      helperStyle: t.secundario.copyWith(color: c.textoSecundario),
      errorStyle: t.secundario.copyWith(color: c.error),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: Size.fromHeight(m.alturaBoton),
        shape: const StadiumBorder(),
        textStyle: t.boton,
        backgroundColor: c.primario,
        foregroundColor: c.sobrePrimario,
        disabledBackgroundColor: c.superficie,
        disabledForegroundColor: c.textoSecundario,
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: c.primario, textStyle: t.etiqueta),
    ),
    cardTheme: CardThemeData(
      color: c.superficie,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: r.bordeTarjeta),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.superficie,
      selectedColor: c.primario,
      labelStyle: t.secundario.copyWith(color: c.texto),
      secondaryLabelStyle: t.secundario.copyWith(color: c.sobrePrimario),
      shape: RoundedRectangleBorder(borderRadius: r.pildora),
      side: BorderSide.none,
      showCheckmark: false,
    ),
    listTileTheme: ListTileThemeData(
      minTileHeight: m.alturaFila,
      contentPadding: EdgeInsets.symmetric(horizontal: e.margenPantalla),
      titleTextStyle: t.cuerpo.copyWith(color: c.texto),
      subtitleTextStyle: t.secundario.copyWith(color: c.textoSecundario),
      iconColor: c.texto,
    ),
    dividerTheme: DividerThemeData(color: c.superficie, thickness: 1, space: 1),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: r.bordeS),
      side: BorderSide(color: c.textoTerciario, width: 2),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.primario),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.fondo,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      showDragHandle: true,
      dragHandleColor: c.textoTerciario,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(r.tarjeta))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.fondo,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: r.bordeTarjeta),
      titleTextStyle: t.titulo.copyWith(color: c.texto),
      contentTextStyle: t.cuerpo.copyWith(color: c.texto),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.texto,
      contentTextStyle: t.secundario.copyWith(color: c.fondo),
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: r.bordeM),
    ),
    drawerTheme: DrawerThemeData(backgroundColor: c.fondo, surfaceTintColor: Colors.transparent, elevation: 0),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.fondo,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: c.superficie,
    ),
    extensions: [tokens],
  );
}
