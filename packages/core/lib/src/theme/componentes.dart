import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:material_ui/material_ui.dart';

import '../textos/textos_core.dart';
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

/// Botón de ícono grande con forma squircle.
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
    final forma = RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(t.radios.botonIcono));
    final habilitado = alPresionar != null;
    final fondo = primario && habilitado ? c.primario : c.superficie;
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

/// Pantalla modal de pantalla completa: botón cerrar, título grande, contenido desplazable y un
/// pie fijo (normalmente un [CobroBotonPrincipal]). Con [volver] el botón es "atrás" (pantallas
/// a las que se navega desde el menú).
class CobroScaffoldModal extends StatelessWidget {
  const CobroScaffoldModal({
    super.key,
    required this.titulo,
    required this.hijos,
    this.subtitulo,
    this.pie,
    this.alCerrar,
    this.accion,
    this.volver = false,
  });

  final String titulo;
  final String? subtitulo;
  final List<Widget> hijos;
  final Widget? pie;

  /// Por defecto, Navigator.maybePop.
  final VoidCallback? alCerrar;

  /// Acción opcional arriba a la derecha.
  final Widget? accion;
  final bool volver;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = t.espacios;
    return Scaffold(
      backgroundColor: t.colores.fondo,
      body: SafeArea(
        child: CobroContenido(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.only(top: e.s),
                child: Row(
                  children: [
                    CobroBotonIcono(
                      icono: volver ? Icons.arrow_back_rounded : Icons.close_rounded,
                      etiqueta: volver ? TextosCore.volver : TextosCore.cerrar,
                      alPresionar: alCerrar ?? () => Navigator.of(context).maybePop(),
                    ),
                    const Spacer(),
                    ?accion,
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(top: e.l, bottom: e.l),
                  children: [
                    Semantics(
                      header: true,
                      child: Text(titulo, style: t.tipografia.tituloPantalla.copyWith(color: t.colores.texto)),
                    ),
                    if (subtitulo != null) ...[
                      SizedBox(height: e.s),
                      Text(subtitulo!, style: t.tipografia.secundario.copyWith(color: t.colores.textoSecundario)),
                    ],
                    SizedBox(height: e.l),
                    ...hijos,
                  ],
                ),
              ),
              if (pie != null)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: e.m),
                  child: pie,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Título grande de pantalla (32, negrita) para pantallas que no son modales.
class CobroTituloPantalla extends StatelessWidget {
  const CobroTituloPantalla(this.texto, {super.key, this.subtitulo});
  final String texto;
  final String? subtitulo;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(texto, style: t.tipografia.tituloPantalla.copyWith(color: t.colores.texto)),
        ),
        if (subtitulo != null) ...[
          SizedBox(height: t.espacios.s),
          Text(subtitulo!, style: t.tipografia.secundario.copyWith(color: t.colores.textoSecundario)),
        ],
      ],
    );
  }
}

/// Título de sección dentro de una pantalla.
class CobroSeccion extends StatelessWidget {
  const CobroSeccion(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.only(top: t.espacios.l, bottom: t.espacios.s),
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
      decoration: BoxDecoration(color: c.superficie, borderRadius: t.radios.pildora),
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

/// Zona para agregar archivos: título, subtítulo (p. ej. lo que falta) y un botón "+".
/// Lo agregado se muestra debajo ([hijos]).
class CobroZonaCarga extends StatelessWidget {
  const CobroZonaCarga({
    super.key,
    required this.titulo,
    required this.alAgregar,
    this.subtitulo,
    this.tonoSubtitulo = CobroTono.neutro,
    this.etiquetaAgregar = 'Agregar',
    this.hijos = const [],
  });

  final String titulo;
  final String? subtitulo;
  final CobroTono tonoSubtitulo;
  final VoidCallback? alAgregar;
  final String etiquetaAgregar;
  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return Container(
      padding: EdgeInsets.all(t.espacios.m),
      decoration: BoxDecoration(color: c.superficie, borderRadius: t.radios.bordeTarjeta),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: t.espacios.s),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titulo, style: t.tipografia.subtitulo.copyWith(color: c.texto)),
                      if (subtitulo != null) ...[
                        SizedBox(height: t.espacios.xs),
                        Text(subtitulo!, style: t.tipografia.secundario.copyWith(color: _colorTono(c, tonoSubtitulo))),
                      ],
                    ],
                  ),
                ),
              ),
              SizedBox(width: t.espacios.m),
              CobroBotonIcono(
                icono: Icons.add_rounded,
                etiqueta: etiquetaAgregar,
                alPresionar: alAgregar,
                primario: true,
              ),
            ],
          ),
          if (hijos.isNotEmpty) SizedBox(height: t.espacios.sm),
          ...hijos,
        ],
      ),
    );
  }
}

