import 'dart:io';
import 'dart:typed_data';

import 'package:cobro_core/cobro_core.dart';
import 'package:cobro_core/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:solicitud/solicitud.dart';
import 'package:solicitud/src/textos.dart';

// MRZ TD1 de ejemplo de ICAO Doc 9303 (parte 5): documento ficticio "UTO".
const mrzIcao = 'I<UTOD231458907<<<<<<<<<<<<<<<\n7408122F1204159UTO<<<<<<<<<<<6\nERIKSSON<<ANNA<MARIA<<<<<<<<<<';

Uint8List jpegConExif({int ancho = 3000, int alto = 2000}) {
  final i = img.Image(width: ancho, height: alto);
  img.fill(i, color: img.ColorRgb8(200, 180, 160));
  i.exif.imageIfd['Make'] = 'CamaraDePrueba';
  i.exif.imageIfd['Orientation'] = 1;
  i.exif.gpsIfd['GPSLatitude'] = img.IfdValueRational(4, 1);
  return img.encodeJpg(i);
}

class FuenteFalsa implements FuenteCaptura {
  @override
  bool get puedeUsarCamara => false;
  @override
  Future<Captura?> tomarFoto() async => null;
  @override
  Future<Captura?> elegirImagen() async =>
      Captura(bytes: jpegConExif(ancho: 400, alto: 300), origen: 'galeria', capturadoAt: DateTime.utc(2026, 12, 1));
}

class LectorFalso implements LectorDocumento {
  @override
  Future<LecturaDocumento> leer(Uint8List jpeg) async => const LecturaDocumento(
        lineas: [
          LineaOcr('REPUBLICA DE PRUEBA', 0.9),
          LineaOcr('NUMERO 1.234.567.890', 0.95),
          LineaOcr('I<UTOD231458907<<<<<<<<<<<<<<<', 0.9),
          LineaOcr('7408122F1204159UTO<<<<<<<<<<<6', 0.9),
          LineaOcr('ERIKSSON<<ANNA<MARIA<<<<<<<<<<', 0.9),
        ],
        confianza: 0.9,
      );
}

class ClientesFalso implements ClientesContract {
  static const datos = {
    '1000000001': (Cliente(id: 'cli-001', cedula: '1000000001', nombre: 'Cliente Normal Prueba'), false, 1),
    '1000000002': (Cliente(id: 'cli-002', cedula: '1000000002', nombre: 'Cliente En Mora Prueba'), true, 0),
  };
  @override
  Future<Cliente?> buscarPorCedula(String cedula) async => datos[cedula]?.$1;
  @override
  Future<EstadoFiador> evaluarFiador(String clienteId) async {
    final d = datos.values.firstWhere((x) => x.$1.id == clienteId);
    return EstadoFiador(enMora: d.$2, fiaduriasActivas: d.$3, apto: !d.$2 && d.$3 < 3);
  }
}

class ModuloClientesFalso implements AppModule {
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
  List<String> get permissions => const [];
  @override
  bool get supportsOffline => false;
  @override
  List<RouteBase> routes() => const [];
  @override
  List<MenuEntry> menuEntries() => const [];
  @override
  void register(ModuleContext ctx) => ctx.registrar<ClientesContract>(ClientesFalso());
}

const configSolicitud = {
  'metodos': ['Efectivo', 'Transferencia'],
  'documentos_requeridos': ['cedula_frente', 'cedula_reverso'],
  'documentos_opcionales': ['comprobante_ingresos', 'otro'],
  'monto_minimo': 50000,
  'monto_maximo': 2000000,
  'pais_documento': 'CO',
};

