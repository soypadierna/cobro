import 'package:cobro_core/cobro_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../preparacion/geometria.dart' show razonId1;
import '../textos.dart';

enum DecisionVistaPrevia { usar, repetir }

/// Vista previa de las fotos preparadas (recortadas y orientadas) antes de analizarlas
/// (ADR-021). Un null en [imagenes] es una foto donde no se detectó el documento: entonces solo
/// se puede repetir.
Future<DecisionVistaPrevia?> mostrarVistaPrevia(
  BuildContext context, {
  required List<Uint8List?> imagenes,
  required bool camara,
}) {
  final todas = imagenes.every((i) => i != null);
  final varias = imagenes.length > 1;
  final repetir = camara ? TextosSolicitud.tomarDeNuevo : (varias ? TextosSolicitud.elegirOtras : TextosSolicitud.elegirOtra);
  final titulo = todas
      ? (varias ? TextosSolicitud.revisaFotos : TextosSolicitud.revisaFoto)
      : (varias ? TextosSolicitud.documentoNoDetectadoEn : TextosSolicitud.documentoNoDetectado);
  return CobroHoja.mostrar<DecisionVistaPrevia>(
    context,
    titulo: titulo,
    hijos: (context) {
      final t = context.tokens;
      Widget foto(int i) {
        final imagen = imagenes[i];
        return ClipRRect(
          borderRadius: BorderRadius.circular(t.radios.m),
          child: AspectRatio(
            aspectRatio: razonId1,
            child: imagen == null
                ? ColoredBox(
                    key: Key('vista.sin_documento.$i'),
                    color: t.colores.avatarFondo,
                    child: Center(
                      child: Text(
                        TextosSolicitud.sinDocumento,
                        style: t.tipografia.cuerpo.copyWith(color: t.colores.error),
                      ),
                    ),
                  )
                : Image.memory(
                    imagen,
                    key: Key('vista.imagen.$i'),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    semanticLabel: TextosSolicitud.fotoPreparada,
                  ),
          ),
        );
      }

      return [
        for (var i = 0; i < imagenes.length; i++) ...[
          if (i > 0) SizedBox(height: t.espacios.s),
          // Sin ninguna foto con documento (una sola foto): solo el texto.
          if (varias || imagenes[i] != null) foto(i),
        ],
        SizedBox(height: t.espacios.m),
        Text(
          todas ? TextosSolicitud.revisaFotoDetalle : TextosSolicitud.documentoNoDetectadoDetalle,
          style: t.tipografia.cuerpo.copyWith(color: t.colores.textoSecundario),
        ),
      ];
    },
    pie: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (todas) ...[
          CobroBotonPrincipal(
            key: const Key('vista.usar'),
            etiqueta: TextosSolicitud.usar,
            alPresionar: () => Navigator.of(context).pop(DecisionVistaPrevia.usar),
          ),
          SizedBox(height: context.tokens.espacios.s),
          TextButton(
            key: const Key('vista.repetir'),
            onPressed: () => Navigator.of(context).pop(DecisionVistaPrevia.repetir),
            child: Text(repetir),
          ),
        ] else
          CobroBotonPrincipal(
            key: const Key('vista.repetir'),
            etiqueta: repetir,
            alPresionar: () => Navigator.of(context).pop(DecisionVistaPrevia.repetir),
          ),
      ],
    ),
  );
}
