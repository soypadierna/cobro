import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:material_ui/material_ui.dart';

import '../textos/textos_core.dart';
import 'componentes_datos.dart';
import 'tokens.dart';

// Componentes de lista al estilo de los ajustes del sistema (rediseño de "Nueva solicitud"):
// barra de navegación, grupos con filas (etiqueta a la izquierda, valor a la derecha), botones
// circulares, menú emergente, buscador y texto legal. Todo sale de los tokens (ADR-017).

/// Barra de navegación: alto 44, botón circular a la izquierda, título centrado.
/// Sin [alVolver] no hay botón; [derecha] ocupa el lado derecho (vacío por defecto).
class CobroBarraNav extends StatelessWidget {
  const CobroBarraNav({
    super.key,
    this.titulo,
    this.alVolver,
    this.izquierda,
    this.derecha,
    this.formaVolver = CobroForma.chevronIzquierda,
    this.ladosTexto = false,
  });
  final String? titulo;
  final VoidCallback? alVolver;

  /// Reemplaza al botón de volver (p. ej. "Cancelar").
  final Widget? izquierda;
  final Widget? derecha;
  final CobroForma formaVolver;

  /// Lados anchos para botones de texto ("Cancelar" / "Listo").
  final bool ladosTexto;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.medidas;
    final lado = ladosTexto ? m.barraNavTexto : m.barraNav;
    return SizedBox(
      height: m.barraNav,
      child: Row(
        children: [
          SizedBox(
            width: lado,
            child: izquierda != null
                ? Align(alignment: Alignment.centerLeft, child: izquierda)
                : alVolver == null
                ? null
                : Align(
                    alignment: Alignment.centerLeft,
                    child: CobroBotonNav(
                      forma: formaVolver,
                      etiqueta: formaVolver == CobroForma.cruz ? TextosCore.cerrar : TextosCore.volver,
                      alPresionar: alVolver,
                    ),
                  ),
          ),
          Expanded(
            child: titulo == null
                ? const SizedBox.shrink()
                : Semantics(
                    header: true,
                    child: Text(
                      titulo!,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.tipografia.tituloBarra.copyWith(color: t.colores.texto),
                    ),
                  ),
          ),
          SizedBox(
            width: lado,
            child: derecha == null ? null : Align(alignment: Alignment.centerRight, child: derecha),
          ),
        ],
      ),
    );
  }
}

/// Botón circular de 32 para la barra (volver, cerrar). [sobreImagen]: negro translúcido con
/// desenfoque e ícono blanco (salir de la vista previa).
class CobroBotonNav extends StatelessWidget {
  const CobroBotonNav({
    super.key,
    required this.forma,
    required this.etiqueta,
    required this.alPresionar,
    this.sobreImagen = false,
  });
  final CobroForma forma;
  final String etiqueta;
  final VoidCallback? alPresionar;
  final bool sobreImagen;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final m = t.medidas;
    final cruz = forma == CobroForma.cruz;
    Widget boton = Material(
      color: sobreImagen ? c.botonSobreImagen : c.contenedor,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alPresionar,
        child: SizedBox.square(
          dimension: m.botonNav,
          child: Center(
            child: CobroTrazo(
              forma,
              tamano: cruz ? m.iconoNav - 2 : m.iconoNav,
              trazo: cruz ? 2.6 : 2.4,
              color: sobreImagen ? c.sobrePrimario : c.texto,
            ),
          ),
        ),
      ),
    );
    if (sobreImagen) {
      final d = t.efectos.desenfoqueSobreImagen;
      boton = ClipOval(
        child: BackdropFilter(filter: ImageFilter.blur(sigmaX: d, sigmaY: d), child: boton),
      );
    }
    return Semantics(
      container: true,
      button: true,
      label: etiqueta,
      excludeSemantics: true,
      child: Tooltip(message: etiqueta, child: boton),
    );
  }
}

/// Botón circular de 28 de una fila: "+" (añadir) o "X" (quitar).
class CobroBotonCirculo extends StatelessWidget {
  const CobroBotonCirculo({super.key, required this.forma, required this.etiqueta, this.alPresionar});
  final CobroForma forma;
  final String etiqueta;

