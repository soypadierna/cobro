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
    return CobroPantalla(
      titulo: TextosClientes.titulo,
      subtitulo: TextosClientes.ayuda,
      hijos: [
        CobroCampo(
          key: const Key('clientes.cedula'),
          etiqueta: TextosClientes.cedula,
          controller: _cedula,
          teclado: TextInputType.number,
          alEnviar: (_) => _buscar(),
        ),
        SizedBox(height: t.espacios.sm),
        CobroBotonPrincipal(key: const Key('clientes.buscar'), etiqueta: TextosClientes.buscar, alPresionar: _buscar),
        SizedBox(height: t.espacios.l),
        if (_buscado && cliente == null) const CobroMensaje(texto: TextosClientes.noEncontrado, tono: CobroTono.neutro),
        // TODO(diseño): la ficha del cliente del mock no tiene diseño propio (tarjeta con etiquetas).
        if (cliente != null && estado != null)
          Card(
            child: Padding(
              padding: EdgeInsets.all(t.espacios.l),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(cliente.nombre, style: t.tipografia.titulo.copyWith(color: t.colores.texto)),
                  SizedBox(height: t.espacios.xs),
                  Text(
                    '${TextosClientes.cedula}: ${cliente.cedula}',
                    style: t.tipografia.secundario.copyWith(color: t.colores.textoSecundario),
                  ),
                  SizedBox(height: t.espacios.m),
                  Text(TextosClientes.evaluacion, style: t.tipografia.subtitulo.copyWith(color: t.colores.texto)),
                  SizedBox(height: t.espacios.s),
                  Wrap(
                    spacing: t.espacios.s,
                    runSpacing: t.espacios.s,
                    children: [
                      CobroEtiquetaEstado(
                        texto: estado.enMora ? TextosClientes.enMora : TextosClientes.alDia,
                        tono: estado.enMora ? CobroTono.error : CobroTono.exito,
                      ),
                      CobroEtiquetaEstado(texto: TextosClientes.fiadurias(estado.fiaduriasActivas)),
                      CobroEtiquetaEstado(
                        key: const Key('clientes.apto'),
                        texto: estado.apto ? TextosClientes.apto : TextosClientes.noApto,
                        tono: estado.apto ? CobroTono.exito : CobroTono.error,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
