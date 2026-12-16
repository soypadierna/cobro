import 'dart:async';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../almacen.dart';
import '../formato.dart';
import '../servicio.dart';
import '../textos.dart';
import 'mis_solicitudes.dart';

/// Detalle de una solicitud propia: estado, montos, motivo y documentos.
class PantallaDetalleSolicitud extends ConsumerStatefulWidget {
  const PantallaDetalleSolicitud({super.key, required this.id});
  final String id;

  @override
  ConsumerState<PantallaDetalleSolicitud> createState() => _EstadoDetalle();
}

class _EstadoDetalle extends ConsumerState<PantallaDetalleSolicitud> {
  SolicitudLocal? _s;
  List<DocumentoLocal> _docs = const [];
  bool _cargado = false;

  @override
  void initState() {
    super.initState();
    unawaited(_cargar());
  }

  Future<void> _cargar() async {
    final almacen = ref.read(servicioSolicitudesProvider)?.almacen;
    final s = await almacen?.obtener(widget.id);
    final docs = s == null ? const <DocumentoLocal>[] : await almacen!.documentos(widget.id);
    if (mounted) {
      setState(() {
        _s = s;
        _docs = docs;
        _cargado = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final moneda = ref.watch(buildConfigProvider).moneda;
    String fmt(BigInt m) => formatearMonto(m, moneda: moneda.codigo, decimales: moneda.decimales);
    final s = _s;
    final puedeCorregir = ref.watch(sesionProvider)?.tiene('solicitud.corregir') ?? false;
    if (s == null) {
      return CobroScaffoldModal(
        volver: true,
        titulo: TextosSolicitud.misSolicitudes,
        hijos: [if (_cargado) const CobroMensaje(texto: TextosCore.paginaNoEncontrada, tono: CobroTono.neutro)],
      );
    }
    Widget fila(String titulo, String valor) => Padding(
          padding: EdgeInsets.symmetric(vertical: t.espacios.s),
          child: Row(
            children: [
              Expanded(child: Text(titulo, style: t.tipografia.secundario.copyWith(color: t.colores.textoSecundario))),
              Text(valor, style: t.tipografia.cuerpo.copyWith(color: t.colores.texto)),
            ],
          ),
        );
    return CobroScaffoldModal(
      volver: true,
      titulo: s.nombreCompleto.isEmpty ? TextosSolicitud.solicitudDel(fechaDdMmAaaa(s.creado.toLocal().toIso8601String().substring(0, 10))) : s.nombreCompleto,
      pie: s.estado == EstadoLocal.devuelta && puedeCorregir
          ? CobroBotonPrincipal(
              key: const Key('solicitud.corregir'),
              etiqueta: TextosSolicitud.corregirYReenviar,
              alPresionar: () async {
                await context.push<bool>('/solicitudes/${s.id}/corregir');
                await _cargar();
              },
            )
          : null,
      hijos: [
        Align(
          alignment: Alignment.centerLeft,
          child: CobroEtiquetaEstado(
            key: const Key('solicitud.estado'),
            texto: TextosSolicitud.estado(s.estado),
            tono: tonoEstado(s.estado),
          ),
        ),
        SizedBox(height: t.espacios.m),
        if (s.motivo != null && s.motivo!.isNotEmpty) ...[
          CobroMensaje(
            key: const Key('solicitud.motivo'),
            texto: '${TextosSolicitud.motivo}: ${s.motivo}',
            tono: s.estado == 'rechazada' || s.estado == EstadoLocal.errorEnvio ? CobroTono.error : CobroTono.advertencia,
          ),
          SizedBox(height: t.espacios.m),
        ],
        if (s.montoSolicitado != null) fila(TextosSolicitud.montoSolicitado, fmt(s.montoSolicitado!)),
        if (s.montoAprobado != null)
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.espacios.s),
            child: Row(
              children: [
                Expanded(
                  child: Text(TextosSolicitud.montoAprobado,
                      style: t.tipografia.secundario.copyWith(color: t.colores.textoSecundario)),
                ),
                Text(
                  fmt(s.montoAprobado!),
                  key: const Key('solicitud.montoAprobado'),
                  style: t.tipografia.subtitulo.copyWith(color: t.colores.exito),
                ),
              ],
            ),
          ),
        if (s.metodo != null) fila(TextosSolicitud.metodo, s.metodo!),
        fila(
          s.fiadores.length > 1 ? TextosSolicitud.fiadores : TextosSolicitud.fiador,
          s.fiadores.isEmpty ? TextosSolicitud.ninguno : s.fiadores.map((f) => f.nombre).join(', '),
        ),
        if (_docs.isNotEmpty) ...[
          const CobroSeccion(TextosSolicitud.documentos),
          Wrap(
            spacing: t.espacios.s,
            runSpacing: t.espacios.s,
            children: [for (final d in _docs) CobroChip(etiqueta: TextosSolicitud.tipo(d.tipo))],
          ),
        ],
      ],
    );
  }
}