  /// Null: solo decorativo (la fila entera es la que se toca).
  final VoidCallback? alPresionar;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.medidas;
    final circulo = Material(
      color: t.colores.botonCirculo,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alPresionar,
        child: SizedBox.square(
          dimension: m.botonCirculo,
          child: Center(
            child: CobroTrazo(
              forma,
              tamano: forma == CobroForma.cruz ? m.iconoCirculo - 1 : m.iconoCirculo,
              trazo: 3,
              color: t.colores.texto,
            ),
          ),
        ),
      ),
    );
    if (alPresionar == null) return ExcludeSemantics(child: circulo);
    return Semantics(
      container: true,
      button: true,
      label: etiqueta,
      excludeSemantics: true,
      child: Tooltip(message: etiqueta, child: circulo),
    );
  }
}

/// Grupo de filas: fondo contenedor, radio 26, sin borde ni sombra, 8 más adentro que el margen
/// de la pantalla (queda a 24 del borde) y separadores con sangría a ambos lados. [sangria] es la
/// sangría izquierda (por defecto la del texto de una fila sin ícono; con ícono, [sangriaConIcono]);
/// [sangrias] permite una por separador.
class CobroGrupo extends StatelessWidget {
  const CobroGrupo({super.key, required this.hijos, this.sangria, this.sangrias, this.margen = true});
  final List<Widget> hijos;
  final double? sangria;
  final List<double>? sangrias;

  /// false: sin el margen lateral extra (el contenedor ya lo pone).
  final bool margen;

  /// Sangría del separador bajo una fila con ícono: alineado con el texto (56).
  static double sangriaConIcono(CobroTokens t) => t.espacios.fila + t.medidas.iconoFila + t.espacios.m;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final base = sangria ?? t.espacios.fila;
    final filas = <Widget>[];
    for (var i = 0; i < hijos.length; i++) {
      if (i > 0) {
        final s = sangrias != null && i - 1 < sangrias!.length ? sangrias![i - 1] : base;
        filas.add(CobroSeparador(sangria: s));
      }
      filas.add(hijos[i]);
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: margen ? t.espacios.grupo : 0),
      child: Material(
        color: t.colores.contenedor,
        borderRadius: t.radios.bordeGrupo,
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: filas),
      ),
    );
  }
}

/// Línea de 1 px que no toca ningún extremo: [sangria] a la izquierda y el relleno de la fila a la
/// derecha.
class CobroSeparador extends StatelessWidget {
  const CobroSeparador({super.key, required this.sangria});
  final double sangria;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: sangria, right: context.tokens.espacios.fila),
    child: SizedBox(height: 1, child: ColoredBox(color: context.tokens.colores.separador)),
  );
}

/// Fila de lista: [inicio] (ícono o avatar), etiqueta, y a la derecha el valor (gris, alineado a la
/// derecha) o [fin]. Con [chevron] dibuja el chevron de "navega". Alto mínimo 46.
class CobroFila extends StatelessWidget {
  const CobroFila({
    super.key,
    this.etiqueta,
    this.inicio,
    this.valor,
    this.fin,
    this.chevron = false,
    this.alTocar,
    this.alto,
    this.estiloEtiqueta,
    this.lineasValor = 1,
    this.semantica,
    this.indicador,
    this.opaca = false,
    this.subtitulo,
    this.expandirEtiqueta = false,
    this.valorPista = false,
  });

  /// [valor] es una pista ("Obligatorio"): en el gris del chevron.
  final bool valorPista;

  /// Segunda línea bajo la etiqueta (13, gris). Con ella la etiqueta ocupa el espacio libre.
  final String? subtitulo;

  /// La etiqueta ocupa el espacio libre y [fin] queda a la derecha (filas de persona).
  final bool expandirEtiqueta;

  final String? etiqueta;
  final Widget? inicio;

  /// Junto a la etiqueta (p. ej. el punto de estado).
  final Widget? indicador;

  /// Atenuada y sin toque (opción no disponible).
  final bool opaca;
  final String? valor;
  final Widget? fin;
  final bool chevron;
  final VoidCallback? alTocar;
  final double? alto;
  final TextStyle? estiloEtiqueta;
  final int lineasValor;

