import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

// Componentes de captura de datos (zona de carga con miniaturas, estado de una lectura, tarjeta de
// persona, campos agrupados, filas con chip y teléfono). Las medidas propias de cada componente
// viven aquí como constantes: los módulos no ponen tamaños ni colores literales (ADR-017).

/// Campo sin caja: anula los bordes del tema (que agregan relleno) dentro de un contenedor propio.
InputDecoration decoracionSinCaja({String? pista, TextStyle? estiloPista}) => InputDecoration(
  hintText: pista,
  hintStyle: estiloPista,
  isDense: true,
  filled: false,
  contentPadding: EdgeInsets.zero,
  border: InputBorder.none,
  enabledBorder: InputBorder.none,
  focusedBorder: InputBorder.none,
  disabledBorder: InputBorder.none,
  errorBorder: InputBorder.none,
  focusedErrorBorder: InputBorder.none,
);

/// Forma dibujada con trazo (ícono de línea con el grosor exacto del diseño).
enum CobroForma { cruz, mas, menos, chevronDerecha, chevronIzquierda, chevronAbajo, chevronArriba, check, camara, imagen, lupa }

/// Ícono de trazo en una caja de 24 unidades, escalado a [tamano]. [trazo] va en unidades de la
/// caja (como `stroke-width` de un SVG de 24×24).
class CobroTrazo extends StatelessWidget {
  const CobroTrazo(this.forma, {super.key, required this.tamano, required this.trazo, this.color});
  final CobroForma forma;
  final double tamano;
  final double trazo;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(tamano),
      painter: _PintorTrazo(forma, trazo, color ?? context.tokens.colores.texto),
    ),
  );
}

class _PintorTrazo extends CustomPainter {
  _PintorTrazo(this.forma, this.trazo, this.color);
  final CobroForma forma;
  final double trazo;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = trazo
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final camino = Path();
    switch (forma) {
      case CobroForma.cruz:
        camino
          ..moveTo(6, 6)
          ..lineTo(18, 18)
          ..moveTo(18, 6)
          ..lineTo(6, 18);
      case CobroForma.mas:
        camino
          ..moveTo(12, 5)
          ..lineTo(12, 19)
          ..moveTo(5, 12)
          ..lineTo(19, 12);
      case CobroForma.menos:
        camino
          ..moveTo(5, 12)
          ..lineTo(19, 12);
      case CobroForma.lupa:
        camino
          ..addOval(Rect.fromCircle(center: const Offset(10.5, 10.5), radius: 6.5))
          ..moveTo(15.5, 15.5)
          ..lineTo(20, 20);
      case CobroForma.chevronDerecha:
        camino
          ..moveTo(9, 6)
          ..lineTo(15, 12)
          ..lineTo(9, 18);
      case CobroForma.chevronIzquierda:
        camino
          ..moveTo(15, 6)
          ..lineTo(9, 12)
          ..lineTo(15, 18);
      case CobroForma.check:
        camino
          ..moveTo(5, 12.5)
          ..lineTo(10, 17.5)
          ..lineTo(19, 7);
      case CobroForma.chevronAbajo:
        camino
          ..moveTo(6, 9)
          ..lineTo(12, 15)
          ..lineTo(18, 9);
      case CobroForma.chevronArriba:
        camino
          ..moveTo(6, 15)
          ..lineTo(12, 9)
          ..lineTo(18, 15);
      case CobroForma.camara:
        // Cuerpo con la joroba del visor y el lente.
        camino
          ..moveTo(9.5, 4)
          ..lineTo(14.5, 4)
          ..lineTo(17, 7)
          ..lineTo(20, 7)
          ..arcToPoint(const Offset(22, 9), radius: const Radius.circular(2))
          ..lineTo(22, 18)
          ..arcToPoint(const Offset(20, 20), radius: const Radius.circular(2))
          ..lineTo(4, 20)
          ..arcToPoint(const Offset(2, 18), radius: const Radius.circular(2))
          ..lineTo(2, 9)
          ..arcToPoint(const Offset(4, 7), radius: const Radius.circular(2))
          ..lineTo(7, 7)
          ..close()
          ..addOval(Rect.fromCircle(center: const Offset(12, 13), radius: 3));
      case CobroForma.imagen:
        // Marco, sol y montaña.
        camino
          ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(3, 3, 18, 18), const Radius.circular(2)))
          ..addOval(Rect.fromCircle(center: const Offset(9, 9), radius: 2))
          ..moveTo(21, 15)
          ..lineTo(17.9, 11.9)
          ..arcToPoint(const Offset(15.1, 11.9), radius: const Radius.circular(2), clockwise: false)
          ..lineTo(6, 21);
    }
    canvas.drawPath(camino, p);
  }

  @override
  bool shouldRepaint(_PintorTrazo old) => old.forma != forma || old.trazo != trazo || old.color != color;
}

