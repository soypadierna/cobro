import 'package:material_ui/material_ui.dart';

/// Tokens de color (ADR-017). Los módulos nunca usan colores literales: leen estos.
///
/// No hay bordes ni sombras: las superficies se distinguen solo por el color de fondo.
@immutable
class CobroColores {
  const CobroColores({
    required this.primario,
    required this.sobrePrimario,
    required this.fondo,
    required this.superficie,
    required this.texto,
    required this.textoSecundario,
    required this.textoTerciario,
    required this.error,
    required this.exito,
    required this.advertencia,
    required this.advertenciaIndicador,
    required this.avisoFondo,
    required this.iconoSecundario,
    required this.linea,
    required this.lineaCampo,
    required this.avatarFondo,
    required this.avatarIcono,
    required this.textoDeshabilitado,
    required this.velo,
    required this.sombra,
  });

  /// Acción principal, selección y enlaces.
  final Color primario;

  /// Texto e íconos sobre [primario].
  final Color sobrePrimario;

  /// Fondo de las pantallas.
  final Color fondo;

  /// Tarjetas, campos, filas y zonas agrupadas sobre [fondo].
  final Color superficie;
  final Color texto;
  final Color textoSecundario;

  /// Solo para placeholders y estados deshabilitados (no cumple contraste AA para texto).
  final Color textoTerciario;

  /// Estados: contraste AA (≥ 4.5:1) sobre [fondo] y [superficie], misma saturación que [primario].
  final Color error;
  final Color exito;
  final Color advertencia;

  /// Indicadores no textuales (punto de estado "lectura dudosa"): contraste ≥ 3:1 (AA, no texto).
  final Color advertenciaIndicador;

  /// Fondo de un dato dudoso hasta que se confirma.
  final Color avisoFondo;

  /// Íconos de contorno de las filas (método, fiador, nota, nacimiento).
  final Color iconoSecundario;

  /// Separador dentro de un bloque agrupado.
  final Color linea;

  /// Separador vertical dentro de un campo (p. ej. país | número).
  final Color lineaCampo;

  /// Avatar sin foto: fondo e ícono de persona.
  final Color avatarFondo;
  final Color avatarIcono;

  /// Texto del botón principal deshabilitado.
  final Color textoDeshabilitado;

  /// Degradado oscuro bajo la etiqueta de una miniatura.
  final Color velo;

  /// Única sombra del sistema: botones flotantes sobre imágenes (quitar miniatura).
  final Color sombra;

  CobroColores copiarCon(Map<String, Color> c) => CobroColores(
    primario: c['primario'] ?? primario,
    sobrePrimario: c['sobrePrimario'] ?? sobrePrimario,
    fondo: c['fondo'] ?? fondo,
    superficie: c['superficie'] ?? superficie,
    texto: c['texto'] ?? texto,
    textoSecundario: c['textoSecundario'] ?? textoSecundario,
    textoTerciario: c['textoTerciario'] ?? textoTerciario,
    error: c['error'] ?? error,
    exito: c['exito'] ?? exito,
    advertencia: c['advertencia'] ?? advertencia,
    advertenciaIndicador: c['advertenciaIndicador'] ?? advertenciaIndicador,
    avisoFondo: c['avisoFondo'] ?? avisoFondo,
    iconoSecundario: c['iconoSecundario'] ?? iconoSecundario,
    linea: c['linea'] ?? linea,
    lineaCampo: c['lineaCampo'] ?? lineaCampo,
    avatarFondo: c['avatarFondo'] ?? avatarFondo,
    avatarIcono: c['avatarIcono'] ?? avatarIcono,
    textoDeshabilitado: c['textoDeshabilitado'] ?? textoDeshabilitado,
    velo: c['velo'] ?? velo,
    sombra: c['sombra'] ?? sombra,
  );

