/// Módulo "solicitud": crear solicitudes de crédito (con documentos), enviarlas a revisión y
/// ver su estado. Solo importa cobro_core. Consume ClientesContract (app).
library;

import 'package:cobro_core/cobro_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'src/pantallas/detalle_solicitud.dart';
import 'src/pantallas/inicio_solicitud.dart';
import 'src/pantallas/mis_solicitudes.dart';
import 'src/pantallas/nueva_solicitud.dart';
import 'src/servicio.dart';
import 'src/textos.dart';

export 'src/almacen.dart';
export 'src/captura/captura.dart'
    show Captura, FuenteCaptura, LectorDocumento, PasoLectura, fuenteCapturaProvider, lecturaDesdeJson, lectorDocumentoProvider,
        lectorPlataforma, preparadorDocumentoProvider, preparadorPlataforma, puntajeTextoMlKit;
export 'src/captura/imagen.dart';
export 'src/extraccion/extractor.dart';
export 'src/formato.dart';
export 'src/pantallas/inicio_solicitud.dart' show EntradaNuevaSolicitud, EtapaImagen, ImagenDocumento, PantallaInicioSolicitud, SesionCaptura, mostrarInicioSolicitud;
export 'src/pantallas/nueva_solicitud.dart' show PantallaNuevaSolicitud;
export 'src/preparacion/preparacion.dart';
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
            // Sin sesión: la pantalla de inicio (8). Con la sesión (las imágenes ya preparadas y
            // leídas) el paso 1, que reemplaza al inicio y entra con fundido.
            GoRoute(
              path: 'nueva',
              pageBuilder: (c, s) => s.extra is SesionCaptura
                  ? cobroPaginaFundido(
                      key: s.pageKey,
                      efectos: c.tokens.efectos,
                      child: PantallaNuevaSolicitud(sesion: s.extra! as SesionCaptura),
                    )
                  : MaterialPage(key: s.pageKey, child: const EntradaNuevaSolicitud(ruta: '$ruta/nueva')),
            ),
            GoRoute(
              path: ':id',
              builder: (_, s) => PantallaDetalleSolicitud(id: s.pathParameters['id']!),
              routes: [
                GoRoute(
                  path: 'corregir',
                  builder: (_, s) => PantallaNuevaSolicitud(solicitudId: s.pathParameters['id']),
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