  /// Etiqueta para lectores de pantalla (por defecto, etiqueta y valor).
  final String? semantica;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final fila = t.tipografia.fila;
    final persona = subtitulo != null || expandirEtiqueta;
    final estilo = (estiloEtiqueta ?? fila).copyWith(color: estiloEtiqueta?.color ?? c.texto);
    final contenido = ConstrainedBox(
      constraints: BoxConstraints(minHeight: alto ?? t.medidas.fila),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: e.fila, vertical: lineasValor > 1 ? e.sm : 0),
        child: Row(
          children: [
            if (inicio != null) ...[inicio!, SizedBox(width: e.m)],
            if (etiqueta != null && persona)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(etiqueta!, maxLines: 1, overflow: TextOverflow.ellipsis, style: estilo),
                    if (subtitulo != null)
                      Text(
                        subtitulo!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.tipografia.legal.copyWith(color: c.textoSecundario),
                      ),
                  ],
                ),
              )
            else if (etiqueta != null)
              Text(etiqueta!, style: estilo),
            if (indicador != null) ...[SizedBox(width: e.s), indicador!],
            SizedBox(width: e.sm),
            if (persona)
              ?fin
            else
              Expanded(
              child: valor == null
                  ? Align(alignment: Alignment.centerRight, child: fin ?? const SizedBox.shrink())
                  : Text(
                      valor!,
                      textAlign: TextAlign.right,
                      maxLines: lineasValor,
                      overflow: TextOverflow.ellipsis,
                      style: fila.copyWith(
                        color: valorPista ? c.placeholderObligatorio : c.textoSecundario,
                        height: lineasValor > 1 ? 1.35 : null,
                      ),
                    ),
            ),
            if (!persona && valor != null && fin != null) ...[SizedBox(width: e.s), fin!],
            if (chevron) ...[
              SizedBox(width: e.s),
              CobroTrazo(CobroForma.chevronDerecha, tamano: t.medidas.iconoChevron, trazo: 2.6, color: c.chevron),
            ],
          ],
        ),
      ),
    );
    final etiquetaSem = semantica ?? [?etiqueta, ?valor].join(', ');
    if (opaca) return Opacity(opacity: t.efectos.opacidadDeshabilitada, child: MergeSemantics(child: contenido));
    if (alTocar == null) return MergeSemantics(child: contenido);
    return Semantics(
      button: true,
      label: etiquetaSem,
      excludeSemantics: semantica != null,
      child: InkWell(onTap: alTocar, child: contenido),
    );
  }
}

/// Fila con campo de texto en línea: etiqueta a la izquierda, lo escrito a la derecha (gris).
class CobroFilaCampo extends StatelessWidget {
  const CobroFilaCampo({
    super.key,
    required this.etiqueta,
    required this.controlador,
    this.foco,
    this.pista,
    this.teclado,
    this.formateadores,
    this.alCambiar,
    this.alEnviar,
    this.accion,
    this.mayusculas = TextCapitalization.none,
    this.autollenado,
    this.error = false,
    this.indicador,
    this.prefijo,
    this.habilitado = true,
  });

  final String etiqueta;
  final TextEditingController controlador;
  final FocusNode? foco;
  final String? pista;
  final TextInputType? teclado;
  final List<TextInputFormatter>? formateadores;
  final ValueChanged<String>? alCambiar;
  final ValueChanged<String>? alEnviar;
  final TextInputAction? accion;
  final TextCapitalization mayusculas;
  final Iterable<String>? autollenado;

  /// Etiqueta en color de error.
  final bool error;

  /// Al lado de la etiqueta (p. ej. el punto de "dudoso").
  final Widget? indicador;

