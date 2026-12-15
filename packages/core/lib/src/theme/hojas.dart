import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode, CupertinoSheetRoute, DatePickerDateOrder, showCupertinoSheet;
import 'package:material_ui/material_ui.dart';

import '../textos/textos_core.dart';
import 'componentes.dart';
import 'componentes_datos.dart';
import 'tokens.dart';

// Todos los modales de la app son hojas estilo iOS (CupertinoSheetRoute del SDK): la pantalla de
// atrás se encoge y la hoja se cierra arrastrando hacia abajo. Pantallas modales completas (p. ej.
// "Nueva solicitud") con [CobroPaginaHoja]; hojas sobre una pantalla con [mostrarCobroHoja].

/// Hueco superior mínimo (fracción del alto) de las hojas: el del SDK.
const double _huecoMinimo = 0.08;

/// Hueco superior para que una hoja mida [altoContenido] (lógico) más el margen inferior seguro.
double _huecoPara(BuildContext context, double altoContenido) {
  final mq = MediaQuery.of(context);
  final alto = mq.size.height;
  if (alto <= 0) return _huecoMinimo;
  final hueco = 1 - (altoContenido + mq.padding.bottom) / alto;
  return hueco.clamp(_huecoMinimo, 0.9);
}

/// Página de go_router que se muestra como hoja (pantalla modal completa). El contenido recibe el
/// controlador de desplazamiento de la hoja como [PrimaryScrollController]: al llegar arriba,
/// arrastrar hacia abajo la cierra.
class CobroPaginaHoja<T> extends Page<T> {
  const CobroPaginaHoja({super.key, super.name, super.arguments, super.restorationId, required this.child});
  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => CupertinoSheetRoute<T>(
    settings: this,
    scrollableBuilder: (context, controller) => PrimaryScrollController(controller: controller, child: child),
  );
}

/// Muestra una hoja con [builder]. Sin [altoContenido] ocupa casi toda la pantalla (para hojas con
/// campos de texto: el teclado no tapa el contenido); con él, la hoja mide eso.
Future<T?> mostrarCobroHoja<T>(BuildContext context, {required WidgetBuilder builder, double? altoContenido}) {
  // Sin esto, al cerrar la hoja el foco vuelve al último campo y reabre el teclado.
  FocusManager.instance.primaryFocus?.unfocus();
  return showCupertinoSheet<T>(
    context: context,
    topGap: altoContenido == null ? null : _huecoPara(context, altoContenido),
    scrollableBuilder: (context, controller) => PrimaryScrollController(
      controller: controller,
      child: Material(
        color: context.tokens.colores.fondo,
        child: Builder(builder: builder),
      ),
    ),
  );
}

/// Contenido de una hoja: título y botón cerrar en una fila, y debajo [hijos] (desplazables) y un
/// [pie] fijo opcional.
class CobroHoja extends StatelessWidget {
  const CobroHoja({super.key, required this.titulo, required this.hijos, this.pie, this.desplazable = true});

  static const double altoEncabezado = 76;

  final String titulo;
  final List<Widget> hijos;
  final Widget? pie;

  /// false: [hijos] en una columna sin desplazamiento (pueden usar Expanded).
  final bool desplazable;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = t.espacios;
    final encabezado = SizedBox(
      height: altoEncabezado,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(titulo, style: t.tipografia.titulo.copyWith(color: t.colores.texto)),
            ),
          ),
          SizedBox(width: e.sm),
          CobroBotonCircular(
            forma: CobroForma.cruz,
            etiqueta: TextosCore.cerrar,
            alPresionar: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
    // Solo las hojas desplazables tienen campos: las demás no reservan lugar para el teclado
    // (en Android puede estar terminando de cerrarse al abrir la hoja).
    final abajo = e.l + (desplazable ? MediaQuery.viewInsetsOf(context).bottom : 0);
    // Mismo ancho máximo que las pantallas (en escritorio la hoja no se estira a todo lo ancho).
    return SafeArea(
      top: false,
      child: CobroContenido(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            encabezado,
            if (desplazable)
              Expanded(
                child: ListView(
                  padding: EdgeInsets.only(bottom: pie == null ? abajo : e.m),
                  children: hijos,
                ),
              )
            else
              ...hijos,
            if (pie != null)
              Padding(
                padding: EdgeInsets.only(top: desplazable ? 0 : e.m, bottom: abajo),
                child: pie,
              ),
            if (pie == null && !desplazable) SizedBox(height: abajo),
          ],
        ),
      ),
    );
  }
}

