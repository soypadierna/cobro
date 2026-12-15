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
  Future<List<Cliente>> buscar(String texto, {int limite = 20}) async {
    final partes = _normalizar(texto).split(' ').where((p) => p.isNotEmpty).toList();
    final digitos = texto.replaceAll(RegExp(r'\D'), '');
    bool coincide(Cliente c) {
      if (partes.isEmpty) return true;
      if (digitos.isNotEmpty && digitos.length == texto.replaceAll(RegExp(r'[\s.\-]'), '').length) {
        return c.cedula.startsWith(digitos);
      }
      final palabras = _normalizar(c.nombre).split(' ');
      return partes.every((p) => palabras.any((w) => w.startsWith(p)));
    }

    return [for (final c in _porId.values) if (coincide(c.cliente)) c.cliente].take(limite).toList();
  }

  static String _normalizar(String s) {
    const de = 'áéíóúüñ', a = 'aeiouun';
    final b = StringBuffer();
    for (final r in s.toLowerCase().runes) {
      final ch = String.fromCharCode(r);
      final i = de.indexOf(ch);
      b.write(i < 0 ? ch : a[i]);
    }
    return b.toString().trim();
  }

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
