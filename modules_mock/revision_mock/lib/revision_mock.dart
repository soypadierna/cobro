/// Mock del módulo "revision". Solo importa cobro_core: usa ClientesContract por contrato,
/// nunca importando el módulo de clientes.
library;

import 'package:cobro_core/cobro_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'src/pantalla_revision.dart';
import 'src/revision_mock_impl.dart';
import 'src/textos.dart';

export 'src/revision_mock_impl.dart';

class RevisionMockModule implements AppModule {
  RevisionMockModule({RevisionMock? mock}) : mock = mock ?? RevisionMock();

  final RevisionMock mock;
  static const ruta = '/revision';

  @override
  String get id => 'revision';
  @override
  String get version => '0.1.0';
  @override
  List<String> get dependsOn => const ['clientes'];
  @override
  List<Type> get provides => const [RevisionContract];
  @override
  List<Type> get requires => const [ClientesContract];
  @override
  List<String> get permissions => const ['revision.ver', 'revision.decidir'];
  @override
  bool get supportsOffline => false;

  @override
  List<RouteBase> routes() => [GoRoute(path: ruta, builder: (_, _) => PantallaRevision(mock: mock))];

  @override
  List<MenuEntry> menuEntries() => const [
        MenuEntry(titulo: TextosRevision.menu, icono: Icons.fact_check_outlined, ruta: ruta, permiso: 'revision.ver'),
      ];

  @override
  void register(ModuleContext ctx) => ctx.registrar<RevisionContract>(mock);
}
