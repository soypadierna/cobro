import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'componentes_datos.dart';
import 'lista.dart';
import 'tokens.dart';

/// Componentes al estilo de Contactos del iPhone (ADR-026): píldora del cliente, botón pill
/// pequeño, filas de teléfono con "−" / "+", grupo de notas, letras de sección e índice A–Z.

/// Barra de una pantalla con el botón de volver (48) y, a 12, la píldora del cliente (estilo
/// WhatsApp): alto 48, foto de 40 y nombre 16 semibold. La píldora llega como máximo hasta donde
/// empezaría un botón de 48 a la derecha (238 en un ancho de 390); el nombre que no cabe termina en
/// puntos suspensivos.
class CobroBarraPersona extends StatelessWidget {
  const CobroBarraPersona({
    super.key,
    required this.alVolver,
    required this.etiquetaVolver,
    required this.nombre,
    this.imagen,
    this.claveVolver,
  });
  final VoidCallback alVolver;
  final String etiquetaVolver;
  final String nombre;
  final ImageProvider? imagen;
  final Key? claveVolver;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = t.espacios;
    final m = t.medidas;
    return LayoutBuilder(
      builder: (context, c) {
        final maximo = math.max(c.maxWidth - 2 * m.botonNav - 2 * e.sm, m.botonNav);
        return Row(
          children: [
            CobroBotonNav(key: claveVolver, forma: CobroForma.chevronIzquierda, etiqueta: etiquetaVolver, alPresionar: alVolver),
            SizedBox(width: e.sm),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maximo),
              child: CobroPildoraPersona(nombre: nombre, imagen: imagen),
            ),
          ],
        );
      },
    );
  }
}

