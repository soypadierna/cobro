import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'textos.dart';

/// Búsqueda por cédula y evaluación de fiador, a través de ClientesContract.
class PantallaClientes extends ConsumerStatefulWidget {
  const PantallaClientes({super.key});

  @override
  ConsumerState<PantallaClientes> createState() => _PantallaClientesState();
}

class _PantallaClientesState extends ConsumerState<PantallaClientes> {
  final _cedula = TextEditingController();
  Cliente? _cliente;
  EstadoFiador? _estado;
  bool _buscado = false;

  @override
  void dispose() {
    _cedula.dispose();
    super.dispose();
  }

  Future<void> _buscar() async {
    final contrato = ref.read(registroModulosProvider).contrato<ClientesContract>();
    final cliente = await contrato.buscarPorCedula(_cedula.text);
    final estado = cliente == null ? null : await contrato.evaluarFiador(cliente.id);
    if (!mounted) return;
    setState(() {
      _buscado = true;
      _cliente = cliente;
      _estado = estado;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final cliente = _cliente;
    final estado = _estado;
    return Scaffold(
      appBar: AppBar(title: const Text(TextosClientes.titulo)),
      body: ListView(
        padding: EdgeInsets.all(t.espacios.m),
        children: [
          Text(TextosClientes.ayuda, style: t.tipografia.pequena.copyWith(color: t.colores.textoSecundario)),
          SizedBox(height: t.espacios.m),
          TextField(
            key: const Key('clientes.cedula'),
            controller: _cedula,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: TextosClientes.cedula),
            onSubmitted: (_) => _buscar(),
          ),
          SizedBox(height: t.espacios.m),
          FilledButton(key: const Key('clientes.buscar'), onPressed: _buscar, child: const Text(TextosClientes.buscar)),
          SizedBox(height: t.espacios.l),
          if (_buscado && cliente == null) Text(TextosClientes.noEncontrado, style: t.tipografia.cuerpo),
          if (cliente != null && estado != null)
            Card(
              child: Padding(
                padding: EdgeInsets.all(t.espacios.m),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cliente.nombre, style: t.tipografia.subtitulo),
                    Text('${TextosClientes.cedula}: ${cliente.cedula}', style: t.tipografia.pequena),
                    SizedBox(height: t.espacios.m),
                    Text(TextosClientes.evaluacion, style: t.tipografia.etiqueta),
                    SizedBox(height: t.espacios.xs),
                    Text(estado.enMora ? TextosClientes.enMora : TextosClientes.alDia,
                        style: t.tipografia.cuerpo.copyWith(color: estado.enMora ? t.colores.error : t.colores.exito)),
                    Text(TextosClientes.fiadurias(estado.fiaduriasActivas), style: t.tipografia.cuerpo),
                    Text(
                      estado.apto ? TextosClientes.apto : TextosClientes.noApto,
                      key: const Key('clientes.apto'),
                      style: t.tipografia.etiqueta.copyWith(color: estado.apto ? t.colores.exito : t.colores.error),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