  /// Antes del campo, a la derecha (p. ej. bandera y prefijo del teléfono).
  final Widget? prefijo;
  final bool habilitado;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final fila = t.tipografia.fila;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: habilitado ? () => foco?.requestFocus() : null,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: t.medidas.fila),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: e.fila),
          child: Row(
            children: [
              ExcludeSemantics(child: Text(etiqueta, style: fila.copyWith(color: error ? c.error : c.texto))),
              if (indicador != null) ...[SizedBox(width: e.s), indicador!],
              SizedBox(width: e.sm),
              if (prefijo != null) ...[prefijo!, SizedBox(width: e.s)],
              Expanded(
                child: Semantics(
                  label: etiqueta,
                  child: TextField(
                    controller: controlador,
                    focusNode: foco,
                    enabled: habilitado,
                    textAlign: TextAlign.right,
                    keyboardType: teclado,
                    inputFormatters: formateadores,
                    onChanged: alCambiar,
                    onSubmitted: alEnviar,
                    textInputAction: accion,
                    textCapitalization: mayusculas,
                    autofillHints: autollenado,
                    style: fila.copyWith(color: c.textoSecundario),
                    cursorColor: c.primario,
                    decoration: decoracionSinCaja(pista: pista, estiloPista: fila.copyWith(color: c.placeholderObligatorio)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Punto de estado de 8 px.
class CobroPunto extends StatelessWidget {
  const CobroPunto({super.key, required this.color, this.semantica});
  final Color color;
  final String? semantica;

  @override
  Widget build(BuildContext context) {
    final lado = context.tokens.medidas.punto;
    return Semantics(
      label: semantica,
      excludeSemantics: semantica == null,
      child: Container(width: lado, height: lado, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
    );
  }
}

/// Fila de acción de un grupo: ícono de 24 en gris, texto de 17 y, a la derecha, un valor
/// opcional ("Hasta 2") y el chevron. Alto mínimo 58. [cargando]: spinner pequeño en lugar del
/// chevron. Sin [alTocar] queda deshabilitada.
class CobroFilaAccion extends StatelessWidget {
  const CobroFilaAccion({
    super.key,
    required this.texto,
    this.forma,
    this.icono,
    this.valor,
    this.alTocar,
    this.cargando = false,
  });
  final String texto;

  /// Ícono de trazo propio (cámara, imagen…) o, si no hay, un ícono de Material.
  final CobroForma? forma;
  final IconData? icono;
  final String? valor;
  final VoidCallback? alTocar;
  final bool cargando;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final m = t.medidas;
    final habilitada = alTocar != null;
    final contenido = ConstrainedBox(
      constraints: BoxConstraints(minHeight: m.fila),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: e.fila),
        child: Row(
          children: [
            if (forma != null)
              CobroTrazo(forma!, tamano: m.iconoFila, trazo: 1.7, color: c.iconoSecundario)
            else if (icono != null)
              Icon(icono, size: m.iconoFila, color: c.iconoSecundario),
            if (forma != null || icono != null) SizedBox(width: e.m),
            Expanded(
              child: Text(
                texto,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.tipografia.fila.copyWith(color: c.texto),
              ),
            ),
            if (valor != null) ...[
              SizedBox(width: e.s),
              Text(valor!, style: t.tipografia.valorFila.copyWith(color: c.textoSecundario)),
            ],
            SizedBox(width: e.s),
            if (cargando)
              SizedBox.square(
                dimension: m.iconoChevron,
                child: CircularProgressIndicator(strokeWidth: 2, color: c.textoSecundario),
              )
            else
              CobroTrazo(CobroForma.chevronDerecha, tamano: m.iconoChevron, trazo: 2.6, color: c.chevron),
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: habilitada,
      label: [texto, ?valor].join(', '),
      excludeSemantics: true,
      child: InkWell(onTap: alTocar, child: contenido),
    );
  }
}

/// Encabezado de pantalla: título (28, 700) y subtítulo (22, gris) alineados con los íconos de
/// las filas (24 más adentro que el margen de la pantalla). El subtítulo mide como mucho el ancho
/// del título más 10 % y ocupa a lo sumo 2 renglones (con elipsis).
class CobroEncabezado extends StatelessWidget {
  const CobroEncabezado({super.key, required this.titulo, this.subtitulo, this.colorSubtitulo, this.vivo = false});
  final String titulo;
  final String? subtitulo;

  /// Otro color para el subtítulo (p. ej. un aviso en ámbar).
  final Color? colorSubtitulo;

  /// Título y subtítulo cambian solos (escaneo): el lector de pantalla los anuncia.
  final bool vivo;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final estiloTitulo = t.tipografia.tituloEncabezado.copyWith(color: c.texto);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.espacios.textoSuelto),
      child: LayoutBuilder(
        builder: (context, limites) {
          final medida = TextPainter(
            text: TextSpan(text: titulo, style: estiloTitulo),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final anchoTitulo = medida.width;
          medida.dispose();
          final anchoSubtitulo = (anchoTitulo * 1.1).clamp(0, limites.maxWidth).toDouble();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, liveRegion: vivo, child: Text(titulo, style: estiloTitulo)),
              if (subtitulo != null) ...[
                SizedBox(height: t.espacios.subtituloArriba),
                SizedBox(
                  width: anchoSubtitulo,
                  child: Semantics(
                    liveRegion: vivo,
                    child: Text(
                      subtitulo!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.tipografia.subtituloModal.copyWith(color: colorSubtitulo ?? c.textoSecundario),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Texto de ayuda o legal bajo un grupo: 13, gris, alto 1.45, alineado con los íconos de las filas
/// (24 más adentro que el margen de la pantalla). El espacio de 16 sobre él lo pone la pantalla.
class CobroTextoAyuda extends StatelessWidget {
  const CobroTextoAyuda(this.texto, {super.key, this.color});
  final String texto;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.espacios.textoSuelto),
      child: Text(texto, style: t.tipografia.legal.copyWith(color: color ?? t.colores.textoSecundario)),
    );
  }
}

/// Buscador pill: alto 48, lupa y pista; a lo ancho de un grupo.
class CobroBuscador extends StatelessWidget {
  const CobroBuscador({
    super.key,
    required this.controlador,
    required this.pista,
    this.alCambiar,
    this.foco,
    this.autofoco = false,
  });
  final TextEditingController controlador;
  final String pista;
  final ValueChanged<String>? alCambiar;
  final FocusNode? foco;
  final bool autofoco;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final estilo = t.tipografia.cuerpo;
    return Container(
      height: t.medidas.buscador,
      // Es un campo: la misma sangría que un grupo.
      margin: EdgeInsets.symmetric(horizontal: e.grupo),
      padding: EdgeInsets.symmetric(horizontal: e.m),
      decoration: BoxDecoration(color: c.buscador, borderRadius: t.radios.bordeBuscador),
      child: Row(
        children: [
          CobroTrazo(CobroForma.lupa, tamano: t.medidas.iconoNav + 2, trazo: 2.2, color: c.iconoSecundario),
          SizedBox(width: e.sm),
          Expanded(
            child: TextField(
              controller: controlador,
              focusNode: foco,
              autofocus: autofoco,
              onChanged: alCambiar,
              textInputAction: TextInputAction.search,
              style: estilo.copyWith(color: c.texto),
              cursorColor: c.primario,
              decoration: decoracionSinCaja(pista: pista, estiloPista: estilo.copyWith(color: c.textoSecundario)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opción de [CobroMenuEmergente].
class CobroOpcionMenu<T> {
  const CobroOpcionMenu(this.valor, this.etiqueta);
  final T valor;
  final String etiqueta;
}

/// Disparador en texto primario con ⌃⌄ que abre un menú flotante (ancho 220) con check en la
/// opción elegida.
class CobroMenuEmergente<T> extends StatelessWidget {
  const CobroMenuEmergente({
    super.key,
    required this.opciones,
    required this.seleccionado,
    required this.alElegir,
    this.semantica,
  });
  final List<CobroOpcionMenu<T>> opciones;
  final T? seleccionado;
  final ValueChanged<T> alElegir;
  final String? semantica;

  Future<void> _abrir(BuildContext context) async {
    final caja = context.findRenderObject()! as RenderBox;
    final origen = caja.localToGlobal(Offset.zero);
    final elegido = await Navigator.of(context, rootNavigator: true).push<T>(
      _RutaMenu<T>(
        ancla: origen & caja.size,
        opciones: opciones,
        seleccionado: seleccionado,
        tokens: context.tokens,
        etiquetaBarrera: TextosCore.cerrar,
      ),
    );
    if (elegido != null) alElegir(elegido);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final actual = opciones.where((o) => o.valor == seleccionado).firstOrNull;
    final estilo = t.tipografia.subtitulo.copyWith(color: c.primario);
    return Semantics(
      button: true,
      label: [?semantica, ?actual?.etiqueta].join(', '),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: t.radios.bordeS,
        onTap: () => _abrir(context),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: t.espacios.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(actual?.etiqueta ?? '', style: estilo),
              SizedBox(width: t.espacios.xs),
              CobroArribaAbajo(color: c.primario),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chevrons ⌃⌄ apilados (selector de opciones).
class CobroArribaAbajo extends StatelessWidget {
  const CobroArribaAbajo({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    final lado = context.tokens.medidas.iconoChevron + 1;
    return SizedBox(
      width: lado,
      height: lado,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: CobroTrazo(CobroForma.chevronArriba, tamano: lado * 0.62, trazo: 3.2, color: color),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: CobroTrazo(CobroForma.chevronAbajo, tamano: lado * 0.62, trazo: 3.2, color: color),
          ),
        ],
      ),
    );
  }
}

class _RutaMenu<T> extends PopupRoute<T> {
  _RutaMenu({
    required this.ancla,
    required this.opciones,
    required this.seleccionado,
    required this.tokens,
    required this.etiquetaBarrera,
  });
  final Rect ancla;
  final List<CobroOpcionMenu<T>> opciones;
  final T? seleccionado;
  final CobroTokens tokens;
  final String etiquetaBarrera;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => etiquetaBarrera;

  @override
  Duration get transitionDuration => tokens.efectos.duracionFundido;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final t = tokens;
    final c = t.colores;
    final e = t.espacios;
    final m = t.medidas;
    final ef = t.efectos;
    final tamano = MediaQuery.sizeOf(context);
    final izquierda = ancla.left.clamp(e.s, tamano.width - m.anchoMenu - e.s);
    final abajo = ancla.bottom + e.s;
    final filas = <Widget>[];
    for (var i = 0; i < opciones.length; i++) {
      final o = opciones[i];
      final elegida = o.valor == seleccionado;
      if (i > 0) filas.add(CobroSeparador(sangria: e.m * 2 + e.sm - 2));
      filas.add(
        Semantics(
          button: true,
          selected: elegida,
          label: o.etiqueta,
          excludeSemantics: true,
          child: InkWell(
            onTap: () => Navigator.of(context).pop(o.valor),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: e.m, vertical: e.sm),
              child: Row(
                children: [
                  SizedBox(
                    width: e.m,
                    child: elegida ? CobroTrazo(CobroForma.check, tamano: e.m, trazo: 2.6, color: c.texto) : null,
                  ),
                  SizedBox(width: e.s + 2),
                  Expanded(child: Text(o.etiqueta, style: t.tipografia.fila.copyWith(color: c.texto))),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Stack(
      children: [
        Positioned(
          left: izquierda,
          top: abajo,
          width: m.anchoMenu,
          child: FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              alignment: Alignment.topLeft,
              scale: Tween<double>(begin: 0.9, end: 1).animate(CurvedAnimation(parent: animation, curve: ef.curvaModal)),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: t.radios.bordeMenu,
                  boxShadow: [
                    BoxShadow(color: ef.sombraMenu, blurRadius: 40, offset: const Offset(0, 10)),
                    BoxShadow(color: c.separador, spreadRadius: 0.5),
                  ],
                ),
                child: Material(
                  color: ef.fondoMenu,
                  borderRadius: t.radios.bordeMenu,
                  clipBehavior: Clip.antiAlias,
                  child: Column(mainAxisSize: MainAxisSize.min, children: filas),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Chip de frase rápida: píldora con fondo superficie.
class CobroChipFrase extends StatelessWidget {
  const CobroChipFrase({super.key, required this.texto, required this.alTocar});
  final String texto;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.colores.contenedor,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: t.espacios.fila, vertical: t.espacios.s),
          child: Text(texto, style: t.tipografia.chip.copyWith(color: t.colores.texto)),
        ),
      ),
    );
  }
}

/// Miniatura de 48 dentro de una fila (radio 12). [marcada]: borde ámbar de 2 px (imagen con
/// problema).
class CobroMiniaturaFila extends StatelessWidget {
  const CobroMiniaturaFila({super.key, required this.imagen, this.marcada = false, this.semantica});
  final ImageProvider? imagen;
  final bool marcada;
  final String? semantica;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final lado = t.medidas.miniaturaFila;
    return Semantics(
      image: true,
      label: semantica,
      excludeSemantics: true,
      child: Container(
        width: lado,
        height: lado,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: c.botonCirculo, borderRadius: t.radios.bordeMiniaturaFila),
        foregroundDecoration: marcada
            ? BoxDecoration(
                borderRadius: t.radios.bordeMiniaturaFila,
                border: Border.all(color: c.advertenciaIndicador, width: 2),
              )
            : null,
        child: imagen == null ? null : Image(image: imagen!, fit: BoxFit.cover, gaplessPlayback: true),
      ),
    );
  }
}
