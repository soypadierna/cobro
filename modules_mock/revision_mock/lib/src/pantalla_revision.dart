import 'dart:async';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'revision_mock_impl.dart';
import 'textos.dart';

/// Recibe una solicitud y simula las tres decisiones posibles.
class PantallaRevision extends ConsumerStatefulWidget {
  const PantallaRevision({super.key, required this.mock});
  final RevisionMock mock;

  @override
  ConsumerState<PantallaRevision> createState() => _PantallaRevisionState();
}

class _PantallaRevisionState extends ConsumerState<PantallaRevision> {
  final _solicitud = TextEditingController(text: 'SOL-0001');
  final _cedula = TextEditingController(text: '1000000001');
  final _monto = TextEditingController();
  final _motivo = TextEditingController();
  final List<DecisionRevision> _decisiones = [];
  StreamSubscription<DecisionRevision>? _sub;
  String? _solicitante;
  String? _aviso;

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    for (final c in [_solicitud, _cedula, _monto, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _recibir() async {
    final registro = ref.read(registroModulosProvider);
    final revision = registro.contrato<RevisionContract>();
    final clientes = registro.contrato<ClientesContract>();
    final id = _solicitud.text.trim();
    await revision.recibirSolicitud(id);
    await _sub?.cancel();
    _decisiones.clear();
    _sub = revision.decisiones(id).listen((d) => setState(() => _decisiones.add(d)));
    final cliente = await clientes.buscarPorCedula(_cedula.text);
    final estado = cliente == null ? null : await clientes.evaluarFiador(cliente.id);
    if (!mounted) return;
    setState(() {
      _solicitante = cliente == null
          ? TextosRevision.solicitanteNoEncontrado
          : TextosRevision.solicitante(cliente.nombre, estado!.apto);
      _aviso = null;
    });
  }

  Future<void> _decidir(DecisionRevision Function() crear) async {
    final id = _solicitud.text.trim();
    if (!widget.mock.fueRecibida(id)) await _recibir();
    await widget.mock.simular(id, crear());
  }

  void _aprobar() {
    final monto = int.tryParse(_monto.text.trim());
    if (monto == null || monto <= 0) return setState(() => _aviso = TextosRevision.montoInvalido);
    unawaited(_decidir(() => Aprobada(monto)));
  }

  void _conMotivo(DecisionRevision Function(String) crear) {
    final motivo = _motivo.text.trim();
    if (motivo.isEmpty) return setState(() => _aviso = TextosRevision.motivoObligatorio);
    unawaited(_decidir(() => crear(motivo)));
  }

  String _texto(DecisionRevision d) => switch (d) {
    Aprobada(:final montoAprobado) => TextosRevision.aprobada(montoAprobado),
    Rechazada(:final motivo) => TextosRevision.rechazada(motivo),
    Devuelta(:final motivo) => TextosRevision.devuelta(motivo),
  };

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final puedeDecidir = ref.watch(sesionProvider)?.tiene('revision.decidir') ?? false;
    final gap = SizedBox(height: t.espacios.sm);
    return CobroPantalla(
      titulo: TextosRevision.titulo,
      hijos: [
        CobroCampo(etiqueta: TextosRevision.solicitud, controller: _solicitud),
        gap,
        CobroCampo(etiqueta: TextosRevision.cedulaSolicitante, controller: _cedula, teclado: TextInputType.number),
        gap,
        CobroBotonPrincipal(
          key: const Key('revision.recibir'),
          etiqueta: TextosRevision.recibir,
          alPresionar: _recibir,
        ),
        if (_solicitante != null) ...[gap, CobroMensaje(texto: _solicitante!, tono: CobroTono.neutro)],
        if (puedeDecidir) ...[
          const CobroSeccion(TextosRevision.decidir),
          CobroCampo(etiqueta: TextosRevision.monto, controller: _monto, teclado: TextInputType.number),
          gap,
          CobroCampo(etiqueta: TextosRevision.motivo, controller: _motivo),
          gap,
          // TODO(diseño): las acciones de decisión (chips) del mock no tienen diseño propio.
          Wrap(
            spacing: t.espacios.s,
            runSpacing: t.espacios.s,
            children: [
              CobroChip(
                key: const Key('revision.aprobar'),
                etiqueta: TextosRevision.aprobar,
                seleccionado: true,
                alTocar: _aprobar,
              ),
              CobroChip(
                key: const Key('revision.rechazar'),
                etiqueta: TextosRevision.rechazar,
                alTocar: () => _conMotivo(Rechazada.new),
              ),
              CobroChip(
                key: const Key('revision.devolver'),
                etiqueta: TextosRevision.devolver,
                alTocar: () => _conMotivo(Devuelta.new),
              ),
            ],
          ),
        ],
        if (_aviso != null) ...[gap, CobroMensaje(texto: _aviso!)],
        const CobroSeccion(TextosRevision.decisiones),
        if (_decisiones.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.espacios.textoSuelto),
            child: Text(TextosRevision.sinDecisiones, style: t.tipografia.secundario.copyWith(color: t.colores.textoSecundario)),
          )
        else
          for (final d in _decisiones)
            Padding(
              padding: EdgeInsets.only(bottom: t.espacios.s, left: t.espacios.textoSuelto, right: t.espacios.textoSuelto),
              child: Text(_texto(d), style: t.tipografia.cuerpo.copyWith(color: t.colores.texto)),
            ),
      ],
    );
  }
}