  static CobroColores lerp(CobroColores a, CobroColores b, double t) => CobroColores(
    primario: Color.lerp(a.primario, b.primario, t)!,
    sobrePrimario: Color.lerp(a.sobrePrimario, b.sobrePrimario, t)!,
    fondo: Color.lerp(a.fondo, b.fondo, t)!,
    superficie: Color.lerp(a.superficie, b.superficie, t)!,
    texto: Color.lerp(a.texto, b.texto, t)!,
    textoSecundario: Color.lerp(a.textoSecundario, b.textoSecundario, t)!,
    textoTerciario: Color.lerp(a.textoTerciario, b.textoTerciario, t)!,
    error: Color.lerp(a.error, b.error, t)!,
    exito: Color.lerp(a.exito, b.exito, t)!,
    advertencia: Color.lerp(a.advertencia, b.advertencia, t)!,
    advertenciaIndicador: Color.lerp(a.advertenciaIndicador, b.advertenciaIndicador, t)!,
    avisoFondo: Color.lerp(a.avisoFondo, b.avisoFondo, t)!,
    iconoSecundario: Color.lerp(a.iconoSecundario, b.iconoSecundario, t)!,
    linea: Color.lerp(a.linea, b.linea, t)!,
    lineaCampo: Color.lerp(a.lineaCampo, b.lineaCampo, t)!,
    avatarFondo: Color.lerp(a.avatarFondo, b.avatarFondo, t)!,
    avatarIcono: Color.lerp(a.avatarIcono, b.avatarIcono, t)!,
    textoDeshabilitado: Color.lerp(a.textoDeshabilitado, b.textoDeshabilitado, t)!,
    velo: Color.lerp(a.velo, b.velo, t)!,
    sombra: Color.lerp(a.sombra, b.sombra, t)!,
  );

  /// Claves válidas en theme_overrides del yaml del cliente.
  static const Set<String> claves = {
    'primario',
    'sobrePrimario',
    'fondo',
    'superficie',
    'texto',
    'textoSecundario',
    'textoTerciario',
    'error',
    'exito',
    'advertencia',
    'advertenciaIndicador',
    'avisoFondo',
    'iconoSecundario',
    'linea',
    'lineaCampo',
    'avatarFondo',
    'avatarIcono',
    'textoDeshabilitado',
    'velo',
    'sombra',
  };
}

/// Escala de espaciado: 4 / 8 / 12 / 16 / 24 / 32.
@immutable
class CobroEspacios {
  const CobroEspacios({
    required this.xs,
    required this.s,
    required this.sm,
    required this.m,
    required this.l,
    required this.xl,
    required this.margenPantalla,
    required this.pantallaArriba,
    required this.pantallaAbajo,
  });
  final double xs;
  final double s;
  final double sm;
  final double m;
  final double l;
  final double xl;

  /// Margen lateral de toda pantalla.
  final double margenPantalla;

  /// Margen superior e inferior de una pantalla modal (28 / 32).
  final double pantallaArriba;
  final double pantallaAbajo;

  static CobroEspacios lerp(CobroEspacios a, CobroEspacios b, double t) => CobroEspacios(
    xs: _lerp(a.xs, b.xs, t),
    s: _lerp(a.s, b.s, t),
    sm: _lerp(a.sm, b.sm, t),
    m: _lerp(a.m, b.m, t),
    l: _lerp(a.l, b.l, t),
    xl: _lerp(a.xl, b.xl, t),
    margenPantalla: _lerp(a.margenPantalla, b.margenPantalla, t),
    pantallaArriba: _lerp(a.pantallaArriba, b.pantallaArriba, t),
    pantallaAbajo: _lerp(a.pantallaAbajo, b.pantallaAbajo, t),
  );
}

/// Radios de borde.
@immutable
class CobroRadios {
  const CobroRadios({
    required this.s,
    required this.m,
    required this.tarjeta,
    required this.botonIcono,
    required this.bloque,
    required this.miniatura,
    required this.botonCarga,
  });

  /// Elementos pequeños (miniaturas).
  final double s;
  final double m;

  /// Tarjetas, campos, zonas de carga y botón principal.
  final double tarjeta;

  /// Botón de ícono grande (forma squircle).
  final double botonIcono;

  /// Bloque blanco dentro de un contenedor (campos agrupados): 20.
  final double bloque;

  /// Miniatura de imagen cargada: 18.
  final double miniatura;

  /// Botón "+" de la zona de carga vacía (squircle de 72): 26.
  final double botonCarga;

  BorderRadius get bordeS => BorderRadius.circular(s);
  BorderRadius get bordeM => BorderRadius.circular(m);
  BorderRadius get bordeTarjeta => BorderRadius.circular(tarjeta);

  /// Chips y segmentados: píldora.
  BorderRadius get pildora => const BorderRadius.all(Radius.circular(999));