/// Fila con miniatura (p. ej. un documento agregado): imagen, título, subtítulo y acción de quitar.
class CobroFilaMiniatura extends StatelessWidget {
  const CobroFilaMiniatura({
    super.key,
    required this.miniatura,
    required this.titulo,
    this.subtitulo,
    this.tonoSubtitulo = CobroTono.neutro,
    this.alTocar,
    this.alQuitar,
    this.etiquetaQuitar = 'Quitar',
  });

  final Widget miniatura;
  final String titulo;
  final String? subtitulo;
  final CobroTono tonoSubtitulo;
  final VoidCallback? alTocar;
  final VoidCallback? alQuitar;
  final String etiquetaQuitar;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return InkWell(
      onTap: alTocar,
      borderRadius: t.radios.bordeM,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.espacios.xs, horizontal: t.espacios.xs),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: t.radios.bordeS,
              child: SizedBox.square(dimension: t.medidas.miniatura, child: miniatura),
            ),
            SizedBox(width: t.espacios.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: t.tipografia.cuerpo.copyWith(color: c.texto),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitulo != null)
                    Text(
                      subtitulo!,
                      style: t.tipografia.secundario.copyWith(color: _colorTono(c, tonoSubtitulo)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (alQuitar != null)
              IconButton(
                tooltip: etiquetaQuitar,
                onPressed: alQuitar,
                icon: Icon(Icons.close_rounded, color: c.textoSecundario, size: t.medidas.icono),
              ),
          ],
        ),
      ),
    );
  }
}

/// Campo de texto (alto 64, radio 24, sin borde). [aviso] marca un dato dudoso (p. ej. baja
/// confianza del OCR) sin bloquear; [error] sí indica un valor inválido.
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

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final conAviso = aviso != null && error == null;
    return TextFormField(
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
      obscureText: oculto,
      enabled: habilitado,
      readOnly: soloLectura,
      maxLength: maxLargo,
      minLines: lineas > 1 ? lineas : null,
      maxLines: oculto ? 1 : (lineas > 1 ? null : 1),
      style: t.tipografia.cuerpo.copyWith(color: habilitado ? c.texto : c.textoSecundario),
      cursorColor: c.primario,
      decoration: InputDecoration(
        labelText: etiqueta,
        errorText: error,
        helperText: conAviso ? aviso : ayuda,
        helperMaxLines: 3,
        errorMaxLines: 3,
        helperStyle: conAviso ? t.tipografia.secundario.copyWith(color: c.advertencia) : null,
        prefixText: prefijo,
        prefixStyle: t.tipografia.cuerpo.copyWith(color: c.textoSecundario),
        suffixIcon:
            sufijo ??
            (conAviso ? Icon(Icons.error_outline_rounded, color: c.advertencia, semanticLabel: 'Revisar') : null),
        alignLabelWithHint: lineas > 1,
      ),
    );
  }
}