/// Botón circular pequeño (36) con un ícono de trazo. [fondo]: superficie; sin fondo si es false.
class CobroBotonCircular extends StatelessWidget {
  const CobroBotonCircular({
    super.key,
    required this.forma,
    required this.etiqueta,
    required this.alPresionar,
    this.fondo = true,
  });

  static const double lado = 36;

  final CobroForma forma;
  final String etiqueta;
  final VoidCallback? alPresionar;
  final bool fondo;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens.colores;
    final cruz = forma == CobroForma.cruz;
    return Semantics(
      container: true,
      button: true,
      label: etiqueta,
      excludeSemantics: true,
      child: Tooltip(
        message: etiqueta,
        child: Material(
          color: fondo ? c.contenedor : Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: alPresionar,
            child: SizedBox.square(
              dimension: lado,
              child: Center(child: CobroTrazo(forma, tamano: cruz ? 16 : 18, trazo: 2.4)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Zona de carga de imágenes. Sin [elementos]: alto 300, botón "+" centrado, [titulo] y
/// [subtitulo] (lo que falta). Con elementos: [tituloCargado], fila de miniaturas con el botón "+"
/// primero (desplazamiento horizontal) y debajo [estado] (p. ej. [CobroEstadoLectura]). Con
/// [mostrarAgregar] en false (ya están todas las imágenes) la fila no lleva el botón "+".
class CobroZonaCarga extends StatelessWidget {
  const CobroZonaCarga({
    super.key,
    required this.titulo,
    required this.alAgregar,
    required this.etiquetaAgregar,
    this.subtitulo,
    this.tituloCargado,
    this.elementos = const [],
    this.estado,
    this.mostrarAgregar = true,
  });

  static const double _altoVacia = 300;
  static const double _ladoBoton = 72;
  static const double _padding = 20;
  static const double _separacion = 14;
  static const double _entreMiniaturas = 10;

  final String titulo;
  final String? subtitulo;
  final VoidCallback? alAgregar;
  final String etiquetaAgregar;
  final String? tituloCargado;
  final List<Widget> elementos;
  final Widget? estado;
  final bool mostrarAgregar;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final decoracion = BoxDecoration(color: c.contenedor, borderRadius: t.radios.bordeTarjeta);
    if (elementos.isEmpty) {
      final forma = RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(t.radios.botonCarga));
      return Container(
        height: _altoVacia,
        decoration: decoracion,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Semantics(
              container: true,
              button: true,
              enabled: alAgregar != null,
              label: etiquetaAgregar,
              excludeSemantics: true,
              child: Tooltip(
                message: etiquetaAgregar,
                child: Material(
                  color: alAgregar == null ? c.textoTerciario : c.primario,
                  shape: forma,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: alAgregar,
                    customBorder: forma,
                    child: SizedBox.square(
                      dimension: _ladoBoton,
                      child: Center(child: CobroTrazo(CobroForma.mas, tamano: 28, trazo: 2.2, color: c.sobrePrimario)),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: t.espacios.m),
            Text(
              titulo,
              style: t.tipografia.titulo.copyWith(color: c.texto),
              textAlign: TextAlign.center,
            ),
            if (subtitulo != null) ...[
              const SizedBox(height: 2),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: t.espacios.m),
                child: Text(
                  subtitulo!,
                  style: t.tipografia.cuerpoMenor.copyWith(color: c.textoSecundario),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      );
    }
    const lado = CobroMiniaturaCarga.lado;
    return Container(
      decoration: decoracion,
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.symmetric(vertical: _padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tituloCargado != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: _padding),
              child: Semantics(
                header: true,
                child: Text(tituloCargado!, style: t.tipografia.seccionPequena.copyWith(color: c.texto)),
              ),
            ),
            const SizedBox(height: _separacion),
          ],
          SizedBox(
            height: lado,
            // La fila sangra hasta el borde del contenedor y no muestra barra; con mouse se arrastra.
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false, dragDevices: {...PointerDeviceKind.values}),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: _padding),
                itemCount: elementos.length + (mostrarAgregar ? 1 : 0),
                separatorBuilder: (_, _) => const SizedBox(width: _entreMiniaturas),
                itemBuilder: (context, i) => !mostrarAgregar
                    ? elementos[i]
                    : (i == 0
                          ? _BotonAgregarMiniatura(etiqueta: etiquetaAgregar, alPresionar: alAgregar)
                          : elementos[i - 1]),
              ),
            ),
          ),
          if (estado != null) ...[
            const SizedBox(height: _separacion),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: _padding),
              child: estado,
            ),
          ],
        ],
      ),
    );
  }
}