  static CobroRadios lerp(CobroRadios a, CobroRadios b, double t) => CobroRadios(
    s: _lerp(a.s, b.s, t),
    m: _lerp(a.m, b.m, t),
    tarjeta: _lerp(a.tarjeta, b.tarjeta, t),
    botonIcono: _lerp(a.botonIcono, b.botonIcono, t),
    bloque: _lerp(a.bloque, b.bloque, t),
    miniatura: _lerp(a.miniatura, b.miniatura, t),
    botonCarga: _lerp(a.botonCarga, b.botonCarga, t),
  );
}

/// Tipografía (Figtree): los módulos usan estos estilos, nunca tamaños literales.
@immutable
class CobroTipografia {
  const CobroTipografia({
    required this.tituloPantalla,
    required this.titulo,
    required this.subtitulo,
    required this.cuerpo,
    required this.secundario,
    required this.etiqueta,
    required this.pequena,
    required this.destacado,
    required this.seccionPequena,
    required this.cuerpoMenor,
    required this.nota,
    required this.boton,
  });

  /// Título de pantalla: 32, extra negrita (800), tracking −0.5.
  final TextStyle tituloPantalla;

  /// Título de sección.
  final TextStyle titulo;
  final TextStyle subtitulo;

  /// Cuerpo: 17.
  final TextStyle cuerpo;

  /// Texto secundario: 15.
  final TextStyle secundario;

  /// Botones y chips.
  final TextStyle etiqueta;
  final TextStyle pequena;

  /// 17 negrita: nombre de la persona, estado de la lectura.
  final TextStyle destacado;

  /// 15 negrita: título pequeño dentro de un contenedor (p. ej. "Cédula").
  final TextStyle seccionPequena;

  /// 16: subtítulos de zonas y etiquetas de filas compactas.
  final TextStyle cuerpoMenor;

  /// 14: motivo bajo un estado.
  final TextStyle nota;

  /// 19 negrita: botón principal.
  final TextStyle boton;

  static CobroTipografia lerp(CobroTipografia a, CobroTipografia b, double t) => CobroTipografia(
    tituloPantalla: TextStyle.lerp(a.tituloPantalla, b.tituloPantalla, t)!,
    titulo: TextStyle.lerp(a.titulo, b.titulo, t)!,
    subtitulo: TextStyle.lerp(a.subtitulo, b.subtitulo, t)!,
    cuerpo: TextStyle.lerp(a.cuerpo, b.cuerpo, t)!,
    secundario: TextStyle.lerp(a.secundario, b.secundario, t)!,
    etiqueta: TextStyle.lerp(a.etiqueta, b.etiqueta, t)!,
    pequena: TextStyle.lerp(a.pequena, b.pequena, t)!,
    destacado: TextStyle.lerp(a.destacado, b.destacado, t)!,
    seccionPequena: TextStyle.lerp(a.seccionPequena, b.seccionPequena, t)!,
    cuerpoMenor: TextStyle.lerp(a.cuerpoMenor, b.cuerpoMenor, t)!,
    nota: TextStyle.lerp(a.nota, b.nota, t)!,
    boton: TextStyle.lerp(a.boton, b.boton, t)!,
  );
}

/// Medidas de componentes (íconos, alturas, anchos máximos).
@immutable
class CobroMedidas {
  const CobroMedidas({
    required this.icono,
    required this.iconoGrande,
    required this.botonIcono,
    required this.anchoFormulario,
    required this.alturaBoton,
    required this.alturaCampo,
    required this.alturaFila,
    required this.miniatura,
  });
  final double icono;
  final double iconoGrande;

  /// Lado del botón de ícono grande (squircle).
  final double botonIcono;

  /// Ancho máximo del contenido en pantallas anchas (Windows).
  final double anchoFormulario;

  /// Botón principal: 64.
  final double alturaBoton;

  /// Campos de texto: 64.
  final double alturaCampo;

  /// Filas navegables y de opción: 56.
  final double alturaFila;

  /// Miniatura de documento en listas.
  final double miniatura;