/// Opción de [mostrarCobroHojaOpciones].
class CobroOpcionHoja<T> {
  const CobroOpcionHoja({required this.valor, required this.etiqueta, this.icono, this.inicio, this.detalle});
  final T valor;
  final String etiqueta;
  final IconData? icono;

  /// En lugar de [icono]: un widget al inicio (p. ej. [CobroBandera]).
  final Widget? inicio;
  final String? detalle;
}

/// Hoja con una lista de opciones (mide lo que su contenido). Devuelve la elegida o null.
Future<T?> mostrarCobroHojaOpciones<T>(
  BuildContext context, {
  required List<CobroOpcionHoja<T>> opciones,
  required String titulo,
}) {
  final t = context.tokens;
  final fila = math.max(t.medidas.alturaFila, 64.0);
  return mostrarCobroHoja<T>(
    context,
    altoContenido: CobroHoja.altoEncabezado + opciones.length * fila + t.espacios.l,
    builder: (context) => CobroHoja(
      titulo: titulo,
      hijos: [for (final o in opciones) _FilaHoja(opcion: o, alTocar: () => Navigator.of(context).pop(o.valor))],
    ),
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
            if (opcion.inicio != null) ...[
              opcion.inicio!,
              SizedBox(width: t.espacios.m),
            ] else if (opcion.icono != null) ...[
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

/// Hoja con un selector de fecha (ruedas estilo iOS, orden día/mes/año). Devuelve la fecha al tocar
/// [etiquetaListo] (aunque no cambie: abrir y aceptar la confirma) o null si se cierra.
Future<DateTime?> mostrarCobroSelectorFecha(
  BuildContext context, {
  required String titulo,
  required String etiquetaListo,
  required DateTime inicial,
  required DateTime primera,
  required DateTime ultima,
}) {
  const altoRuedas = 216.0;
  final t = context.tokens;
  var elegida = inicial;
  return mostrarCobroHoja<DateTime>(
    context,
    altoContenido: CobroHoja.altoEncabezado + altoRuedas + t.espacios.m + t.medidas.alturaBoton + t.espacios.l,
    builder: (context) => CobroHoja(
      titulo: titulo,
      desplazable: false,
      hijos: [
        // Flexible: si el SDK deja la hoja unos píxeles más baja, las ruedas se encogen.
        Flexible(
          child: SizedBox(
            height: altoRuedas,
            child: CupertinoDatePicker(
              key: const Key('hoja.fecha'),
              mode: CupertinoDatePickerMode.date,
              dateOrder: DatePickerDateOrder.dmy,
              initialDateTime: inicial,
              minimumDate: primera,
              maximumDate: ultima,
              onDateTimeChanged: (f) => elegida = f,
            ),
          ),
        ),
      ],
      pie: CobroBotonPrincipal(
        key: const Key('hoja.listo'),
        etiqueta: etiquetaListo,
        alPresionar: () => Navigator.of(context).pop(elegida),
      ),
    ),
  );
}

/// Hoja con una imagen a pantalla completa (se puede ampliar con los dedos o la rueda).
Future<void> mostrarCobroVisorImagen(BuildContext context, {required String titulo, required ImageProvider imagen}) =>
    mostrarCobroHoja<void>(
      context,
      builder: (context) => CobroHoja(
        titulo: titulo,
        desplazable: false,
        hijos: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: context.tokens.espacios.l),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(context.tokens.radios.bloque),
                child: ColoredBox(
                  color: context.tokens.colores.superficie,
                  child: InteractiveViewer(
                    maxScale: 6,
                    child: Center(
                      child: Image(image: imagen, fit: BoxFit.contain, gaplessPlayback: true),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
