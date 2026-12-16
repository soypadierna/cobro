import 'dart:async';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../almacen.dart';
import '../captura/captura.dart';
import '../formato.dart';
import 'inicio_solicitud.dart';
import '../servicio.dart';
import '../textos.dart';

CobroTono tonoEstado(String estado) => switch (estado) {
      'aprobada' => CobroTono.exito,
      'rechazada' || 'error_envio' => CobroTono.error,
      'devuelta' || 'pendiente_envio' => CobroTono.advertencia,
      _ => CobroTono.neutro,
    };

/// Solicitudes creadas en este equipo (y su estado, que llega por /sync/pull).
class PantallaMisSolicitudes extends ConsumerStatefulWidget {
  const PantallaMisSolicitudes({super.key});

  @override
  ConsumerState<PantallaMisSolicitudes> createState() => _EstadoMisSolicitudes();
}

class _EstadoMisSolicitudes extends ConsumerState<PantallaMisSolicitudes> {
  List<SolicitudLocal>? _lista;

  @override
  void initState() {
    super.initState();
    unawaited(_refrescar());
  }

  Future<void> _refrescar() async {
    final servicio = ref.read(servicioSolicitudesProvider);
    if (servicio == null) return;
    await _cargar();
    try {
      await servicio.motor.sincronizar();
    } on Exception {
      // Sin conexión: se muestra lo local.
    }
    await _cargar();
  }

  Future<void> _cargar() async {
    final servicio = ref.read(servicioSolicitudesProvider);
    final l = await servicio?.almacen.listar() ?? const <SolicitudLocal>[];
    if (mounted) setState(() => _lista = l.where((s) => s.estado != EstadoLocal.borrador || s.nombres.isNotEmpty).toList());
  }

  Future<void> _abrir(String ruta, {Object? extra}) async {
    await context.push<bool>(ruta, extra: extra);
    await _refrescar();
  }

  /// "+": el modal de inicio pide las fotos del documento; al confirmarlas se abre el paso 1.
  Future<void> _nueva() async {
    final cfg = ref.read(configSolicitudProvider);
    // Sin config la pantalla de la solicitud muestra el error.
    if (cfg == null) return _abrir('/solicitudes/nueva');
    final sesion = await mostrarInicioSolicitud(
      context,
      cfg: cfg,
      fuente: ref.read(fuenteCapturaProvider),
      preparador: ref.read(preparadorDocumentoProvider),
      lector: ref.read(lectorDocumentoProvider),
    );
    if (sesion == null || !mounted) return;
    await _abrir('/solicitudes/nueva', extra: sesion);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final moneda = ref.watch(buildConfigProvider).moneda;
    final puedeCrear = ref.watch(sesionProvider)?.tiene('solicitud.crear') ?? false;
    final lista = _lista;
    return CobroScaffoldModal(
      volver: true,
      titulo: TextosSolicitud.misSolicitudes,
      subtitulo: TextosSolicitud.misSolicitudesDetalle,
      accion: puedeCrear
          ? CobroBotonIcono(
              key: const Key('solicitudes.nueva'),
              icono: Icons.add_rounded,
              etiqueta: TextosSolicitud.nueva,
              primario: true,
              alPresionar: _nueva,
            )
          : null,
      hijos: [
        if (lista == null)
          const LinearProgressIndicator()
        else if (lista.isEmpty)
          Text(TextosSolicitud.sinSolicitudes, style: t.tipografia.secundario.copyWith(color: t.colores.textoSecundario))
        else
          for (final s in lista)
            CobroFilaNavegable(
              key: Key('solicitudes.${s.id}'),
              titulo: s.nombreCompleto.isEmpty ? TextosSolicitud.solicitudDel(fechaDdMmAaaa(s.creado.toLocal().toIso8601String().substring(0, 10))) : s.nombreCompleto,
              subtitulo: [
                TextosSolicitud.estado(s.estado),
                if (s.montoSolicitado != null)
                  formatearMonto(s.estado == 'aprobada' && s.montoAprobado != null ? s.montoAprobado! : s.montoSolicitado!,
                      moneda: moneda.codigo, decimales: moneda.decimales),
              ].join(' · '),
              alTocar: () => _abrir(s.estado == EstadoLocal.borrador ? '/solicitudes/${s.id}/corregir' : '/solicitudes/${s.id}'),
            ),
      ],
    );
  }
}