class _BotonAgregarMiniatura extends StatelessWidget {
  const _BotonAgregarMiniatura({required this.etiqueta, required this.alPresionar});
  final String etiqueta;
  final VoidCallback? alPresionar;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radios.miniatura));
    return Semantics(
      container: true,
      button: true,
      enabled: alPresionar != null,
      label: etiqueta,
      excludeSemantics: true,
      child: Tooltip(
        message: etiqueta,
        child: Material(
          color: t.colores.fondo,
          shape: forma,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: alPresionar,
            child: SizedBox.square(
              dimension: CobroMiniaturaCarga.lado,
              child: Center(
                child: CobroTrazo(
                  CobroForma.mas,
                  tamano: 28,
                  trazo: 1.8,
                  color: alPresionar == null ? t.colores.textoTerciario : t.colores.texto,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Miniatura cuadrada (92) de una imagen cargada: la imagen recortada al centro, la etiqueta
/// abajo a la izquierda sobre un degradado y el botón quitar arriba a la derecha.
class CobroMiniaturaCarga extends StatelessWidget {
  const CobroMiniaturaCarga({
    super.key,
    required this.imagen,
    required this.etiqueta,
    required this.etiquetaQuitar,
    this.alQuitar,
    this.alTocar,
    this.marcada = false,
  });

  static const double lado = 92;
  static const double _altoVelo = 46;
  static const double _ladoQuitar = 26;

  /// Normalmente `Image.memory(..., fit: BoxFit.cover)`: se recorta para llenar el cuadrado.
  final Widget imagen;
  final String etiqueta;
  final String etiquetaQuitar;
  final VoidCallback? alQuitar;
  final VoidCallback? alTocar;

  /// Borde de error: la imagen no sirve (p. ej. lado repetido o de otro documento).
  final bool marcada;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return SizedBox.square(
      dimension: lado,
      child: Container(
        foregroundDecoration: marcada
            ? BoxDecoration(
                border: Border.all(color: c.error, width: 2.5),
                borderRadius: BorderRadius.circular(t.radios.miniatura),
              )
            : null,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(t.radios.miniatura),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: c.avatarFondo),
              FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: imagen),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: _altoVelo,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [c.velo, c.velo.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: t.espacios.sm,
                right: t.espacios.s,
                bottom: t.espacios.s,
                child: Text(
                  etiqueta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.tipografia.pequena.copyWith(color: c.sobrePrimario, fontWeight: FontWeight.w700),
                ),
              ),
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(onTap: alTocar),
                ),
              ),
              if (alQuitar != null)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Semantics(
                    container: true,
                    button: true,
                    label: etiquetaQuitar,
                    excludeSemantics: true,
                    child: Tooltip(
                      message: etiquetaQuitar,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: c.sombra, blurRadius: 3, offset: const Offset(0, 1))],
                        ),
                        child: Material(
                          color: c.fondo,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: alQuitar,
                            child: SizedBox.square(
                              dimension: _ladoQuitar,
                              child: Center(child: CobroTrazo(CobroForma.cruz, tamano: 12, trazo: 3, color: c.texto)),
                            ),
                          ),
                        ),
                      ),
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

/// Estado de un proceso (p. ej. la lectura de un documento).
enum CobroEstadoProceso { procesando, correcto, dudoso, fallido }

/// Título en negrilla con un punto de color después (o un spinner si [estado] es procesando) y un
/// subtítulo opcional con el motivo.
class CobroEstadoLectura extends StatelessWidget {
  const CobroEstadoLectura({super.key, required this.estado, required this.titulo, this.subtitulo});

  static const double _punto = 10;

  final CobroEstadoProceso estado;
  final String titulo;
  final String? subtitulo;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final indicador = switch (estado) {
      CobroEstadoProceso.procesando => SizedBox.square(
        dimension: t.espacios.m,
        child: CircularProgressIndicator(strokeWidth: 2, color: c.textoSecundario),
      ),
      CobroEstadoProceso.correcto => _Punto(c.exito),
      CobroEstadoProceso.dudoso => _Punto(c.advertenciaIndicador),
      CobroEstadoProceso.fallido => _Punto(c.error),
    };
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(titulo, style: t.tipografia.destacado.copyWith(color: c.texto)),
              ),
              SizedBox(width: t.espacios.s),
              indicador,
            ],
          ),
          if (subtitulo != null) Text(subtitulo!, style: t.tipografia.nota.copyWith(color: c.textoSecundario)),
        ],
      ),
    );
  }
}

