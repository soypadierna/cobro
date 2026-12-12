import 'package:cobro_core/cobro_core.dart';

import 'datos_prueba.dart';

/// Implementación en memoria de [ClientesContract].
class ClientesMock implements ClientesContract {
  ClientesMock({List<ClienteMock> datos = DatosPrueba.clientes, this.maxFiadurias = DatosPrueba.maxFiadurias})
      : _porCedula = {for (final c in datos) c.cliente.cedula: c},
        _porId = {for (final c in datos) c.cliente.id: c};

  final int maxFiadurias;
  final Map<String, ClienteMock> _porCedula;
  final Map<String, ClienteMock> _porId;

  @override
  Future<Cliente?> buscarPorCedula(String cedula) async => _porCedula[cedula.trim()]?.cliente;

  @override
  Future<EstadoFiador> evaluarFiador(String clienteId) async {
    final c = _porId[clienteId];
    if (c == null) throw ClienteNoEncontrado(clienteId);
    return EstadoFiador(
      enMora: c.enMora,
      fiaduriasActivas: c.fiadurias,
      apto: !c.enMora && c.fiadurias < maxFiadurias,
    );
  }
}
