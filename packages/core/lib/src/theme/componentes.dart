import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:material_ui/material_ui.dart';

import '../textos/textos_core.dart';
import 'componentes_datos.dart';
import 'lista.dart';
import 'tokens.dart';

// Componentes compartidos del sistema visual (ADR-017). Los módulos arman sus pantallas con
// estos componentes y los tokens; nunca con colores ni tamaños literales.

/// Tono semántico para etiquetas de estado y mensajes. No hay tono "primario": el primario
/// sobre superficie no llega a 4.5:1 (ADR-017), así que ahí no se usa como color de texto.
enum CobroTono { neutro, exito, error, advertencia }

Color _colorTono(CobroColores c, CobroTono t) => switch (t) {
  CobroTono.neutro => c.textoSecundario,
  CobroTono.exito => c.exito,
  CobroTono.error => c.error,
  CobroTono.advertencia => c.advertencia,
};

/// Centra el contenido con el ancho máximo de formulario y el margen lateral de pantalla.
class CobroContenido extends StatelessWidget {
  const CobroContenido({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: t.medidas.anchoFormulario + 2 * t.espacios.margenPantalla),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: t.espacios.margenPantalla),
          child: child,
        ),
      ),
    );
  }
}

/// Botón circular de navegación o acción (48), con un ícono de Material. Fondo contenedor; con
/// [primario], el color primario (acción principal de una zona).
class CobroBotonIcono extends StatelessWidget {
  const CobroBotonIcono({
    super.key,
    required this.icono,
    required this.etiqueta,
    required this.alPresionar,
    this.primario = false,
  });

  final IconData icono;

  /// Texto para lectores de pantalla y tooltip.
  final String etiqueta;
  final VoidCallback? alPresionar;