/// Fila que lleva a otra pantalla (alto 56): ícono, título, valor y chevron.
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
    return InkWell(
      onTap: alTocar,
      borderRadius: t.radios.bordeM,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: t.medidas.alturaFila),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: t.espacios.s),
          child: Row(
            children: [
              if (icono != null) ...[Icon(icono, color: c.texto, size: t.medidas.icono), SizedBox(width: t.espacios.m)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(titulo, style: t.tipografia.cuerpo.copyWith(color: c.texto)),
                    if (subtitulo != null)
                      Text(subtitulo!, style: t.tipografia.secundario.copyWith(color: c.textoSecundario)),
                  ],
                ),
              ),
              if (valor != null) ...[
                SizedBox(width: t.espacios.s),
                Text(valor!, style: t.tipografia.secundario.copyWith(color: c.textoSecundario)),
              ],
              SizedBox(width: t.espacios.xs),
              Icon(Icons.chevron_right_rounded, color: c.textoTerciario, size: t.medidas.icono),
            ],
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
        color: seleccionado ? c.primario : c.superficie,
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
                  child: Text(texto, style: t.tipografia.secundario.copyWith(color: t.colores.texto)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botón principal (alto 64) con estados deshabilitado (alPresionar null) y cargando.
class CobroBotonPrincipal extends StatelessWidget {
  const CobroBotonPrincipal({super.key, required this.etiqueta, required this.alPresionar, this.cargando = false});
  final String etiqueta;
  final VoidCallback? alPresionar;
  final bool cargando;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return Semantics(
      liveRegion: cargando,
      child: FilledButton(
        onPressed: cargando ? null : alPresionar,
        style: cargando
            ? FilledButton.styleFrom(disabledBackgroundColor: c.primario, disabledForegroundColor: c.sobrePrimario)
            : null,
        child: cargando
            ? SizedBox.square(
                dimension: t.medidas.icono,
                child: CircularProgressIndicator(
                  strokeWidth: t.espacios.xs / 2 + 1,
                  color: c.sobrePrimario,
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
      decoration: BoxDecoration(color: c.superficie, borderRadius: t.radios.pildora),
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
        padding: EdgeInsets.all(t.espacios.m),
        decoration: BoxDecoration(color: c.superficie, borderRadius: t.radios.bordeTarjeta),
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

/// Opción de [mostrarCobroHojaOpciones].
class CobroOpcionHoja<T> {
  const CobroOpcionHoja({required this.valor, required this.etiqueta, this.icono, this.detalle});
  final T valor;
  final String etiqueta;
  final IconData? icono;
  final String? detalle;
}

/// Hoja inferior con una lista de opciones. Devuelve la elegida o null.
Future<T?> mostrarCobroHojaOpciones<T>(
  BuildContext context, {
  required List<CobroOpcionHoja<T>> opciones,
  String? titulo,
}) {
  // Sin esto, al cerrar la hoja el foco vuelve al último campo y reabre el teclado.
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    builder: (context) {
      final t = context.tokens;
      return Padding(
        padding: EdgeInsets.fromLTRB(t.espacios.margenPantalla, 0, t.espacios.margenPantalla, t.espacios.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (titulo != null)
              Padding(
                padding: EdgeInsets.only(bottom: t.espacios.s),
                child: Text(titulo, style: t.tipografia.titulo.copyWith(color: t.colores.texto)),
              ),
            for (final o in opciones) _FilaHoja(opcion: o, alTocar: () => Navigator.of(context).pop(o.valor)),
          ],
        ),
      );
    },
  );
}

class _FilaHoja extends StatelessWidget {
  const _FilaHoja({required this.opcion, required this.alTocar});
  final CobroOpcionHoja<Object?> opcion;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return InkWell(
      onTap: alTocar,
      borderRadius: t.radios.bordeM,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: t.medidas.alturaFila),
        child: Row(
          children: [
            if (opcion.icono != null) ...[
              Icon(opcion.icono, color: c.texto, size: t.medidas.icono),
              SizedBox(width: t.espacios.m),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(opcion.etiqueta, style: t.tipografia.cuerpo.copyWith(color: c.texto)),
                  if (opcion.detalle != null)
                    Text(opcion.detalle!, style: t.tipografia.secundario.copyWith(color: c.textoSecundario)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
