import 'package:cobro_core/cobro_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../preparacion/geometria.dart' show razonId1;
import '../textos.dart';

enum DecisionVistaPrevia { usar, repetir }

/// Vista previa de la foto preparada (recortada y orientada) antes de analizarla (ADR-021).
/// Sin [imagen] (no se detectó el documento) solo deja repetir: esa foto no se puede usar.
Future<DecisionVistaPrevia?> mostrarVistaPrevia(BuildContext context, {Uint8List? imagen, required bool camara}) {
  final repetir = camara ? TextosSolicitud.tomarDeNuevo : TextosSolicitud.elegirOtra;
  return CobroHoja.mostrar<DecisionVistaPrevia>(
    context,
    titulo: imagen == null ? TextosSolicitud.documentoNoDetectado : TextosSolicitud.revisaFoto,
    hijos: (context) {
      final t = context.tokens;
      return [
        if (imagen != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(t.radios.m),
            child: AspectRatio(
              aspectRatio: razonId1,
              child: Image.memory(
                imagen,
                key: const Key('vista.imagen'),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                semanticLabel: TextosSolicitud.fotoPreparada,
              ),
            ),
          ),
        SizedBox(height: t.espacios.m),
        Text(
          imagen == null ? TextosSolicitud.documentoNoDetectadoDetalle : TextosSolicitud.revisaFotoDetalle,
          style: t.tipografia.cuerpo.copyWith(color: t.colores.textoSecundario),
        ),
      ];
    },
    pie: (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (imagen != null) ...[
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
