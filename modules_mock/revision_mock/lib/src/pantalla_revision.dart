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
    final gap = SizedBox(height: t.espacios.m);
    return Scaffold(
      appBar: AppBar(title: const Text(TextosRevision.titulo)),
      body: ListView(
        padding: EdgeInsets.all(t.espacios.m),
        children: [
          TextField(controller: _solicitud, decoration: const InputDecoration(labelText: TextosRevision.solicitud)),
          gap,
          TextField(controller: _cedula, decoration: const InputDecoration(labelText: TextosRevision.cedulaSolicitante)),
          gap,
          FilledButton(key: const Key('revision.recibir'), onPressed: _recibir, child: const Text(TextosRevision.recibir)),
          if (_solicitante != null) ...[gap, Text(_solicitante!, style: t.tipografia.cuerpo)],
          if (puedeDecidir) ...[
            SizedBox(height: t.espacios.l),
            TextField(
              controller: _monto,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: TextosRevision.monto),
            ),
            gap,
            TextField(controller: _motivo, decoration: const InputDecoration(labelText: TextosRevision.motivo)),
            gap,
            Wrap(
              spacing: t.espacios.s,
              runSpacing: t.espacios.s,
              children: [
                FilledButton(key: const Key('revision.aprobar'), onPressed: _aprobar, child: const Text(TextosRevision.aprobar)),
                OutlinedButton(
                  key: const Key('revision.rechazar'),
                  onPressed: () => _conMotivo(Rechazada.new),
                  child: const Text(TextosRevision.rechazar),
                ),
                OutlinedButton(
                  key: const Key('revision.devolver'),
                  onPressed: () => _conMotivo(Devuelta.new),
                  child: const Text(TextosRevision.devolver),
                ),
              ],
            ),
          ],
          if (_aviso != null) ...[gap, Text(_aviso!, style: t.tipografia.etiqueta.copyWith(color: t.colores.error))],
          SizedBox(height: t.espacios.l),
          Text(TextosRevision.decisiones, style: t.tipografia.subtitulo),
          SizedBox(height: t.espacios.s),
          if (_decisiones.isEmpty)
            Text(TextosRevision.sinDecisiones, style: t.tipografia.cuerpo)
          else
            for (final d in _decisiones) Text(_texto(d), style: t.tipografia.cuerpo),
        ],
      ),
    );
  }
}
