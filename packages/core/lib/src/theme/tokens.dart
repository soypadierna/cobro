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
    required this.contenedor,
    required this.texto,
    required this.textoSecundario,
    required this.textoTerciario,
    required this.error,
    required this.exito,
    required this.advertencia,
    required this.advertenciaIndicador,
    required this.avisoFondo,
    required this.iconoSecundario,
    required this.separador,
    required this.lineaCampo,
    required this.avatarFondo,
    required this.avatarIcono,
    required this.textoDeshabilitado,
    required this.velo,
    required this.sombra,
    required this.botonCirculo,
    required this.chevron,
    required this.buscador,
    required this.avatarDegradado,
    required this.botonSobreImagen,
    required this.botonPrincipal,
    required this.sobreBotonPrincipal,
    required this.eliminar,
    required this.anadir,
  });

  /// Acción principal, selección y enlaces.
  final Color primario;

  /// Texto e íconos sobre [primario].
  final Color sobrePrimario;

  /// Fondo de las pantallas.
  final Color fondo;

  /// Grupos, campos y botones circulares sobre [fondo].
  final Color contenedor;
  final Color texto;
  final Color textoSecundario;

  /// Solo para placeholders y estados deshabilitados (no cumple contraste AA para texto).
  final Color textoTerciario;

  /// Estados: contraste AA (≥ 4.5:1) sobre [fondo] y [contenedor], misma saturación que [primario].
  final Color error;
  final Color exito;
  final Color advertencia;

  /// Indicadores no textuales (punto de estado "lectura dudosa"): contraste ≥ 3:1 (AA, no texto).
  final Color advertenciaIndicador;

  /// Fondo de un dato dudoso hasta que se confirma.
  final Color avisoFondo;

  /// Íconos de contorno de las filas (método, fiador, nota, nacimiento).
  final Color iconoSecundario;

  /// Separador dentro de un grupo (sangría a ambos lados).
  final Color separador;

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

  /// Botón circular secundario ("+" y "X" de las filas): fondo.
  final Color botonCirculo;

  /// Chevron de las filas que navegan.
  final Color chevron;

  /// Fondo del buscador.
  final Color buscador;

  /// Avatar sin foto: color final del degradado (empieza en [avatarFondo]).
  final Color avatarDegradado;

  /// Botón sobre una imagen (salir de la vista previa): negro translúcido.
  final Color botonSobreImagen;

  /// Fondo del botón principal (pill grande): igual en claro y oscuro.
  final Color botonPrincipal;

  /// Texto del botón principal.
  final Color sobreBotonPrincipal;

  /// Círculo "−" de quitar (estilo Contactos).
  final Color eliminar;

  /// Círculo "+" de añadir (estilo Contactos).
  final Color anadir;

  CobroColores copiarCon(Map<String, Color> c) => CobroColores(
    primario: c['primario'] ?? primario,
    sobrePrimario: c['sobrePrimario'] ?? sobrePrimario,
    fondo: c['fondo'] ?? fondo,
    contenedor: c['contenedor'] ?? contenedor,
    texto: c['texto'] ?? texto,
    textoSecundario: c['textoSecundario'] ?? textoSecundario,
    textoTerciario: c['textoTerciario'] ?? textoTerciario,
    error: c['error'] ?? error,
    exito: c['exito'] ?? exito,
    advertencia: c['advertencia'] ?? advertencia,
    advertenciaIndicador: c['advertenciaIndicador'] ?? advertenciaIndicador,
    avisoFondo: c['avisoFondo'] ?? avisoFondo,
    iconoSecundario: c['iconoSecundario'] ?? iconoSecundario,
    separador: c['separador'] ?? separador,
    lineaCampo: c['lineaCampo'] ?? lineaCampo,
    avatarFondo: c['avatarFondo'] ?? avatarFondo,
    avatarIcono: c['avatarIcono'] ?? avatarIcono,
    textoDeshabilitado: c['textoDeshabilitado'] ?? textoDeshabilitado,
    velo: c['velo'] ?? velo,
    sombra: c['sombra'] ?? sombra,
    botonCirculo: c['botonCirculo'] ?? botonCirculo,
    chevron: c['chevron'] ?? chevron,
    buscador: c['buscador'] ?? buscador,
    avatarDegradado: c['avatarDegradado'] ?? avatarDegradado,
    botonSobreImagen: c['botonSobreImagen'] ?? botonSobreImagen,
    botonPrincipal: c['botonPrincipal'] ?? botonPrincipal,
    sobreBotonPrincipal: c['sobreBotonPrincipal'] ?? sobreBotonPrincipal,
    eliminar: c['eliminar'] ?? eliminar,
    anadir: c['anadir'] ?? anadir,
  );

  static CobroColores lerp(CobroColores a, CobroColores b, double t) => CobroColores(
    primario: Color.lerp(a.primario, b.primario, t)!,
    sobrePrimario: Color.lerp(a.sobrePrimario, b.sobrePrimario, t)!,
    fondo: Color.lerp(a.fondo, b.fondo, t)!,
    contenedor: Color.lerp(a.contenedor, b.contenedor, t)!,
    texto: Color.lerp(a.texto, b.texto, t)!,
    textoSecundario: Color.lerp(a.textoSecundario, b.textoSecundario, t)!,
    textoTerciario: Color.lerp(a.textoTerciario, b.textoTerciario, t)!,
    error: Color.lerp(a.error, b.error, t)!,
    exito: Color.lerp(a.exito, b.exito, t)!,
    advertencia: Color.lerp(a.advertencia, b.advertencia, t)!,
    advertenciaIndicador: Color.lerp(a.advertenciaIndicador, b.advertenciaIndicador, t)!,
    avisoFondo: Color.lerp(a.avisoFondo, b.avisoFondo, t)!,
    iconoSecundario: Color.lerp(a.iconoSecundario, b.iconoSecundario, t)!,
    separador: Color.lerp(a.separador, b.separador, t)!,
    lineaCampo: Color.lerp(a.lineaCampo, b.lineaCampo, t)!,
    avatarFondo: Color.lerp(a.avatarFondo, b.avatarFondo, t)!,
    avatarIcono: Color.lerp(a.avatarIcono, b.avatarIcono, t)!,
    textoDeshabilitado: Color.lerp(a.textoDeshabilitado, b.textoDeshabilitado, t)!,
    velo: Color.lerp(a.velo, b.velo, t)!,
    sombra: Color.lerp(a.sombra, b.sombra, t)!,
    botonCirculo: Color.lerp(a.botonCirculo, b.botonCirculo, t)!,
    chevron: Color.lerp(a.chevron, b.chevron, t)!,
    buscador: Color.lerp(a.buscador, b.buscador, t)!,
    avatarDegradado: Color.lerp(a.avatarDegradado, b.avatarDegradado, t)!,
    botonSobreImagen: Color.lerp(a.botonSobreImagen, b.botonSobreImagen, t)!,
    botonPrincipal: Color.lerp(a.botonPrincipal, b.botonPrincipal, t)!,
    sobreBotonPrincipal: Color.lerp(a.sobreBotonPrincipal, b.sobreBotonPrincipal, t)!,
    eliminar: Color.lerp(a.eliminar, b.eliminar, t)!,
    anadir: Color.lerp(a.anadir, b.anadir, t)!,
  );

  /// Pista de un campo obligatorio vacío ("Obligatorio"): el gris del chevron.
  Color get placeholderObligatorio => chevron;

  /// Claves válidas en theme_overrides del yaml del cliente.
  static const Set<String> claves = {
    'primario',
    'sobrePrimario',
    'fondo',
    'contenedor',
    'texto',
    'textoSecundario',
    'textoTerciario',
    'error',
    'exito',
    'advertencia',
    'advertenciaIndicador',
    'avisoFondo',
    'iconoSecundario',
    'separador',
    'lineaCampo',
    'avatarFondo',
    'avatarIcono',
    'textoDeshabilitado',
    'velo',
    'sombra',
    'botonCirculo',
    'chevron',
    'buscador',
    'avatarDegradado',
    'botonSobreImagen',
    'botonPrincipal',
    'sobreBotonPrincipal',
    'eliminar',
    'anadir',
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
    required this.fila,
    required this.modal,
    required this.bloqueTexto,
    required this.perfilAbajo,
    required this.textoGrupo,
    required this.montoArriba,
    required this.grupo,
    required this.textoSuelto,
    required this.navArriba,
    required this.encabezadoArriba,
    required this.grupoArriba,
    required this.ayudaArriba,
    required this.subtituloArriba,
    required this.listaModalArriba,
    required this.letraArriba,
    required this.letraAbajo,
    required this.indiceSeparacion,
    required this.margenIndice,
    required this.listaConIndice,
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

  /// Relleno horizontal de una fila y sangría del separador: 14.
  final double fila;

  /// Relleno horizontal de un modal grande: 18.
  final double modal;

  /// Relleno del texto bajo la imagen de la vista previa y margen sobre el avatar: 22.
  final double bloqueTexto;

  /// Margen bajo el avatar grande: 26.
  final double perfilAbajo;

  /// Sangría de un texto suelto alineado con las filas: 6.
  final double textoGrupo;

  /// Margen sobre el monto grande: 30.
  final double montoArriba;

  /// Margen lateral extra de un grupo sobre el de la pantalla: 8 (queda a 24 del borde).
  final double grupo;

  /// Sangría de un texto suelto (título, ayuda) sobre el margen de pantalla: 24 (texto a 40 del borde, alineado con los íconos de las filas).
  final double textoSuelto;

  /// Botón de navegación bajo la barra de estado: 6.
  final double navArriba;

  /// Encabezado bajo el botón de navegación: 34.
  final double encabezadoArriba;

  /// Primer grupo bajo el encabezado: 32.
  final double grupoArriba;

  /// Texto de ayuda bajo un grupo: 16.
  final double ayudaArriba;

  /// Subtítulo bajo el título del encabezado: 2.
  final double subtituloArriba;

  /// Lista de un modal bajo su encabezado: 28.
  final double listaModalArriba;

  /// Letra de sección de una lista (A, B…) sobre el grupo anterior: 9.
  final double letraArriba;

  /// Grupo bajo su letra de sección: 5.
  final double letraAbajo;

  /// Entre letras del índice alfabético: 3.
  final double indiceSeparacion;

  /// Índice alfabético desde el borde derecho: 8.
  final double margenIndice;

  /// Margen derecho extra de una lista con índice alfabético: 18.
  final double listaConIndice;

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
    fila: _lerp(a.fila, b.fila, t),
    modal: _lerp(a.modal, b.modal, t),
    bloqueTexto: _lerp(a.bloqueTexto, b.bloqueTexto, t),
    perfilAbajo: _lerp(a.perfilAbajo, b.perfilAbajo, t),
    textoGrupo: _lerp(a.textoGrupo, b.textoGrupo, t),
    montoArriba: _lerp(a.montoArriba, b.montoArriba, t),
    grupo: _lerp(a.grupo, b.grupo, t),
    textoSuelto: _lerp(a.textoSuelto, b.textoSuelto, t),
    navArriba: _lerp(a.navArriba, b.navArriba, t),
    encabezadoArriba: _lerp(a.encabezadoArriba, b.encabezadoArriba, t),
    grupoArriba: _lerp(a.grupoArriba, b.grupoArriba, t),
    ayudaArriba: _lerp(a.ayudaArriba, b.ayudaArriba, t),
    subtituloArriba: _lerp(a.subtituloArriba, b.subtituloArriba, t),
    listaModalArriba: _lerp(a.listaModalArriba, b.listaModalArriba, t),
    letraArriba: _lerp(a.letraArriba, b.letraArriba, t),
    letraAbajo: _lerp(a.letraAbajo, b.letraAbajo, t),
    indiceSeparacion: _lerp(a.indiceSeparacion, b.indiceSeparacion, t),
    margenIndice: _lerp(a.margenIndice, b.margenIndice, t),
    listaConIndice: _lerp(a.listaConIndice, b.listaConIndice, t),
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
    required this.menu,
    required this.modalGrande,
    required this.miniaturaFila,
    required this.buscador,
    required this.grupo,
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
  BorderRadius get bordeMenu => BorderRadius.circular(menu);
  BorderRadius get bordeMiniaturaFila => BorderRadius.circular(miniaturaFila);
  BorderRadius get bordeBuscador => BorderRadius.circular(buscador);
  BorderRadius get bordeGrupo => BorderRadius.circular(grupo);

  /// Chips y segmentados: píldora.
  BorderRadius get pildora => const BorderRadius.all(Radius.circular(999));

  /// Menú emergente: 14.
  final double menu;

  /// Esquinas de arriba de un modal grande: 28.
  final double modalGrande;

  /// Miniatura dentro de una fila: 12.
  final double miniaturaFila;

  /// Buscador: 12.
  final double buscador;

  /// Grupos de filas: 26.
  final double grupo;

  static CobroRadios lerp(CobroRadios a, CobroRadios b, double t) => CobroRadios(
    s: _lerp(a.s, b.s, t),
    m: _lerp(a.m, b.m, t),
    tarjeta: _lerp(a.tarjeta, b.tarjeta, t),
    botonIcono: _lerp(a.botonIcono, b.botonIcono, t),
    bloque: _lerp(a.bloque, b.bloque, t),
    miniatura: _lerp(a.miniatura, b.miniatura, t),
    botonCarga: _lerp(a.botonCarga, b.botonCarga, t),
    menu: _lerp(a.menu, b.menu, t),
    modalGrande: _lerp(a.modalGrande, b.modalGrande, t),
    miniaturaFila: _lerp(a.miniaturaFila, b.miniaturaFila, t),
    buscador: _lerp(a.buscador, b.buscador, t),
    grupo: _lerp(a.grupo, b.grupo, t),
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
    required this.tituloBarra,
    required this.tituloModal,
    required this.subtituloModal,
    required this.fila,
    required this.legal,
    required this.montoGrande,
    required this.chip,
    required this.textoLargo,
    required this.tituloEncabezado,
    required this.valorFila,
    required this.nombrePildora,
    required this.botonFoto,
    required this.etiquetaCampo,
    required this.letraSeccion,
    required this.indice,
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

  /// 17 seminegrita: botones (todos píldora).
  final TextStyle boton;

  /// Título de la barra de navegación: 17, negrita, centrado.
  final TextStyle tituloBarra;

  /// Título de un modal grande: 28, extra negrita.
  final TextStyle tituloModal;

  /// Subtítulo de un modal grande: 22, regular (gris).
  final TextStyle subtituloModal;

  /// Etiqueta y valor de una fila de lista: 16.
  final TextStyle fila;

  /// Texto legal y de ayuda bajo un grupo: 13.
  final TextStyle legal;

  /// Monto grande editable: 48, extra negrita.
  final TextStyle montoGrande;

  /// Chips de frases rápidas: 14, seminegrita.
  final TextStyle chip;


  /// Texto libre de varias líneas (nota): 17 con interlineado 1.4.
  final TextStyle textoLargo;

  /// Título del encabezado de pantalla: 28, 700, tracking −0.3, alto 1.15.
  final TextStyle tituloEncabezado;

  /// Valor de una fila de acción ("Hasta 2"): 15.
  final TextStyle valorFila;

  /// Nombre en la píldora del cliente: 16, 600.
  final TextStyle nombrePildora;

  /// Botón pill pequeño: 15, 600.
  final TextStyle botonFoto;

  /// Etiqueta sobre un campo dentro de un grupo ("Notas"): 13.
  final TextStyle etiquetaCampo;

  /// Letra de sección de una lista: 13, 600.
  final TextStyle letraSeccion;

  /// Letras del índice alfabético: 11, 600.
  final TextStyle indice;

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
    tituloBarra: TextStyle.lerp(a.tituloBarra, b.tituloBarra, t)!,
    tituloModal: TextStyle.lerp(a.tituloModal, b.tituloModal, t)!,
    subtituloModal: TextStyle.lerp(a.subtituloModal, b.subtituloModal, t)!,
    fila: TextStyle.lerp(a.fila, b.fila, t)!,
    legal: TextStyle.lerp(a.legal, b.legal, t)!,
    montoGrande: TextStyle.lerp(a.montoGrande, b.montoGrande, t)!,
    chip: TextStyle.lerp(a.chip, b.chip, t)!,
    textoLargo: TextStyle.lerp(a.textoLargo, b.textoLargo, t)!,
    tituloEncabezado: TextStyle.lerp(a.tituloEncabezado, b.tituloEncabezado, t)!,
    valorFila: TextStyle.lerp(a.valorFila, b.valorFila, t)!,
    nombrePildora: TextStyle.lerp(a.nombrePildora, b.nombrePildora, t)!,
    botonFoto: TextStyle.lerp(a.botonFoto, b.botonFoto, t)!,
    etiquetaCampo: TextStyle.lerp(a.etiquetaCampo, b.etiquetaCampo, t)!,
    letraSeccion: TextStyle.lerp(a.letraSeccion, b.letraSeccion, t)!,
    indice: TextStyle.lerp(a.indice, b.indice, t)!,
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
    required this.barraNav,
    required this.botonNav,
    required this.botonCirculo,
    required this.iconoCirculo,
    required this.iconoNav,
    required this.iconoChevron,
    required this.fila,
    required this.filaOpcion,
    required this.filaPersona,
    required this.filaResultado,
    required this.filaDocumento,
    required this.avatarPerfil,
    required this.avatarFila,
    required this.miniaturaFila,
    required this.buscador,
    required this.anchoMenu,
    required this.punto,
    required this.banderaFila,
    required this.alturaNota,
    required this.margenModalGrande,
    required this.barraNavTexto,
    required this.iconoFila,
    required this.avatarPildora,
    required this.botonFoto,
    required this.circuloContacto,
    required this.anchoTipoTelefono,
    required this.divisorTelefono,
    required this.anchoIndice,
  });
  final double icono;
  final double iconoGrande;

  /// Lado del botón de ícono grande (squircle).
  final double botonIcono;

  /// Ancho máximo del contenido en pantallas anchas (Windows).
  final double anchoFormulario;

  /// Botón principal (píldora): 50.
  final double alturaBoton;

  /// Campos de texto: 64.
  final double alturaCampo;

  /// Filas navegables y de opción: 56.
  final double alturaFila;

  /// Miniatura de documento en listas.
  final double miniatura;

  /// Barra de navegación: 44.
  final double barraNav;

  /// Botón circular de la barra (volver, cerrar): 32.
  final double botonNav;

  /// Botón circular de fila ("+" y "X"): 28.
  final double botonCirculo;

  /// Ícono dentro de [botonCirculo]: 13.
  final double iconoCirculo;

  /// Chevron y X de los botones de la barra: 16.
  final double iconoNav;

  /// Chevron de una fila que navega: 13.
  final double iconoChevron;

  /// Alto mínimo de una fila de lista: 46.
  final double fila;

  /// Fila de opción con ícono (modal de inicio): 56.
  final double filaOpcion;

  /// Fila de persona con avatar (fiadores): 60.
  final double filaPersona;

  /// Fila de resultado de búsqueda: 62.
  final double filaResultado;

  /// Fila con miniaturas del documento: 68.
  final double filaDocumento;

  /// Avatar grande del solicitante: 144.
  final double avatarPerfil;

  /// Avatar dentro de una fila: 36.
  final double avatarFila;

  /// Miniatura dentro de una fila: 48.
  final double miniaturaFila;

  /// Alto del buscador: 40.
  final double buscador;

  /// Ancho del menú emergente: 220.
  final double anchoMenu;

  /// Punto de estado: 8.
  final double punto;

  /// Bandera dentro de una fila: 18.
  final double banderaFila;

  /// Campo de texto de la nota: 200.
  final double alturaNota;

  /// Borde superior de un modal grande: 54.
  final double margenModalGrande;

  /// Lados de la barra con botones de texto ("Cancelar" / "Listo"): 90.
  final double barraNavTexto;

  /// Ícono de una fila: 24.
  final double iconoFila;

  /// Foto de la píldora del cliente: 40.
  final double avatarPildora;

  /// Alto del botón pill pequeño ("Agregar foto"): 34.
  final double botonFoto;

  /// Círculo "−" / "+" de una fila estilo Contactos: 22.
  final double circuloContacto;

  /// Columna del tipo de teléfono (móvil, casa…) con su chevron: 72.
  final double anchoTipoTelefono;

  /// Alto de la línea vertical entre el tipo y el número: 30.
  final double divisorTelefono;

  /// Ancho del índice alfabético: 22.
  final double anchoIndice;

  static CobroMedidas lerp(CobroMedidas a, CobroMedidas b, double t) => CobroMedidas(
    icono: _lerp(a.icono, b.icono, t),
    iconoGrande: _lerp(a.iconoGrande, b.iconoGrande, t),
    botonIcono: _lerp(a.botonIcono, b.botonIcono, t),
    anchoFormulario: _lerp(a.anchoFormulario, b.anchoFormulario, t),
    alturaBoton: _lerp(a.alturaBoton, b.alturaBoton, t),
    alturaCampo: _lerp(a.alturaCampo, b.alturaCampo, t),
    alturaFila: _lerp(a.alturaFila, b.alturaFila, t),
    miniatura: _lerp(a.miniatura, b.miniatura, t),
    barraNav: _lerp(a.barraNav, b.barraNav, t),
    botonNav: _lerp(a.botonNav, b.botonNav, t),
    botonCirculo: _lerp(a.botonCirculo, b.botonCirculo, t),
    iconoCirculo: _lerp(a.iconoCirculo, b.iconoCirculo, t),
    iconoNav: _lerp(a.iconoNav, b.iconoNav, t),
    iconoChevron: _lerp(a.iconoChevron, b.iconoChevron, t),
    fila: _lerp(a.fila, b.fila, t),
    filaOpcion: _lerp(a.filaOpcion, b.filaOpcion, t),
    filaPersona: _lerp(a.filaPersona, b.filaPersona, t),
    filaResultado: _lerp(a.filaResultado, b.filaResultado, t),
    filaDocumento: _lerp(a.filaDocumento, b.filaDocumento, t),
    avatarPerfil: _lerp(a.avatarPerfil, b.avatarPerfil, t),
    avatarFila: _lerp(a.avatarFila, b.avatarFila, t),
    miniaturaFila: _lerp(a.miniaturaFila, b.miniaturaFila, t),
    buscador: _lerp(a.buscador, b.buscador, t),
    anchoMenu: _lerp(a.anchoMenu, b.anchoMenu, t),
    punto: _lerp(a.punto, b.punto, t),
    banderaFila: _lerp(a.banderaFila, b.banderaFila, t),
    alturaNota: _lerp(a.alturaNota, b.alturaNota, t),
    margenModalGrande: _lerp(a.margenModalGrande, b.margenModalGrande, t),
    barraNavTexto: _lerp(a.barraNavTexto, b.barraNavTexto, t),
    iconoFila: _lerp(a.iconoFila, b.iconoFila, t),
    avatarPildora: _lerp(a.avatarPildora, b.avatarPildora, t),
    botonFoto: _lerp(a.botonFoto, b.botonFoto, t),
    circuloContacto: _lerp(a.circuloContacto, b.circuloContacto, t),
    anchoTipoTelefono: _lerp(a.anchoTipoTelefono, b.anchoTipoTelefono, t),
    divisorTelefono: _lerp(a.divisorTelefono, b.divisorTelefono, t),
    anchoIndice: _lerp(a.anchoIndice, b.anchoIndice, t),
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
    required this.duracionEntradaPerfil,
    required this.retardoEntradaPerfil,
    required this.escalaInicialPerfil,
    required this.duracionEnderezar,
    required this.duracionGiroCarga,
    required this.desenfoqueSobreImagen,
    required this.sombraMenu,
    required this.fondoMenu,
    required this.opacidadDeshabilitada,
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

  /// Paso 1: la foto del solicitante crece desde el centro.
  final Duration duracionEntradaPerfil;

  /// Retardo antes de que crezca la foto.
  final Duration retardoEntradaPerfil;

  /// Escala inicial de la foto del solicitante.
  final double escalaInicialPerfil;

  /// Vista previa: la imagen procesada se endereza y se expande.
  final Duration duracionEnderezar;

  /// Vuelta del indicador de carga.
  final Duration duracionGiroCarga;

  /// Desenfoque del botón sobre una imagen: 8.
  final double desenfoqueSobreImagen;

  /// Sombra del menú emergente (negro al 18 %).
  final Color sombraMenu;

  /// Fondo del menú emergente (blanco al 96 %).
  final Color fondoMenu;

  /// Filas no seleccionables: 45 %.
  final double opacidadDeshabilitada;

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