  /// true: fondo primario (acción principal de una zona); false: fondo de superficie.
  final bool primario;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    const forma = CircleBorder();
    final habilitado = alPresionar != null;
    final fondo = primario && habilitado ? c.primario : c.contenedor;
    final frente = primario && habilitado ? c.sobrePrimario : (habilitado ? c.texto : c.textoTerciario);
    return Semantics(
      button: true,
      enabled: habilitado,
      label: etiqueta,
      excludeSemantics: true,
      child: Tooltip(
        message: etiqueta,
        child: Material(
          color: fondo,
          shape: forma,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: alPresionar,
            customBorder: forma,
            child: SizedBox.square(
              dimension: t.medidas.botonIcono,
              child: Icon(icono, color: frente, size: t.medidas.icono),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pantalla de un flujo (ruta con push, no modal): botón de navegación de 48 arriba a la
/// izquierda (6 bajo la barra de estado), encabezado 34 más abajo, contenido desplazable 32 bajo
/// el encabezado y un pie fijo opcional. Margen de pantalla 16; los grupos y textos sueltos ponen
/// su propia sangría. Con [volver] el botón es "atrás"; si no, "cerrar".
class CobroPantalla extends StatelessWidget {
  const CobroPantalla({
    super.key,
    required this.titulo,
    required this.hijos,
    this.subtitulo,
    this.pie,
    this.alCerrar,
    this.accion,
    this.volver = true,
    this.claveVolver,
  });

  final String titulo;
  final String? subtitulo;
  final List<Widget> hijos;
  final Widget? pie;

  /// Por defecto, Navigator.maybePop.
  final VoidCallback? alCerrar;

  /// Acción opcional arriba a la derecha (un [CobroBotonIcono]).
  final Widget? accion;
  final bool volver;
  final Key? claveVolver;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = t.espacios;
    final cerrar = alCerrar ?? () => Navigator.of(context).maybePop();
    return Scaffold(
      backgroundColor: t.colores.fondo,
      body: SafeArea(
        child: CobroContenido(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: e.navArriba),
              Row(
                children: [
                  CobroBotonNav(
                    key: claveVolver,
                    forma: volver ? CobroForma.chevronIzquierda : CobroForma.cruz,
                    etiqueta: volver ? TextosCore.volver : TextosCore.cerrar,
                    alPresionar: cerrar,
                  ),
                  const Spacer(),
                  ?accion,
                ],
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(top: e.encabezadoArriba, bottom: e.l),
                  children: [
                    CobroEncabezado(titulo: titulo, subtitulo: subtitulo),
                    SizedBox(height: e.grupoArriba),
                    ...hijos,
                  ],
                ),
              ),
              if (pie != null)
                Padding(
                  padding: EdgeInsets.only(top: e.m, bottom: e.m),
                  child: pie,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Título y subtítulo de una pantalla sin botón de navegación (login, inicio): el mismo
/// [CobroEncabezado].
class CobroTituloPantalla extends StatelessWidget {
  const CobroTituloPantalla(this.texto, {super.key, this.subtitulo});
  final String texto;
  final String? subtitulo;

  @override
  Widget build(BuildContext context) => CobroEncabezado(titulo: texto, subtitulo: subtitulo);
}

/// Título de sección dentro de una pantalla.
class CobroSeccion extends StatelessWidget {
  const CobroSeccion(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(top: t.espacios.l, bottom: t.espacios.s, left: t.espacios.textoSuelto, right: t.espacios.textoSuelto),
      child: Semantics(
        header: true,
        child: Text(texto, style: t.tipografia.subtitulo.copyWith(color: t.colores.texto)),
      ),
    );
  }
}

/// Opción de un [CobroSegmentado].
class CobroSegmento<T> {
  const CobroSegmento(this.valor, this.etiqueta);
  final T valor;
  final String etiqueta;
}

/// Control segmentado en forma de píldora.
class CobroSegmentado<T> extends StatelessWidget {
  const CobroSegmentado({super.key, required this.opciones, required this.seleccionado, required this.alCambiar});

  final List<CobroSegmento<T>> opciones;
  final T seleccionado;
  final ValueChanged<T>? alCambiar;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return Container(
      height: t.medidas.alturaFila,
      padding: EdgeInsets.all(t.espacios.xs),
      decoration: BoxDecoration(color: c.contenedor, borderRadius: t.radios.pildora),
      child: Row(
        children: [
          for (final o in opciones)
            Expanded(
              child: Semantics(
                button: true,
                selected: o.valor == seleccionado,
                child: Material(
                  color: o.valor == seleccionado ? c.primario : Colors.transparent,
                  shape: RoundedRectangleBorder(borderRadius: t.radios.pildora),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: alCambiar == null ? null : () => alCambiar!(o.valor),
                    child: Center(
                      child: Text(
                        o.etiqueta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.tipografia.etiqueta.copyWith(
                          color: o.valor == seleccionado ? c.sobrePrimario : c.textoSecundario,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Campo de texto con el estilo de todos los campos (el de "Número de cédula"): caja de radio 20,
/// etiqueta pequeña arriba y el valor abajo, sin bordes. [aviso] marca un dato dudoso (p. ej. baja
/// confianza del OCR) sin bloquear; [error] sí indica un valor inválido. [fondo]: color de la caja
/// (por defecto superficie; dentro de una tarjeta de superficie, el fondo).
class CobroCampo extends StatelessWidget {
  const CobroCampo({
    super.key,
    required this.etiqueta,
    this.controller,
    this.valorInicial,
    this.alCambiar,
    this.alEnviar,
    this.validador,
    this.teclado,
    this.formateadores,
    this.accionTeclado,
    this.autocompletar,
    this.error,
    this.aviso,
    this.ayuda,
    this.oculto = false,
    this.habilitado = true,
    this.soloLectura = false,
    this.maxLargo,
    this.lineas = 1,
    this.prefijo,
    this.sufijo,
    this.focusNode,
    this.pista,
    this.fondo,
    this.capitalizacion = TextCapitalization.none,
  });

  final String etiqueta;
  final TextEditingController? controller;
  final String? valorInicial;
  final ValueChanged<String>? alCambiar;
  final ValueChanged<String>? alEnviar;
  final FormFieldValidator<String>? validador;
  final TextInputType? teclado;
  final List<TextInputFormatter>? formateadores;
  final TextInputAction? accionTeclado;
  final Iterable<String>? autocompletar;
  final String? error;
  final String? aviso;
  final String? ayuda;
  final bool oculto;
  final bool habilitado;
  final bool soloLectura;
  final int? maxLargo;
  final int lineas;
  final String? prefijo;
  final Widget? sufijo;
  final FocusNode? focusNode;

  /// Placeholder del valor.
  final String? pista;
  final Color? fondo;
  final TextCapitalization capitalizacion;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final conAviso = aviso != null && error == null;
    final estiloValor = t.tipografia.cuerpo.copyWith(color: habilitado ? c.texto : c.textoSecundario);
    return CobroCajaCampo(
      etiqueta: etiqueta,
      fondo: fondo,
      dudoso: conAviso,
      child: TextFormField(
        controller: controller,
        initialValue: controller == null ? valorInicial : null,
        focusNode: focusNode,
        onChanged: alCambiar,
        onFieldSubmitted: alEnviar,
        validator: validador,
        keyboardType: lineas > 1 ? TextInputType.multiline : teclado,
        inputFormatters: formateadores,
        textInputAction: accionTeclado,
        autofillHints: autocompletar,
        textCapitalization: capitalizacion,
        obscureText: oculto,
        enabled: habilitado,
        readOnly: soloLectura,
        maxLength: maxLargo,
        minLines: lineas > 1 ? lineas : null,
        maxLines: oculto ? 1 : (lineas > 1 ? null : 1),
        style: estiloValor,
        cursorColor: c.primario,
        decoration: decoracionSinCaja(
          pista: pista,
          estiloPista: t.tipografia.cuerpo.copyWith(color: c.textoTerciario),
        ).copyWith(
          errorText: error,
          helperText: conAviso ? aviso : ayuda,
          helperMaxLines: 3,
          errorMaxLines: 3,
          helperStyle: t.tipografia.nota.copyWith(color: conAviso ? c.advertencia : c.textoSecundario),
          errorStyle: t.tipografia.nota.copyWith(color: c.error),
          counterText: '',
          prefixText: prefijo,
          prefixStyle: estiloValor,
          suffixIcon:
              sufijo ??
              (conAviso ? Icon(Icons.error_outline_rounded, color: c.advertencia, semanticLabel: 'Revisar') : null),
          suffixIconConstraints: BoxConstraints.tight(Size.square(t.medidas.icono)),
        ),
      ),
    );
  }
}

/// Fila de un grupo que lleva a otra pantalla: la geometría de [CobroFilaAccion] (alto mínimo 58,
/// ícono de 24 en gris, texto de 17, valor de 15 y chevron de 14) con un subtítulo opcional. Va
/// dentro de un [CobroGrupo].
class CobroFilaNavegable extends StatelessWidget {
  const CobroFilaNavegable({
    super.key,
    required this.titulo,
    required this.alTocar,
    this.icono,
    this.valor,
    this.subtitulo,
  });

  final String titulo;
  final VoidCallback? alTocar;
  final IconData? icono;
  final String? valor;
  final String? subtitulo;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final m = t.medidas;
    return Semantics(
      button: true,
      label: [titulo, ?subtitulo, ?valor].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: alTocar,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: m.fila),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: e.fila, vertical: subtitulo == null ? 0 : e.s),
            child: Row(
              children: [
                if (icono != null) ...[Icon(icono, color: c.iconoSecundario, size: m.iconoFila), SizedBox(width: e.m)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.tipografia.fila.copyWith(color: c.texto)),
                      if (subtitulo != null)
                        Text(subtitulo!, style: t.tipografia.valorFila.copyWith(color: c.textoSecundario)),
                    ],
                  ),
                ),
                if (valor != null) ...[
                  SizedBox(width: e.s),
                  Text(valor!, style: t.tipografia.valorFila.copyWith(color: c.textoSecundario)),
                ],
                SizedBox(width: e.s),
                CobroTrazo(CobroForma.chevronDerecha, tamano: m.iconoChevron, trazo: 2.6, color: c.chevron),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Chip en forma de píldora.
class CobroChip extends StatelessWidget {
  const CobroChip({super.key, required this.etiqueta, this.seleccionado = false, this.alTocar, this.icono});
  final String etiqueta;
  final bool seleccionado;
  final VoidCallback? alTocar;
  final IconData? icono;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final frente = seleccionado ? c.sobrePrimario : c.texto;
    return Semantics(
      button: alTocar != null,
      selected: seleccionado,
      child: Material(
        color: seleccionado ? c.primario : c.contenedor,
        shape: RoundedRectangleBorder(borderRadius: t.radios.pildora),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: t.espacios.m, vertical: t.espacios.s),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icono != null) ...[
                  Icon(icono, size: t.tipografia.secundario.fontSize, color: frente),
                  SizedBox(width: t.espacios.xs),
                ],
                Flexible(
                  child: Text(
                    etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.tipografia.secundario.copyWith(color: frente, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fila de opción (alto 56): título a la izquierda y el valor elegido como chip a la derecha.
/// [error] se muestra debajo (p. ej. por qué un fiador está bloqueado).
class CobroFilaOpcion extends StatelessWidget {
  const CobroFilaOpcion({
    super.key,
    required this.titulo,
    required this.valor,
    required this.alTocar,
    this.valorSeleccionado = true,
    this.detalle,
    this.error,
  });

  final String titulo;
  final String valor;
  final VoidCallback? alTocar;

  /// false: el chip se muestra como "sin elegir" (p. ej. "Ninguno").
  final bool valorSeleccionado;
  final String? detalle;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return InkWell(
      onTap: alTocar,
      borderRadius: t.radios.bordeM,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: t.medidas.alturaFila),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: t.espacios.s),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(titulo, style: t.tipografia.cuerpo.copyWith(color: c.texto)),
                  ),
                  SizedBox(width: t.espacios.s),
                  Flexible(
                    child: CobroChip(etiqueta: valor, seleccionado: valorSeleccionado, alTocar: alTocar),
                  ),
                ],
              ),
              if (detalle != null)
                Padding(
                  padding: EdgeInsets.only(top: t.espacios.xs),
                  child: Text(detalle!, style: t.tipografia.secundario.copyWith(color: c.textoSecundario)),
                ),
              if (error != null)
                Padding(
                  padding: EdgeInsets.only(top: t.espacios.xs),
                  child: Text(error!, style: t.tipografia.secundario.copyWith(color: c.error)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Casilla de verificación con texto (p. ej. consentimiento).
class CobroCasilla extends StatelessWidget {
  const CobroCasilla({super.key, required this.valor, required this.alCambiar, required this.texto});
  final bool valor;
  final ValueChanged<bool>? alCambiar;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return MergeSemantics(
      child: InkWell(
        onTap: alCambiar == null ? null : () => alCambiar!(!valor),
        borderRadius: t.radios.bordeM,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: t.espacios.s),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(value: valor, onChanged: alCambiar == null ? null : (v) => alCambiar!(v ?? false)),
              SizedBox(width: t.espacios.s),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: t.espacios.sm),
                  child: Text(texto, style: t.tipografia.secundario.copyWith(color: t.colores.textoSecundario)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botón principal: píldora de alto 50 y ancho completo. Deshabilitado (alPresionar null): fondo
/// superficie y texto gris. Cargando: indicador gris, deshabilitado. [secundario]: fondo superficie
/// y texto oscuro (p. ej. "Cancelar").
class CobroBotonPrincipal extends StatelessWidget {
  const CobroBotonPrincipal({
    super.key,
    required this.etiqueta,
    required this.alPresionar,
    this.cargando = false,
    this.secundario = false,
  });
  final String etiqueta;
  final VoidCallback? alPresionar;
  final bool cargando;
  final bool secundario;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return Semantics(
      liveRegion: cargando,
      child: FilledButton(
        onPressed: cargando ? null : alPresionar,
        style: secundario ? FilledButton.styleFrom(backgroundColor: c.contenedor, foregroundColor: c.texto) : null,
        child: cargando
            ? SizedBox.square(
                dimension: t.medidas.icono - 2,
                child: CircularProgressIndicator(
                  strokeWidth: t.espacios.xs / 2 + 0.5,
                  color: c.textoSecundario,
                  semanticsLabel: etiqueta,
                ),
              )
            : Text(etiqueta),
      ),
    );
  }
}

/// Etiqueta de estado (píldora con texto en el color del tono).
class CobroEtiquetaEstado extends StatelessWidget {
  const CobroEtiquetaEstado({super.key, required this.texto, this.tono = CobroTono.neutro});
  final String texto;
  final CobroTono tono;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: t.espacios.sm, vertical: t.espacios.xs),
      decoration: BoxDecoration(color: c.contenedor, borderRadius: t.radios.pildora),
      child: Text(texto, style: t.tipografia.pequena.copyWith(color: _colorTono(c, tono))),
    );
  }
}

/// Mensaje en línea (error, aviso, éxito o informativo) sobre superficie.
class CobroMensaje extends StatelessWidget {
  const CobroMensaje({super.key, required this.texto, this.tono = CobroTono.error});
  final String texto;
  final CobroTono tono;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final color = _colorTono(c, tono);
    final icono = switch (tono) {
      CobroTono.error => Icons.error_outline_rounded,
      CobroTono.advertencia => Icons.warning_amber_rounded,
      CobroTono.exito => Icons.check_circle_outline_rounded,
      _ => Icons.info_outline_rounded,
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        // Es un contenedor: va como un grupo (8 más adentro que el margen, radio 26).
        margin: EdgeInsets.symmetric(horizontal: t.espacios.grupo),
        padding: EdgeInsets.all(t.espacios.m),
        decoration: BoxDecoration(color: c.contenedor, borderRadius: t.radios.bordeGrupo),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icono, color: color, size: t.medidas.icono),
            SizedBox(width: t.espacios.sm),
            Expanded(
              child: Text(texto, style: t.tipografia.secundario.copyWith(color: c.texto)),
            ),
          ],
        ),
      ),
    );
  }
}