class _Punto extends StatelessWidget {
  const _Punto(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: CobroEstadoLectura._punto,
    height: CobroEstadoLectura._punto,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// Avatar circular (52) con una foto o, si no hay, un ícono de persona gris.
class CobroAvatar extends StatelessWidget {
  const CobroAvatar({super.key, this.imagen, this.lado = ladoBase});

  static const double ladoBase = 52;

  final ImageProvider? imagen;
  final double lado;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens.colores;
    return ExcludeSemantics(
      child: Container(
        width: lado,
        height: lado,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [c.avatarFondo, c.avatarDegradado],
          ),
        ),
        child: imagen == null
            ? Icon(Icons.person_rounded, size: lado * 0.67, color: c.avatarIcono)
            : Image(image: imagen!, fit: BoxFit.cover, gaplessPlayback: true),
      ),
    );
  }
}

/// Texto de una línea que, solo si no cabe, se desvanece hacia la derecha.
class CobroTextoDesvanecido extends StatelessWidget {
  const CobroTextoDesvanecido(this.texto, {super.key, required this.estilo});
  final String texto;
  final TextStyle estilo;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, restricciones) {
      final medida = TextPainter(
        text: TextSpan(text: texto, style: estilo),
        maxLines: 1,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final cabe = medida.width <= restricciones.maxWidth;
      medida.dispose();
      final linea = Text(texto, style: estilo, maxLines: 1, softWrap: false, overflow: TextOverflow.clip);
      if (cabe) return linea;
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => const LinearGradient(
          colors: [Colors.black, Colors.black, Colors.transparent],
          stops: [0, 0.78, 1],
        ).createShader(r),
        child: linea,
      );
    },
  );
}

/// Contenedor con los datos de una persona: avatar, nombre (una línea, se desvanece si no cabe),
/// un detalle (p. ej. la cédula) y un botón para plegar/desplegar [hijos].
/// Sin [alAlternar] es un encabezado fijo, solo lectura (sin botón ni [hijos]).
class CobroTarjetaPersona extends StatelessWidget {
  const CobroTarjetaPersona({
    super.key,
    required this.nombre,
    this.desplegado = false,
    this.alAlternar,
    this.etiquetaDesplegar = '',
    this.etiquetaPlegar = '',
    this.nombreVacio = false,
    this.detalle,
    this.avatar,
    this.hijos = const [],
  });

