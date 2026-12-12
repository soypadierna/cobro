import 'package:material_ui/material_ui.dart';

/// Tokens de color. Los módulos nunca usan colores literales: leen estos.
@immutable
class CobroColores {
  const CobroColores({
    required this.primario,
    required this.sobrePrimario,
    required this.secundario,
    required this.fondo,
    required this.superficie,
    required this.texto,
    required this.textoSecundario,
    required this.borde,
    required this.error,
    required this.exito,
    required this.advertencia,
  });

  final Color primario;
  final Color sobrePrimario;
  final Color secundario;
  final Color fondo;
  final Color superficie;
  final Color texto;
  final Color textoSecundario;
  final Color borde;
  final Color error;
  final Color exito;
  final Color advertencia;

  CobroColores copiarCon(Map<String, Color> c) => CobroColores(
        primario: c['primario'] ?? primario,
        sobrePrimario: c['sobrePrimario'] ?? sobrePrimario,
        secundario: c['secundario'] ?? secundario,
        fondo: c['fondo'] ?? fondo,
        superficie: c['superficie'] ?? superficie,
        texto: c['texto'] ?? texto,
        textoSecundario: c['textoSecundario'] ?? textoSecundario,
        borde: c['borde'] ?? borde,
        error: c['error'] ?? error,
        exito: c['exito'] ?? exito,
        advertencia: c['advertencia'] ?? advertencia,
      );

  static CobroColores lerp(CobroColores a, CobroColores b, double t) => CobroColores(
        primario: Color.lerp(a.primario, b.primario, t)!,
        sobrePrimario: Color.lerp(a.sobrePrimario, b.sobrePrimario, t)!,
        secundario: Color.lerp(a.secundario, b.secundario, t)!,
        fondo: Color.lerp(a.fondo, b.fondo, t)!,
        superficie: Color.lerp(a.superficie, b.superficie, t)!,
        texto: Color.lerp(a.texto, b.texto, t)!,
        textoSecundario: Color.lerp(a.textoSecundario, b.textoSecundario, t)!,
        borde: Color.lerp(a.borde, b.borde, t)!,
        error: Color.lerp(a.error, b.error, t)!,
        exito: Color.lerp(a.exito, b.exito, t)!,
        advertencia: Color.lerp(a.advertencia, b.advertencia, t)!,
      );

  static const Set<String> claves = {
    'primario', 'sobrePrimario', 'secundario', 'fondo', 'superficie', 'texto',
    'textoSecundario', 'borde', 'error', 'exito', 'advertencia',
  };
}

/// Escala de espaciado (padding, gaps).
@immutable
class CobroEspacios {
  const CobroEspacios({required this.xs, required this.s, required this.m, required this.l, required this.xl});
  final double xs;
  final double s;
  final double m;
  final double l;
  final double xl;

  static CobroEspacios lerp(CobroEspacios a, CobroEspacios b, double t) => CobroEspacios(
        xs: _lerp(a.xs, b.xs, t),
        s: _lerp(a.s, b.s, t),
        m: _lerp(a.m, b.m, t),
        l: _lerp(a.l, b.l, t),
        xl: _lerp(a.xl, b.xl, t),
      );
}

/// Radios de borde.
@immutable
class CobroRadios {
  const CobroRadios({required this.s, required this.m, required this.l});
  final double s;
  final double m;
  final double l;

  BorderRadius get bordeS => BorderRadius.circular(s);
  BorderRadius get bordeM => BorderRadius.circular(m);
  BorderRadius get bordeL => BorderRadius.circular(l);

  static CobroRadios lerp(CobroRadios a, CobroRadios b, double t) =>
      CobroRadios(s: _lerp(a.s, b.s, t), m: _lerp(a.m, b.m, t), l: _lerp(a.l, b.l, t));
}

/// Tipografía: los módulos usan estos estilos, nunca tamaños literales.
@immutable
class CobroTipografia {
  const CobroTipografia({
    required this.titulo,
    required this.subtitulo,
    required this.cuerpo,
    required this.etiqueta,
    required this.pequena,
  });
  final TextStyle titulo;
  final TextStyle subtitulo;
  final TextStyle cuerpo;
  final TextStyle etiqueta;
  final TextStyle pequena;

  static CobroTipografia lerp(CobroTipografia a, CobroTipografia b, double t) => CobroTipografia(
        titulo: TextStyle.lerp(a.titulo, b.titulo, t)!,
        subtitulo: TextStyle.lerp(a.subtitulo, b.subtitulo, t)!,
        cuerpo: TextStyle.lerp(a.cuerpo, b.cuerpo, t)!,
        etiqueta: TextStyle.lerp(a.etiqueta, b.etiqueta, t)!,
        pequena: TextStyle.lerp(a.pequena, b.pequena, t)!,
      );
}

/// Medidas de componentes (íconos, anchos máximos, alturas).
@immutable
class CobroMedidas {
  const CobroMedidas({
    required this.icono,
    required this.iconoGrande,
    required this.anchoFormulario,
    required this.alturaBoton,
  });
  final double icono;
  final double iconoGrande;
  final double anchoFormulario;
  final double alturaBoton;

  static CobroMedidas lerp(CobroMedidas a, CobroMedidas b, double t) => CobroMedidas(
        icono: _lerp(a.icono, b.icono, t),
        iconoGrande: _lerp(a.iconoGrande, b.iconoGrande, t),
        anchoFormulario: _lerp(a.anchoFormulario, b.anchoFormulario, t),
        alturaBoton: _lerp(a.alturaBoton, b.alturaBoton, t),
      );
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Extensión de tema con todos los tokens de Cobro.
@immutable
class CobroTokens extends ThemeExtension<CobroTokens> {
  const CobroTokens({
    required this.colores,
    required this.espacios,
    required this.radios,
    required this.tipografia,
    required this.medidas,
  });

  final CobroColores colores;
  final CobroEspacios espacios;
  final CobroRadios radios;
  final CobroTipografia tipografia;
  final CobroMedidas medidas;

  @override
  CobroTokens copyWith({
    CobroColores? colores,
    CobroEspacios? espacios,
    CobroRadios? radios,
    CobroTipografia? tipografia,
    CobroMedidas? medidas,
  }) =>
      CobroTokens(
        colores: colores ?? this.colores,
        espacios: espacios ?? this.espacios,
        radios: radios ?? this.radios,
        tipografia: tipografia ?? this.tipografia,
        medidas: medidas ?? this.medidas,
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
