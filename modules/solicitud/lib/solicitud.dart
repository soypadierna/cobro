/// Módulo "solicitud": crear solicitudes de crédito (con documentos), enviarlas a revisión y
/// ver su estado. Solo importa cobro_core. Consume ClientesContract (app).
library;

import 'package:cobro_core/cobro_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'src/pantallas/detalle_solicitud.dart';
import 'src/pantallas/mis_solicitudes.dart';
import 'src/pantallas/nueva_solicitud.dart';
import 'src/servicio.dart';
import 'src/textos.dart';

export 'src/almacen.dart';
export 'src/captura/captura.dart' show Captura, FuenteCaptura, LectorDocumento, fuenteCapturaProvider;
export 'src/captura/imagen.dart';
export 'src/extraccion/extractor.dart';
export 'src/formato.dart';
export 'src/pantallas/nueva_solicitud.dart' show PantallaNuevaSolicitud;
export 'src/servicio.dart';
export 'src/telefono.dart';

class SolicitudModule implements AppModule {
  static const ruta = '/solicitudes';

  @override
  String get id => 'solicitud';
  @override
  String get version => '0.1.0';
  @override
  List<String> get dependsOn => const ['clientes'];
  @override
  List<Type> get provides => const [];
  @override
  List<Type> get requires => const [ClientesContract];
  @override
  List<String> get permissions => const [
        'solicitud.crear',
        'solicitud.ver_propias',
        'solicitud.ver_todas',
        'solicitud.corregir',
      ];
  @override
  bool get supportsOffline => true;

  @override
  List<RouteBase> routes() => [
        GoRoute(
          path: ruta,
          builder: (_, _) => const PantallaMisSolicitudes(),
          routes: [
            GoRoute(
              path: 'nueva',
              pageBuilder: (_, s) => CobroPaginaHoja<bool>(key: s.pageKey, child: const PantallaNuevaSolicitud()),
            ),
            GoRoute(
              path: ':id',
              builder: (_, s) => PantallaDetalleSolicitud(id: s.pathParameters['id']!),
              routes: [
                GoRoute(
                  path: 'corregir',
                  pageBuilder: (_, s) => CobroPaginaHoja<bool>(
                    key: s.pageKey,
                    child: PantallaNuevaSolicitud(solicitudId: s.pathParameters['id']),
                  ),
                ),
              ],
            ),
          ],
        ),
      ];

  @override
  List<MenuEntry> menuEntries() => const [
        MenuEntry(
          titulo: TextosSolicitud.menu,
          icono: Icons.request_page_outlined,
          ruta: ruta,
          permiso: 'solicitud.ver_propias',
        ),
      ];

  @override
  void register(ModuleContext ctx) => ctx.registrarParticipanteSync(ParticipanteSolicitudes());
}