  final String nombre;

  /// true: [nombre] es un texto de ayuda (aún no hay nombre) y se muestra en gris.
  final bool nombreVacio;
  final String? detalle;
  final ImageProvider? avatar;
  final bool desplegado;
  final VoidCallback? alAlternar;
  final String etiquetaDesplegar;
  final String etiquetaPlegar;
  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return Container(
      padding: EdgeInsets.all(t.espacios.m),
      decoration: BoxDecoration(color: c.contenedor, borderRadius: t.radios.bordeTarjeta),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CobroAvatar(imagen: avatar),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CobroTextoDesvanecido(
                      nombre,
                      estilo: t.tipografia.destacado.copyWith(color: nombreVacio ? c.textoSecundario : c.texto),
                    ),
                    if (detalle != null && detalle!.isNotEmpty)
                      Text(
                        detalle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.tipografia.secundario.copyWith(color: c.textoSecundario),
                      ),
                  ],
                ),
              ),
              if (alAlternar != null) ...[
                SizedBox(width: t.espacios.s),
                CobroBotonCircular(
                  forma: desplegado ? CobroForma.chevronArriba : CobroForma.chevronAbajo,
                  etiqueta: desplegado ? etiquetaPlegar : etiquetaDesplegar,
                  alPresionar: alAlternar,
                  fondo: false,
                ),
              ],
            ],
          ),
          if (desplegado && alAlternar != null)
            for (final h in hijos) ...[SizedBox(height: t.espacios.sm), h],
        ],
      ),
    );
  }
}

/// Bloque blanco (radio 20) que agrupa campos separados por una línea con sangría.
class CobroGrupoCampos extends StatelessWidget {
  const CobroGrupoCampos({super.key, required this.hijos});
  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: t.colores.fondo, borderRadius: BorderRadius.circular(t.radios.bloque)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < hijos.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(left: CobroCampoEnLinea.sangria),
                child: SizedBox(height: 1, child: ColoredBox(color: t.colores.separador)),
              ),
            hijos[i],
          ],
        ],
      ),
    );
  }
}

/// Caja de un campo (el estilo de todos los campos): etiqueta pequeña arriba y el valor
/// ([child]) abajo, con sangría de 18. Por defecto superficie con radio 20; [fondo] y [radio]
/// cambian eso (dentro de un [CobroGrupoCampos] va transparente y sin radio). [dudoso] la resalta
/// con el fondo de aviso hasta que se confirma.
class CobroCajaCampo extends StatelessWidget {
  const CobroCajaCampo({
    super.key,
    required this.etiqueta,
    required this.child,
    this.fondo,
    this.radio,
    this.dudoso = false,
  });

  static const double sangria = 18;
  static const double _vertical = 10;

  final String etiqueta;
  final Widget child;
  final Color? fondo;
  final double? radio;
  final bool dudoso;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    // TODO(diseño): el campo con etiqueta arriba (login) no tiene diseño propio en el sistema
    // visual; toma la geometría de un grupo (radio 26, 8 más adentro que el margen).
    final caja = Container(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.symmetric(horizontal: t.espacios.grupo),
      decoration: BoxDecoration(
        color: dudoso ? c.avisoFondo : (fondo ?? c.contenedor),
        borderRadius: BorderRadius.circular(radio ?? t.radios.grupo),
      ),
      padding: EdgeInsets.symmetric(horizontal: t.espacios.fila, vertical: _vertical),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            etiqueta,
            style: t.tipografia.pequena.copyWith(color: c.textoSecundario, fontWeight: FontWeight.w400),
          ),
          const SizedBox(height: 2),
          child,
        ],
      ),
    );
    // Lectores de pantalla: la etiqueta visible se anuncia junto con el campo.
    return MergeSemantics(child: caja);
  }
}

