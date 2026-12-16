import 'package:flutter/foundation.dart';

/// Cliente (persona) de la cartera.
@immutable
class Cliente {
  const Cliente({required this.id, required this.cedula, required this.nombre});
  final String id;
  final String cedula;
  final String nombre;

  @override
  bool operator ==(Object other) =>
      other is Cliente && other.id == id && other.cedula == cedula && other.nombre == nombre;
  @override
  int get hashCode => Object.hash(id, cedula, nombre);
}

/// Resultado de evaluar a un cliente como fiador.
@immutable
class EstadoFiador {
  const EstadoFiador({required this.enMora, required this.fiaduriasActivas, required this.apto});

  /// El cliente tiene obligaciones vencidas.
  final bool enMora;

  /// Número de créditos en los que hoy figura como fiador.
  final int fiaduriasActivas;

  /// Puede ser fiador: no está en mora y no alcanzó el máximo de fiadurías.
  final bool apto;

  @override
  bool operator ==(Object other) =>
      other is EstadoFiador &&
      other.enMora == enMora &&
      other.fiaduriasActivas == fiaduriasActivas &&
      other.apto == apto;
  @override
  int get hashCode => Object.hash(enMora, fiaduriasActivas, apto);
}

/// El id de cliente no existe.
class ClienteNoEncontrado implements Exception {
  ClienteNoEncontrado(this.clienteId);
  final String clienteId;
  @override
  String toString() => 'ClienteNoEncontrado';
}

/// Contrato del módulo de clientes. Proveedor: módulo `clientes` (hoy clientes_mock).
abstract class ClientesContract {
  /// Busca por cédula. Devuelve null si no existe (o si la cédula viene vacía).
  Future<Cliente?> buscarPorCedula(String cedula);

  /// Evalúa si el cliente puede ser fiador. Lanza [ClienteNoEncontrado] si el id no existe.
  Future<EstadoFiador> evaluarFiador(String clienteId);

  /// Busca por nombre o cédula (local, funciona sin conexión): sin distinguir mayúsculas ni
  /// tildes, por partes del nombre o el inicio de la cédula. Texto vacío: los primeros [limite].
  Future<List<Cliente>> buscar(String texto, {int limite = 20});
}
