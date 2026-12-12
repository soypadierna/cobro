/// Mock del módulo "clientes". Solo importa cobro_core.
library;

import 'package:cobro_core/cobro_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'src/clientes_mock_impl.dart';
import 'src/pantalla_clientes.dart';
import 'src/textos.dart';

export 'src/clientes_mock_impl.dart';
export 'src/datos_prueba.dart';

class ClientesMockModule implements AppModule {
  ClientesMockModule({ClientesContract? implementacion}) : _impl = implementacion ?? ClientesMock();

  final ClientesContract _impl;
  static const ruta = '/clientes';

  @override
  String get id => 'clientes';
  @override
  String get version => '0.1.0';
  @override
  List<String> get dependsOn => const [];
  @override
  List<Type> get provides => const [ClientesContract];
  @override
  List<Type> get requires => const [];
  @override
  List<String> get permissions => const ['clientes.ver'];
  @override
  bool get supportsOffline => true;

  @override
  List<RouteBase> routes() => [GoRoute(path: ruta, builder: (_, _) => const PantallaClientes())];

  @override
  List<MenuEntry> menuEntries() => const [
        MenuEntry(titulo: TextosClientes.menu, icono: Icons.people_outline, ruta: ruta, permiso: 'clientes.ver'),
      ];

  @override
  void register(ModuleContext ctx) => ctx.registrar<ClientesContract>(_impl);
}