/// Campo dentro de un [CobroGrupoCampos] (misma caja que [CobroCampo], sin fondo propio).
/// [dudoso] lo resalta con el fondo de aviso hasta que se confirma; [error] va dentro de la caja.
class CobroCampoEnLinea extends StatelessWidget {
  const CobroCampoEnLinea({
    super.key,
    required this.etiqueta,
    required this.controller,
    this.alCambiar,
    this.teclado,
    this.formateadores,
    this.dudoso = false,
    this.focusNode,
    this.capitalizacion = TextCapitalization.none,
    this.error,
  });

  static const double sangria = CobroCajaCampo.sangria;

  final String etiqueta;
  final TextEditingController controller;
  final ValueChanged<String>? alCambiar;
  final TextInputType? teclado;
  final List<TextInputFormatter>? formateadores;
  final bool dudoso;
  final FocusNode? focusNode;
  final TextCapitalization capitalizacion;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    return CobroCajaCampo(
      etiqueta: etiqueta,
      fondo: Colors.transparent,
      radio: 0,
      dudoso: dudoso,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        onChanged: alCambiar,
        keyboardType: teclado,
        inputFormatters: formateadores,
        textCapitalization: capitalizacion,
        cursorColor: c.primario,
        style: t.tipografia.cuerpo.copyWith(color: c.texto),
        decoration: decoracionSinCaja().copyWith(
          errorText: error,
          errorMaxLines: 3,
          errorStyle: t.tipografia.nota.copyWith(color: c.error),
        ),
      ),
    );
  }
}

/// Fila: ícono de contorno gris + etiqueta a la izquierda y un chip píldora con el valor y un
/// chevron a la derecha. [compacta]: fila dentro de un contenedor (chip blanco, texto menor).
class CobroFilaChip extends StatelessWidget {
  const CobroFilaChip({
    super.key,
    required this.icono,
    required this.titulo,
    required this.valor,
    required this.alTocar,
    this.valorSeleccionado = true,
    this.compacta = false,
    this.dudoso = false,
    this.detalle,
    this.error,
  });

  final IconData icono;
  final String titulo;
  final String valor;
  final VoidCallback? alTocar;

  /// false: el valor es un texto de ayuda ("Ninguno", "Opcional") y va en gris.
  final bool valorSeleccionado;
  final bool compacta;

  /// Resalta el chip con el fondo de aviso hasta que se confirma.
  final bool dudoso;
  final String? detalle;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final colorValor = valorSeleccionado ? c.texto : c.textoSecundario;
    final estiloValor = (compacta ? t.tipografia.secundario : t.tipografia.cuerpoMenor).copyWith(
      color: colorValor,
      fontWeight: valorSeleccionado ? FontWeight.w600 : FontWeight.w500,
    );
    final chip = Container(
      padding: compacta ? const EdgeInsets.fromLTRB(14, 8, 10, 8) : const EdgeInsets.fromLTRB(18, 10, 14, 10),
      decoration: BoxDecoration(
        color: dudoso ? c.avisoFondo : (compacta ? c.fondo : c.contenedor),
        borderRadius: t.radios.pildora,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(valor, maxLines: 1, overflow: TextOverflow.ellipsis, style: estiloValor),
          ),
          const SizedBox(width: 6),
          CobroTrazo(CobroForma.chevronDerecha, tamano: 16, trazo: 2.2, color: colorValor),
        ],
      ),
    );
    return MergeSemantics(
      child: InkWell(
        onTap: alTocar,
        borderRadius: t.radios.bordeM,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: compacta ? 52 : t.medidas.alturaFila),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compacta ? 0 : t.espacios.xs),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(icono, size: t.medidas.icono, color: c.iconoSecundario),
                    SizedBox(width: t.espacios.sm),
                    Text(
                      titulo,
                      style: (compacta ? t.tipografia.cuerpoMenor : t.tipografia.cuerpo).copyWith(color: c.texto),
                    ),
                    SizedBox(width: t.espacios.sm),
                    Expanded(
                      child: Align(alignment: Alignment.centerRight, child: chip),
                    ),
                  ],
                ),
                if (detalle != null)
                  Padding(
                    padding: EdgeInsets.only(top: t.espacios.xs, bottom: t.espacios.xs),
                    child: Text(detalle!, style: t.tipografia.nota.copyWith(color: c.textoSecundario)),
                  ),
                if (error != null)
                  Padding(
                    padding: EdgeInsets.only(top: t.espacios.xs, bottom: t.espacios.xs),
                    child: Text(error!, style: t.tipografia.nota.copyWith(color: c.error)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bandera de un país dentro de un círculo (24). Assets SVG locales de cobro_core
/// (flag-icons, MIT): nunca emojis ni descargas.
class CobroBandera extends StatelessWidget {
  const CobroBandera(this.pais, {super.key, this.lado = ladoBase});

  static const double ladoBase = 24;

  /// Países con bandera empaquetada (ISO 3166-1 alfa-2).
  static const Set<String> disponibles = {'CO', 'CR'};

  final String pais;
  final double lado;

  @override
  Widget build(BuildContext context) {
    final c = context.tokens.colores;
    final codigo = pais.toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: lado,
        height: lado,
        clipBehavior: Clip.antiAlias,
        foregroundDecoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: c.separador),
        ),
        decoration: BoxDecoration(shape: BoxShape.circle, color: c.avatarFondo),
        child: disponibles.contains(codigo)
            ? SvgPicture.asset('assets/banderas/${codigo.toLowerCase()}.svg', package: 'cobro_core', fit: BoxFit.cover)
            : null,
      ),
    );
  }
}