/// Píldora con la foto (40) y el nombre de una persona.
class CobroPildoraPersona extends StatelessWidget {
  const CobroPildoraPersona({super.key, required this.nombre, this.imagen});
  final String nombre;
  final ImageProvider? imagen;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = t.espacios;
    final m = t.medidas;
    final borde = (m.botonNav - m.avatarPildora) / 2;
    return Semantics(
      label: nombre,
      excludeSemantics: true,
      child: Container(
        height: m.botonNav,
        padding: EdgeInsets.only(left: borde, right: e.m + borde / 2),
        decoration: ShapeDecoration(color: t.colores.contenedor, shape: const StadiumBorder()),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CobroAvatar(lado: m.avatarPildora, imagen: imagen),
            SizedBox(width: e.s + borde / 2),
            Flexible(
              child: Text(
                nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.tipografia.nombrePildora.copyWith(color: t.colores.texto),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Botón pill pequeño: alto 34, fondo contenedor y texto primario 15 semibold ("Agregar foto").
class CobroBotonPildora extends StatelessWidget {
  const CobroBotonPildora({super.key, required this.etiqueta, required this.alPresionar});
  final String etiqueta;
  final VoidCallback? alPresionar;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: etiqueta,
      excludeSemantics: true,
      child: Material(
        color: t.colores.contenedor,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alPresionar,
          child: Container(
            height: t.medidas.botonFoto,
            padding: EdgeInsets.symmetric(horizontal: t.espacios.m),
            alignment: Alignment.center,
            child: Text(etiqueta, style: t.tipografia.botonFoto.copyWith(color: t.colores.primario)),
          ),
        ),
      ),
    );
  }
}

/// Círculo de 22 en rojo con "−" (quitar) o en verde con "+" (añadir), como en Contactos.
class CobroCirculoContacto extends StatelessWidget {
  const CobroCirculoContacto({super.key, required this.anadir});
  final bool anadir;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final lado = t.medidas.circuloContacto;
    return ExcludeSemantics(
      child: Container(
        width: lado,
        height: lado,
        decoration: BoxDecoration(color: anadir ? c.anadir : c.eliminar, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: CobroTrazo(anadir ? CobroForma.mas : CobroForma.menos, tamano: lado * 0.7, trazo: 3, color: c.sobrePrimario),
      ),
    );
  }
}

/// Sangría del separador entre filas de teléfono: alineado con el tipo (después del círculo).
double sangriaTelefono(CobroTokens t) => t.espacios.fila + t.medidas.circuloContacto + t.espacios.sm;

/// Fila de teléfono estilo "añadir contacto": "−" rojo (sin [alQuitar] no aparece), el tipo con
/// chevron (abre el selector), una línea vertical y el número con su prefijo.
class CobroFilaTelefono extends StatelessWidget {
  const CobroFilaTelefono({
    super.key,
    required this.tipo,
    required this.prefijo,
    required this.controlador,
    required this.alElegirTipo,
    required this.alElegirPais,
    required this.etiquetaQuitar,
    required this.etiquetaPais,
    this.alQuitar,
    this.foco,
    this.formateadores,
    this.alCambiar,
    this.pista,
    this.error = false,
    this.claveTipo,
    this.clavePais,
    this.claveQuitar,
  });
  final String tipo;
  final String prefijo;
  final TextEditingController controlador;
  final VoidCallback alElegirTipo;
  final VoidCallback alElegirPais;
  final VoidCallback? alQuitar;
  final String etiquetaQuitar;
  final String etiquetaPais;
  final FocusNode? foco;
  final List<TextInputFormatter>? formateadores;
  final ValueChanged<String>? alCambiar;
  final String? pista;

  /// Número con formato inválido: en color de error.
  final bool error;
  final Key? claveTipo;
  final Key? clavePais;
  final Key? claveQuitar;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final m = t.medidas;
    final fila = t.tipografia.fila;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: m.fila),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: e.fila),
        child: Row(
          children: [
            SizedBox(
              width: m.circuloContacto,
              child: alQuitar == null
                  ? null
                  : Semantics(
                      button: true,
                      label: etiquetaQuitar,
                      excludeSemantics: true,
                      child: GestureDetector(
                        key: claveQuitar,
                        behavior: HitTestBehavior.opaque,
                        onTap: alQuitar,
                        child: const CobroCirculoContacto(anadir: false),
                      ),
                    ),
            ),
            SizedBox(width: e.sm),
            Semantics(
              button: true,
              label: tipo,
              excludeSemantics: true,
              child: GestureDetector(
                key: claveTipo,
                behavior: HitTestBehavior.opaque,
                onTap: alElegirTipo,
                child: SizedBox(
                  width: m.anchoTipoTelefono,
                  height: m.fila,
                  child: Row(
                    children: [
                      Flexible(child: Text(tipo, maxLines: 1, overflow: TextOverflow.ellipsis, style: fila.copyWith(color: c.texto))),
                      SizedBox(width: e.xs),
                      CobroTrazo(CobroForma.chevronDerecha, tamano: m.iconoChevron - 2, trazo: 2.6, color: c.chevron),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(width: 1, height: m.divisorTelefono, child: ColoredBox(color: c.separador)),
            SizedBox(width: e.sm),
            Semantics(
              button: true,
              label: '$etiquetaPais: $prefijo',
              excludeSemantics: true,
              child: GestureDetector(
                key: clavePais,
                behavior: HitTestBehavior.opaque,
                onTap: alElegirPais,
                child: Text(prefijo, style: fila.copyWith(color: error ? c.error : c.texto)),
              ),
            ),
            SizedBox(width: e.xs + 1),
            Expanded(
              child: Semantics(
                label: tipo,
                child: TextField(
                  controller: controlador,
                  focusNode: foco,
                  keyboardType: TextInputType.phone,
                  inputFormatters: formateadores,
                  onChanged: alCambiar,
                  style: fila.copyWith(color: error ? c.error : c.texto),
                  cursorColor: c.primario,
                  decoration: decoracionSinCaja(pista: pista, estiloPista: fila.copyWith(color: c.placeholderObligatorio)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Última fila de un grupo estilo Contactos: "+" verde y el texto ("añadir teléfono").
class CobroFilaAnadir extends StatelessWidget {
  const CobroFilaAnadir({super.key, required this.texto, required this.alTocar});
  final String texto;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = t.espacios;
    return Semantics(
      button: true,
      label: texto,
      excludeSemantics: true,
      child: InkWell(
        onTap: alTocar,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: t.medidas.fila),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: e.fila),
            child: Row(
              children: [
                const CobroCirculoContacto(anadir: true),
                SizedBox(width: e.sm),
                Text(texto, style: t.tipografia.fila.copyWith(color: t.colores.texto)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Grupo de notas estilo Contactos: la etiqueta arriba (13, gris) y el campo debajo, que se
/// escribe ahí mismo y crece un renglón cada vez que el texto lo necesita, sin límite de alto.
class CobroGrupoNotas extends StatelessWidget {
  const CobroGrupoNotas({
    super.key,
    required this.etiqueta,
    required this.controlador,
    required this.maximo,
    this.foco,
    this.alCambiar,
    this.claveCampo,
  });
  final String etiqueta;
  final TextEditingController controlador;
  final int maximo;
  final FocusNode? foco;
  final ValueChanged<String>? alCambiar;
  final Key? claveCampo;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final e = t.espacios;
    final ti = t.tipografia;
    return CobroGrupo(
      hijos: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => foco?.requestFocus(),
          child: Padding(
            padding: EdgeInsets.fromLTRB(e.fila, e.sm, e.fila, e.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExcludeSemantics(child: Text(etiqueta, style: ti.etiquetaCampo.copyWith(color: c.textoSecundario))),
                SizedBox(height: e.xs / 2),
                Semantics(
                  label: etiqueta,
                  child: TextField(
                    key: claveCampo,
                    controller: controlador,
                    focusNode: foco,
                    minLines: 1,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [LengthLimitingTextInputFormatter(maximo)],
                    onChanged: alCambiar,
                    style: ti.cuerpo.copyWith(color: c.texto),
                    cursorColor: c.primario,
                    decoration: decoracionSinCaja(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Letra de una sección de lista (A, B, C…): 13 semibold gris, alineada con el texto suelto.
class CobroLetraSeccion extends StatelessWidget {
  const CobroLetraSeccion(this.letra, {super.key, this.primera = false});
  final String letra;

  /// La primera sección no lleva el espacio de arriba (lo pone quien la contiene).
  final bool primera;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = t.espacios;
    return Padding(
      padding: EdgeInsets.only(left: e.textoSuelto, top: primera ? 0 : e.letraArriba, bottom: e.letraAbajo),
      child: Semantics(
        header: true,
        child: Text(letra, style: t.tipografia.letraSeccion.copyWith(color: t.colores.textoSecundario)),
      ),
    );
  }
}

/// Letras del índice alfabético, con la Ñ.
const List<String> letrasIndice = [
  'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'N', 'Ñ', //
  'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
];

/// Índice alfabético A–Z vertical (11 semibold gris, 3 entre letras). Tocar o deslizar sobre una
/// letra llama a [alElegir] con háptica suave (si el equipo la tiene).
class CobroIndiceAlfabetico extends StatefulWidget {
  const CobroIndiceAlfabetico({super.key, required this.alElegir, this.letras = letrasIndice, this.etiqueta});
  final ValueChanged<String> alElegir;
  final List<String> letras;
  final String? etiqueta;

  @override
  State<CobroIndiceAlfabetico> createState() => _EstadoIndice();
}

class _EstadoIndice extends State<CobroIndiceAlfabetico> {
  String? _ultima;

  void _en(Offset p, double altoLetra) {
    final i = (p.dy / altoLetra).floor().clamp(0, widget.letras.length - 1);
    final l = widget.letras[i];
    if (l == _ultima) return;
    _ultima = l;
    unawaitedHaptica();
    widget.alElegir(l);
  }

  void unawaitedHaptica() => HapticFeedback.selectionClick().ignore();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = t.espacios;
    final estilo = t.tipografia.indice.copyWith(color: t.colores.textoSecundario);
    final altoLetra = (estilo.fontSize ?? 0) * (estilo.height ?? 1) + e.indiceSeparacion;
    return Semantics(
      label: widget.etiqueta,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => _en(d.localPosition, altoLetra),
        onTapUp: (_) => _ultima = null,
        onVerticalDragStart: (d) => _en(d.localPosition, altoLetra),
        onVerticalDragUpdate: (d) => _en(d.localPosition, altoLetra),
        onVerticalDragEnd: (_) => _ultima = null,
        child: SizedBox(
          width: t.medidas.anchoIndice,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final l in widget.letras)
                SizedBox(
                  key: Key('indice.$l'),
                  height: altoLetra,
                  child: Center(child: Text(l, style: estilo)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pie con el botón grande de una pantalla: a 40 de cada borde (alineado con los íconos de las
/// filas), pegado al borde inferior seguro y con al menos 16 si el equipo no tiene inset abajo.
class CobroPieBoton extends StatelessWidget {
  const CobroPieBoton({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final e = context.tokens.espacios;
    final lado = e.margenPantalla + e.textoSuelto;
    final abajo = math.max(e.m - MediaQuery.viewPaddingOf(context).bottom, 0).toDouble();
    return Padding(padding: EdgeInsets.fromLTRB(lado, e.s, lado, abajo), child: child);
  }
}
