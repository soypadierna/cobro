import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

abstract class ContratoA {
  String hola();
}

class _ImplA implements ContratoA {
  @override
  String hola() => 'hola';
}

class ModuloPrueba implements AppModule {
  ModuloPrueba(this.id, {this.dependsOn = const [], this.provides = const [], this.requires = const [],
      this.permissions = const [], this.registrarImpl = true, this.supportsOffline = false});

  @override
  final String id;
  @override
  String get version => '0.1.0';
  @override
  final List<String> dependsOn;
  @override
  final List<Type> provides;
  @override
  final List<Type> requires;
  @override
  final List<String> permissions;
  @override
  final bool supportsOffline;
  final bool registrarImpl;

  @override
  List<RouteBase> routes() => [GoRoute(path: '/$id', builder: (_, _) => const SizedBox())];
  @override
  List<MenuEntry> menuEntries() => [
        MenuEntry(titulo: id, icono: Icons.circle, ruta: '/$id', permiso: '$id.ver'),
      ];
  @override
  void register(ModuleContext ctx) {
    if (registrarImpl && provides.contains(ContratoA)) ctx.registrar<ContratoA>(_ImplA());
  }
}

void main() {
  test('registra contratos y los entrega a otros módulos', () {
    final r = RegistroModulos.crear([
      ModuloPrueba('a', provides: [ContratoA], permissions: ['a.ver'], supportsOffline: true),
      ModuloPrueba('b', dependsOn: ['a'], requires: [ContratoA]),
    ]);
    expect(r.errores, isEmpty);
    expect(r.contrato<ContratoA>().hola(), 'hola');
    expect(r.rutas, hasLength(2));
    expect(r.modulosOffline, {'a'});
  });

  test('una dependencia faltante es un error de configuración, no un crash', () {
    final r = RegistroModulos.crear([ModuloPrueba('b', dependsOn: ['a'], requires: [ContratoA])]);
    expect(r.valido, isFalse);
    expect(r.errores.join('\n'), contains('depende de "a"'));
    expect(r.errores.join('\n'), contains('requiere ContratoA'));
    expect(r.rutas, isEmpty);
    expect(r.menuPara({'b.ver'}), isEmpty);
  });

  test('detecta proveedor que no registró su contrato y permisos sin prefijo', () {
    final r = RegistroModulos.crear([
      ModuloPrueba('a', provides: [ContratoA], registrarImpl: false),
      ModuloPrueba('c', permissions: ['otro.ver']),
    ]);
    expect(r.errores.join('\n'), contains('debe empezar con "c."'));
    final r2 = RegistroModulos.crear([ModuloPrueba('a', provides: [ContratoA], registrarImpl: false)]);
    expect(r2.errores.single, contains('no lo registró'));
  });

  test('el menú se filtra por permisos', () {
    final r = RegistroModulos.crear([ModuloPrueba('a'), ModuloPrueba('b')]);
    expect(r.menuPara({'a.ver'}).map((e) => e.ruta), ['/a']);
  });

  test('contrato inexistente lanza ContratoNoDisponible', () {
    final r = RegistroModulos.crear([]);
    expect(() => r.contrato<ContratoA>(), throwsA(isA<ContratoNoDisponible>()));
    expect(r.contratoOpcional<ContratoA>(), isNull);
  });
}