/// Campo de teléfono con la caja de todos los campos: [etiqueta] arriba y abajo bandera + chevron
/// (abre el selector de país) | prefijo | número.
class CobroCampoTelefono extends StatelessWidget {
  const CobroCampoTelefono({
    super.key,
    required this.pais,
    required this.prefijo,
    required this.controller,
    required this.etiqueta,
    required this.etiquetaPais,
    required this.alTocarPais,
    this.pista,
    this.alCambiar,
    this.formateadores,
    this.error,
  });

  final String pais;

  /// P. ej. "+506".
  final String prefijo;
  final TextEditingController controller;
  final String etiqueta;
  final String etiquetaPais;
  final VoidCallback? alTocarPais;

  /// Placeholder del número (p. ej. "8888 7777").
  final String? pista;
  final ValueChanged<String>? alCambiar;
  final List<TextInputFormatter>? formateadores;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = t.colores;
    final estilo = t.tipografia.cuerpo.copyWith(color: c.texto);
    return CobroCajaCampo(
      etiqueta: etiqueta,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Semantics(
                container: true,
                button: true,
                label: etiquetaPais,
                excludeSemantics: true,
                child: InkWell(
                  onTap: alTocarPais,
                  borderRadius: t.radios.bordeS,
                  child: Container(
                    padding: EdgeInsets.only(right: t.espacios.sm),
                    decoration: BoxDecoration(
                      border: Border(right: BorderSide(color: c.lineaCampo)),
                    ),
                    child: Row(
                      children: [
                        CobroBandera(pais),
                        const SizedBox(width: 6),
                        CobroTrazo(CobroForma.chevronDerecha, tamano: 14, trazo: 2.4, color: c.textoSecundario),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(width: t.espacios.sm),
              Text(prefijo, style: estilo.copyWith(fontWeight: FontWeight.w500)),
              SizedBox(width: t.espacios.sm),
              Expanded(
                child: TextField(
                  controller: controller,
                  onChanged: alCambiar,
                  keyboardType: TextInputType.phone,
                  inputFormatters: formateadores,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  cursorColor: c.primario,
                  style: estilo,
                  decoration: decoracionSinCaja(
                    pista: pista,
                    estiloPista: t.tipografia.cuerpo.copyWith(color: c.textoTerciario),
                  ),
                ),
              ),
            ],
          ),
          if (error != null)
            Padding(
              padding: EdgeInsets.only(top: t.espacios.xs),
              child: Text(error!, style: t.tipografia.nota.copyWith(color: c.error)),
            ),
        ],
      ),
    );
  }
}