  static CobroMedidas lerp(CobroMedidas a, CobroMedidas b, double t) => CobroMedidas(
    icono: _lerp(a.icono, b.icono, t),
    iconoGrande: _lerp(a.iconoGrande, b.iconoGrande, t),
    botonIcono: _lerp(a.botonIcono, b.botonIcono, t),
    anchoFormulario: _lerp(a.anchoFormulario, b.anchoFormulario, t),
    alturaBoton: _lerp(a.alturaBoton, b.alturaBoton, t),
    alturaCampo: _lerp(a.alturaCampo, b.alturaCampo, t),
    alturaFila: _lerp(a.alturaFila, b.alturaFila, t),
    miniatura: _lerp(a.miniatura, b.miniatura, t),
  );
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Movimiento y efectos: modales (ADR-020) y animación de análisis. No se personalizan por
/// cliente (no están en theme_overrides).
@immutable
class CobroEfectos {
  const CobroEfectos({
    required this.duracionModal,
    required this.curvaModal,
    required this.duracionFundido,
    required this.escalaFondoModal,
    required this.desplazamientoFondoModal,
    required this.radioModal,
    required this.anchoModal,
    required this.fondoModal,
    required this.veloModal,
    required this.asaModal,
    required this.anchoAsa,
    required this.altoAsa,
    required this.analisisInicio,
    required this.analisisFin,
    required this.duracionBarrido,
    required this.duracionGiro,
    required this.duracionResultado,
    required this.grosorBordeAnalisis,
  });

  /// Entrada y salida de un modal: 480 ms con Cubic(0.32, 0.72, 0, 1).
  final Duration duracionModal;
  final Curve curvaModal;

  /// Con "reducir movimiento": fundido simple.
  final Duration duracionFundido;

  /// La ruta de fondo bajo un modal: escala, baja y toma radio.
  final double escalaFondoModal;
  final double desplazamientoFondoModal;
  final double radioModal;

  /// Ancho máximo del modal centrado (escritorio).
  final double anchoModal;

  /// Lo que se ve detrás de la ruta de fondo encogida y la capa sobre ella (negro al 18 %).
  final Color fondoModal;
  final Color veloModal;

  /// Barra de arrastre del modal.
  final Color asaModal;
  final double anchoAsa;
  final double altoAsa;

  /// Análisis de documento: degradado del borde y de la línea de luz (azul -> violeta).
  final Color analisisInicio;
  final Color analisisFin;
  final Duration duracionBarrido;
  final Duration duracionGiro;

  /// El borde se resuelve en el color del resultado.
  final Duration duracionResultado;
  final double grosorBordeAnalisis;

  static CobroEfectos lerp(CobroEfectos a, CobroEfectos b, double t) => t < 0.5 ? a : b;
}

/// Extensión de tema con todos los tokens de Cobro.
@immutable
class CobroTokens extends ThemeExtension<CobroTokens> {
  const CobroTokens({
    required this.colores,
    required this.espacios,
    required this.radios,
    required this.tipografia,
    required this.medidas,
    required this.efectos,
  });

  final CobroColores colores;
  final CobroEspacios espacios;
  final CobroRadios radios;
  final CobroTipografia tipografia;
  final CobroMedidas medidas;
  final CobroEfectos efectos;

  @override
  CobroTokens copyWith({
    CobroColores? colores,
    CobroEspacios? espacios,
    CobroRadios? radios,
    CobroTipografia? tipografia,
    CobroMedidas? medidas,
    CobroEfectos? efectos,
  }) => CobroTokens(
    colores: colores ?? this.colores,
    espacios: espacios ?? this.espacios,
    radios: radios ?? this.radios,
    tipografia: tipografia ?? this.tipografia,
    medidas: medidas ?? this.medidas,
    efectos: efectos ?? this.efectos,
  );

  @override
  CobroTokens lerp(covariant CobroTokens? other, double t) {
    if (other == null) return this;
    return CobroTokens(
      colores: CobroColores.lerp(colores, other.colores, t),
      espacios: CobroEspacios.lerp(espacios, other.espacios, t),
      radios: CobroRadios.lerp(radios, other.radios, t),
      tipografia: CobroTipografia.lerp(tipografia, other.tipografia, t),
      medidas: CobroMedidas.lerp(medidas, other.medidas, t),
      efectos: CobroEfectos.lerp(efectos, other.efectos, t),
    );
  }
}

extension CobroTokensContext on BuildContext {
  /// Acceso corto a los tokens: `context.tokens.espacios.m`.
  CobroTokens get tokens {
    final t = Theme.of(this).extension<CobroTokens>();
    assert(t != null, 'Falta CobroTokens en el ThemeData: usa construirTemaCobro()');
    return t!;
  }
}