void main() {
  group('extractores', () {
    test('MRZ TD1 (ejemplo ICAO 9303): dígitos de control, nombres y fecha', () {
      final m = leerMrzTd1(mrzIcao, hoy: DateTime(2026))!;
      expect(m.apellidos, 'ERIKSSON');
      expect(m.nombres, 'ANNA MARIA');
      expect(m.fechaNacimiento, '1974-08-12');
      expect(m.numeroDocumento, 'D23145890');
      // Lectura real de ML Kit (emulador) sobre el espécimen: línea 1 partida en el relleno
      // y "<" leídos como "«".
      const mlKit = 'NOMBRES ANNA MARIA\nI<UTOD231458907<<<<<<\n<<<<<<\n'
          '7408122F1204159UTO<<«««<<<<<<6\nERIKSSON<<ANNA<MARIA<<«««<<«<«';
      final k = leerMrzTd1(mlKit, hoy: DateTime(2026))!;
      expect((k.apellidos, k.nombres, k.fechaNacimiento), ('ERIKSSON', 'ANNA MARIA', '1974-08-12'));
      // Un dígito de control alterado invalida la MRZ.
      expect(leerMrzTd1(mrzIcao.replaceFirst('7408122', '7408123')), isNull);
    });

    test('Colombia: MRZ para nombres/fecha y regex de cédula (siempre para revisión)', () async {
      final r = ExtractorColombia().extraer(await LectorFalso().leer(Uint8List(0)));
      expect(r[CampoDocumento.cedula]!.valor, '1234567890');
      expect(r[CampoDocumento.cedula]!.confianza, lessThan(umbralConfianza));
      expect(r[CampoDocumento.apellidos]!.valor, 'ERIKSSON');
      expect(r[CampoDocumento.fechaNacimiento]!.confianza, greaterThanOrEqualTo(umbralConfianza));
    });

    test('MRZ: los nombres (sin dígito de control) valen la confianza de su línea', () {
      // Lectura real de Tesseract (servidor) sobre el espécimen: MARIA -> MARTA en la línea 3.
      const tesseract = LecturaDocumento(lineas: [
        LineaOcr('I<UTOD231458907<<<<<<<<<<<<<<<', 0.467),
        LineaOcr('7408122F1204159UTO<<<<<<<<<<<6', 0.789),
        LineaOcr('ERIKSSON<<ANNA<MARTA<<<<<<<<<<', 0.542),
      ]);
      final r = ExtractorColombia().extraer(tesseract);
      expect(r[CampoDocumento.nombres]!.valor, 'ANNA MARTA');
      expect(r[CampoDocumento.nombres]!.confianza, lessThan(umbralConfianza));
      expect(r[CampoDocumento.fechaNacimiento]!.valor, '1974-08-12');
      expect(r[CampoDocumento.fechaNacimiento]!.confianza, greaterThanOrEqualTo(umbralConfianza));
    });

    test('Costa Rica: regex genérica de 9 dígitos', () {
      final r = ExtractorCostaRica().extraer(const LecturaDocumento(lineas: [LineaOcr('CEDULA 1-0234-0567', 0.9)]));
      expect(r[CampoDocumento.cedula]!.valor, '102340567');
    });

    test('fecha genérica solo si hay una única fecha plausible', () {
      final una = fechaGenerica(const LecturaDocumento(lineas: [LineaOcr('NACIMIENTO 17-MAY-1990', 0.9)]), hoy: DateTime(2026));
      expect(una!.valor, '1990-05-17');
      expect(fechaGenerica(const LecturaDocumento(lineas: [LineaOcr('17/05/1990 01/02/1985', 0.9)]), hoy: DateTime(2026)), isNull);
    });
  });

  group('formato', () {
    test('montos en la unidad mínima, sin double', () {
      expect(formatearMonto(BigInt.from(1500000), moneda: 'COP', decimales: 0), 'COP 1.500.000');
      expect(formatearMonto(BigInt.from(150050), moneda: 'CRC', decimales: 2), 'CRC 1.500,50');
      expect(montoDesdeTexto('1.500.000', decimales: 0), BigInt.from(1500000));
      expect(montoDesdeTexto('1.500', decimales: 2), BigInt.from(150000));
      expect(agruparMiles('0012345'), '12.345');
      expect(fechaIsoDesde('17/05/1990'), '1990-05-17');
      expect(fechaIsoDesde('31/02/1990'), isNull);
    });
  });

  test('comprime a lado ≤ 1600 y quita el EXIF', () {
    final original = jpegConExif();
    expect(jpegTieneMetadatos(original), isTrue);
    final p = procesarImagenSinc(original);
    expect(jpegTieneMetadatos(p.jpeg), isFalse);
    final d = img.decodeJpg(p.jpeg)!;
    expect(d.width, 1600);
    expect(d.height, 1067);
    expect(p.jpeg.length, lessThan(original.length));
  });

  test('offline: los BLOB de las imágenes se borran solo cuando el servidor confirma', () async {
    final dir = Directory.systemTemp.createTempSync('cobro_sol_');
    final boveda = BovedaLocal(secretos: SecretStoreMemoria(), rutaArchivo: '${dir.path}${Platform.pathSeparator}l.db');
    addTearDown(() async {
      await boveda.abierta?.close();
      dir.deleteSync(recursive: true);
    });
    final base = await boveda.abrir();
    final almacen = AlmacenSolicitudes(base);
    final ahora = DateTime.utc(2026, 12, 1);
    await almacen.guardar(SolicitudLocal(id: 's1', estado: EstadoLocal.pendienteEnvio, creado: ahora, actualizado: ahora));
    await almacen.guardarDocumento(DocumentoLocal(
      id: 'd1',
      solicitudId: 's1',
      tipo: 'cedula_frente',
      origen: 'galeria',
      sha256: 'a' * 64,
      contenido: Uint8List.fromList([1, 2, 3]),
      miniatura: Uint8List.fromList([4]),
    ));
    final op = OutboxData(
      id: 'op1',
      modulo: 'solicitud',
      entidad: 'solicitud',
      entidadId: 's1',
      operacion: 'enviar',
      datos: '{}',
      creado: ahora,
      estado: 'pendiente',
    );
    final p = ParticipanteSolicitudes();
    // Rechazada por el servidor: la imagen se conserva para corregir.
    await p.alResolver(base, op, {'estado': 'rechazada', 'motivo': 'x'});
    expect((await almacen.documentos('s1')).single.contenido, isNotNull);
    // Aplicada: se borran contenido y miniatura.
    await p.alResolver(base, op, {'estado': 'aplicada', 'version': 1});
    final d = (await almacen.documentos('s1')).single;
    expect((d.contenido, d.miniatura), (null, null));
    expect((await almacen.obtener('s1'))!.estado, EstadoLocal.enviada);
  });

  test('module.yaml coincide con la clase del módulo', () {
    expect(ManifiestoModulo.leer('module.yaml').diferenciasCon(SolicitudModule()), isEmpty);
  });

  test('registra su participante de sync y requiere ClientesContract', () {
    final r = RegistroModulos.crear([ModuloClientesFalso(), SolicitudModule()]);
    expect(r.errores, isEmpty);
    expect(r.participantesSync.keys, ['solicitud']);
  });

  testWidgets('formulario: lectura del documento, validación y fiador bloqueado', (tester) async {
    tester.view.physicalSize = const Size(1200, 4200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const sesion = Sesion(
      usuarioId: 'u1',
      usuario: 'ana',
      nombre: 'Ana',
      rol: 'analista',
      permisos: {'solicitud.crear', 'solicitud.ver_propias', 'solicitud.corregir'},
      tenant: 'demo',
      modulos: ['clientes', 'solicitud'],
      configModulos: {'solicitud': configSolicitud},
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        buildConfigProvider.overrideWithValue(const BuildConfig(
          serverUrl: 'https://api.prueba.test',
          tenantSlug: 'demo',
          appName: 'Cobro',
          logoAsset: 'x.png',
          moneda: Moneda(codigo: 'COP', decimales: 0),
        )),
        sesionProvider.overrideWithValue(sesion),
        registroModulosProvider.overrideWithValue(RegistroModulos.crear([ModuloClientesFalso(), SolicitudModule()])),
        servicioSolicitudesProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        theme: construirTemaCobro(),
        home: PantallaNuevaSolicitud(fuente: FuenteFalsa(), lector: LectorFalso()),
      ),
    ));
    await tester.pumpAndSettle();
    FilledButton boton() => tester.widget<FilledButton>(
        find.descendant(of: find.byKey(const Key('solicitud.enviar')), matching: find.byType(FilledButton)));
    expect(boton().onPressed, isNull);

    Future<void> agregar() async {
      await tester.tap(find.byTooltip(TextosSolicitud.agregarDocumento));
      await tester.pumpAndSettle();
      await tester.tap(find.text(TextosSolicitud.elegirImagen).last);
      await tester.runAsync(() async {
        await tester.pump();
        for (var i = 0; i < 50 && find.byType(LinearProgressIndicator).evaluate().isNotEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
    }

    await agregar();
    expect(find.text(TextosSolicitud.tipo('cedula_frente')), findsWidgets);
    expect(find.text('ERIKSSON'), findsOneWidget);
    expect(find.text('ANNA MARIA'), findsOneWidget);
    expect(find.text('12/08/1974'), findsOneWidget);
    expect(find.text('1234567890'), findsOneWidget);
    // La cédula salió de OCR genérico: queda marcada para revisión.
    expect(find.text(TextosSolicitud.datoDudoso), findsOneWidget);
    await agregar();
    expect(find.text(TextosSolicitud.documentosCompletos), findsOneWidget);

    await tester.tap(find.byKey(const Key('solicitud.confirmo')));
    await tester.enterText(find.byKey(const Key('solicitud.monto')), '300000');
    await tester.pumpAndSettle();
    expect(find.text('300.000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('solicitud.metodo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Efectivo').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('solicitud.consentimiento')));
    await tester.pumpAndSettle();
    expect(boton().onPressed, isNotNull);

    // Fiador en mora: se ve el motivo y no se puede enviar.
    await tester.tap(find.byKey(const Key('solicitud.fiador')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fiador.cedula')), '1000000002');
    await tester.tap(find.byKey(const Key('fiador.buscar')));
    await tester.pumpAndSettle();
    expect(find.textContaining(TextosSolicitud.fiadorEnMora), findsOneWidget);
    await tester.tap(find.byKey(const Key('fiador.usar')));
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.fiadorEnMora), findsOneWidget);
    expect(boton().onPressed, isNull);

    // Monto fuera de rango: error visible.
    await tester.enterText(find.byKey(const Key('solicitud.monto')), '10');
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.rangoMonto('COP 50.000', 'COP 2.000.000')), findsWidgets);
  });
}
