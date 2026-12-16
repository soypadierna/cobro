import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cobro_core/cobro_core.dart';
import 'package:cobro_core/testing.dart';
import 'package:flutter/foundation.dart' show listEquals;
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
  FuenteFalsa({this.porVez = 1});

  /// Cuántas imágenes "elige" el usuario cada vez (sin pasar del máximo).
  final int porVez;
  final maximos = <int>[];
  @override
  bool get puedeUsarCamara => false;
  @override
  Future<Captura?> tomarFoto() async => null;
  @override
  Future<List<Captura>> elegirImagenes(int maximo) async {
    maximos.add(maximo);
    return [
      for (var i = 0; i < porVez && i < maximo; i++)
        Captura(bytes: jpegConExif(ancho: 400, alto: 300), origen: 'galeria', capturadoAt: DateTime.utc(2026, 12, 1)),
    ];
  }
}

/// Prepara sin OpenCV: una imagen nueva sin metadatos (la original nunca llega al lector).
class PreparadorFalso implements PreparadorDocumento {
  PreparadorFalso({this.detecta = true});
  final bool detecta;
  final recibidas = <Uint8List>[];
  @override
  Future<DocumentoPreparado> preparar(Uint8List original) async {
    recibidas.add(original);
    if (!detecta) throw DocumentoNoDetectado();
    return DocumentoPreparado(jpeg: img.encodeJpg(img.Image(width: 428, height: 270)), metodo: 'contorno', rotacion: 0);
  }
}

/// Reverso del espécimen: la MRZ lo delata.
const reversoFalso = LecturaDocumento(
  lineas: [
    LineaOcr('REPUBLICA DE PRUEBA', 0.9),
    LineaOcr('NUMERO 1.234.567.890', 0.95),
    LineaOcr('I<UTOD231458907<<<<<<<<<<<<<<<', 0.9),
    LineaOcr('7408122F1204159UTO<<<<<<<<<<<6', 0.9),
    LineaOcr('ERIKSSON<<ANNA<MARIA<<<<<<<<<<', 0.9),
  ],
  confianza: 0.9,
  rostro: RectanguloRostro(20, 10, 30, 30),
);

/// Frente del espécimen: rostro y texto, sin MRZ ni códigos.
const frenteFalso = LecturaDocumento(
  lineas: [
    LineaOcr('REPUBLICA DE PRUEBA', 0.9),
    LineaOcr('NUMERO 1.234.567.890', 0.95),
  ],
  confianza: 0.9,
  rostro: RectanguloRostro(20, 10, 30, 30),
);

/// Devuelve [lecturas] en orden (y la última de ahí en adelante).
class LectorFalso implements LectorDocumento {
  LectorFalso({this.lecturas = const [reversoFalso, frenteFalso], this.pausa});
  final List<LecturaDocumento> lecturas;

  /// Si está, la lectura se detiene en el paso de texto hasta completarla.
  final Completer<void>? pausa;
  final leidas = <Uint8List>[];
  @override
  Future<LecturaDocumento> leer(Uint8List jpeg, {void Function(PasoLectura paso)? alPaso}) async {
    leidas.add(jpeg);
    alPaso?.call(PasoLectura.codigos);
    alPaso?.call(PasoLectura.texto);
    await pausa?.future;
    return lecturas[math.min(leidas.length, lecturas.length) - 1];
  }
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
  'metodo_por_defecto': 'Efectivo',
  'identificaciones': {
    'cedula': ['cedula_frente', 'cedula_reverso'],
  },
  'documentos_opcionales': ['comprobante_ingresos', 'otro'],
  'monto_minimo': 50000,
  'monto_maximo': 2000000,
  'pais_documento': 'CO',
  'pais_telefono': 'CO',
};

void main() {
  group('teléfono y formatos', () {
    test('E.164 por país, prefijo y formato mientras se escribe', () {
      expect(prefijoTelefono('CR'), '+506');
      expect(prefijoTelefono('CO'), '+57');
      expect(telefonoE164('CR', '6000 0000'), '+50660000000');
      expect(telefonoE164('CO', '300 123 4567'), '+573001234567');
      expect(telefonoE164('CR', '1234 5678'), isNull);
      expect(telefonoE164('CO', '30012'), isNull);
      expect(FormateadorTelefono('CR').formatear('60000000'), '6000 0000');
      expect(telefonoDesdeE164('+50660000000'), ('CR', '6000 0000'));
      expect(telefonoBorrador('CO', '300 12'), '+5730012');
    });

    test('cédula solo con espacios según el país; fecha d MMM yyyy', () {
      expect(formatearCedula('112340567', 'CR'), '1 1234 0567');
      expect(formatearCedula('1.234.567.890', 'CO'), '1 234 567 890');
      expect(formatearCedula('52345678', 'CO'), '52 345 678');
      // Cada extractor define su formato: DIMEX de a 4 desde la izquierda.
      expect(formatearCedula('155812345678', 'CR', tipo: 'dimex'), '1558 1234 5678');
      expect(formatearCedula('15581234567', 'CR', tipo: 'dimex'), '1558 1234 567');
      expect(cedulaLimpia('1 1234 0567'), '112340567');
      expect(fechaCorta('1988-03-14'), '14 mar 1988');
      expect(fechaCorta('1974-09-02'), '2 sept 1974');
    });

    test('recorte del rostro: cuadrado alrededor de la cara; null si la caja no es válida', () {
      final jpeg = Uint8List.fromList(img.encodeJpg(img.Image(width: 300, height: 200)));
      final r = recortarRostroSinc(jpeg, const RectanguloRostro(40, 40, 60, 80), lado: 64)!;
      final a = img.decodeJpg(r)!;
      expect((a.width, a.height), (64, 64));
      expect(recortarRostroSinc(jpeg, const RectanguloRostro(0, 0, 0, 0)), isNull);
    });
  });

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
      expect(r.campos[CampoDocumento.cedula]!.valor, '1234567890');
      expect(r.campos[CampoDocumento.cedula]!.confianza, lessThan(umbralConfianza));
      expect(r.campos[CampoDocumento.apellidos]!.valor, 'ERIKSSON');
      expect(r.campos[CampoDocumento.fechaNacimiento]!.confianza, greaterThanOrEqualTo(umbralConfianza));
    });

    test('MRZ: los nombres (sin dígito de control) valen la confianza de su línea', () {
      // Lectura real de Tesseract (servidor) sobre el espécimen: MARIA -> MARTA en la línea 3.
      const tesseract = LecturaDocumento(lineas: [
        LineaOcr('I<UTOD231458907<<<<<<<<<<<<<<<', 0.467),
        LineaOcr('7408122F1204159UTO<<<<<<<<<<<6', 0.789),
        LineaOcr('ERIKSSON<<ANNA<MARTA<<<<<<<<<<', 0.542),
      ]);
      final r = ExtractorColombia().extraer(tesseract);
      expect(r.campos[CampoDocumento.nombres]!.valor, 'ANNA MARTA');
      expect(r.campos[CampoDocumento.nombres]!.confianza, lessThan(umbralConfianza));
      expect(r.campos[CampoDocumento.fechaNacimiento]!.valor, '1974-08-12');
      expect(r.campos[CampoDocumento.fechaNacimiento]!.confianza, greaterThanOrEqualTo(umbralConfianza));
    });

    test('Costa Rica: regex genérica de 9 dígitos', () {
      final r = ExtractorCostaRica().extraer(const LecturaDocumento(lineas: [LineaOcr('CEDULA 1-0234-0567', 0.9)]));
      expect(r.campos[CampoDocumento.cedula]!.valor, '102340567');
    });

    // Datos inventados con el formato de los documentos reales (ADR-019). Las pruebas con
    // documentos reales están en cedulas_reales_test.dart y no se versionan.
    test('Costa Rica: frente de la cédula (etiquetas del TSE)', () {
      final r = ExtractorCostaRica().extraer(const LecturaDocumento(lineas: [
        LineaOcr('REPUBLICA DE COSTA RICA', 0.9),
        LineaOcr('TRIBUNAL SUPREMO DE ELECCIONES', 0.9),
        LineaOcr('1 2345 0678', 0.9),
        LineaOcr('Nombre: LUIS FERNANDO', 0.9),
        LineaOcr('1°Apellido: SOLANO', 0.9),
        LineaOcr('2°Apellido: PEÑA', 0.9),
        LineaOcr('F. Nac: 14/03/1988', 0.9),
      ]));
      expect((r.identificacion, r.lado), (TiposIdentificacion.cedula, LadoDocumento.frente));
      expect(r.campos[CampoDocumento.cedula]!.valor, '123450678');
      expect(r.campos[CampoDocumento.nombres]!.valor, 'LUIS FERNANDO');
      expect(r.campos[CampoDocumento.apellidos]!.valor, 'SOLANO PEÑA');
      expect(r.campos[CampoDocumento.fechaNacimiento]!.valor, '1988-03-14');
      // Solo OCR: nunca pasa del umbral sin otra pasada que lo confirme.
      expect(r.campos[CampoDocumento.cedula]!.confianza, lessThan(umbralConfianza));
    });

    test('Costa Rica: reverso con MRZ; "Nombre:" devuelve la Ñ', () {
      final r = ExtractorCostaRica().extraer(const LecturaDocumento(lineas: [
        LineaOcr('Nombre: LUIS FERNANDO SOLANO PEÑA', 0.9),
        LineaOcr('IDCRI1234506780<<<<<<<<<<<<<<<', 0.9),
        LineaOcr('8803148M3212312CRI<<<<<<<<<<<2', 0.9),
        LineaOcr('SOLANO<PENA<<LUIS<FERNANDO<<<<', 0.9),
      ]));
      expect((r.identificacion, r.lado), (TiposIdentificacion.cedula, LadoDocumento.reverso));
      expect(r.campos[CampoDocumento.cedula]!.valor, '123450678');
      expect(r.campos[CampoDocumento.cedula]!.confianza, greaterThanOrEqualTo(umbralConfianza));
      expect(r.campos[CampoDocumento.nombres]!.valor, 'LUIS FERNANDO');
      expect(r.campos[CampoDocumento.apellidos]!.valor, 'SOLANO PEÑA');
      expect(r.campos[CampoDocumento.fechaNacimiento]!.valor, '1988-03-14');
    });

    test('Costa Rica: frente del DIMEX (sin código ni MRZ)', () {
      final r = ExtractorCostaRica().extraer(const LecturaDocumento(lineas: [
        LineaOcr('DIRECCION GENERAL DE MIGRACION Y EXTRANJERIA', 0.9),
        LineaOcr('Apellidos', 0.9),
        LineaOcr('ROJAS VARGAS', 0.9),
        LineaOcr('Nombre', 0.9),
        LineaOcr('ANA ISABEL', 0.9),
        LineaOcr('Documento No. 155812345678', 0.9),
        LineaOcr('F.nac 02 07 1990', 0.9),
      ]));
      expect((r.identificacion, r.lado), (TiposIdentificacion.dimex, LadoDocumento.frente));
      expect(r.campos[CampoDocumento.cedula]!.valor, '155812345678');
      expect(r.campos[CampoDocumento.nombres]!.valor, 'ANA ISABEL');
      expect(r.campos[CampoDocumento.apellidos]!.valor, 'ROJAS VARGAS');
      expect(r.campos[CampoDocumento.fechaNacimiento]!.valor, '1990-07-02');
    });

    test('pasadas del OCR: dos que leen lo mismo suben la confianza', () {
      const pasada = [LineaOcr('TRIBUNAL SUPREMO DE ELECCIONES', 0.6), LineaOcr('1 2345 0678', 0.6)];
      final r = ExtractorCostaRica().extraer(const LecturaDocumento(
        lineas: pasada,
        pasadas: [PasadaOcr('gris', pasada, 0.6), PasadaOcr('clahe', pasada, 0.6)],
      ));
      expect(r.campos[CampoDocumento.cedula]!.confianza, greaterThanOrEqualTo(umbralConfianza));
    });

    test('código primero: el QR del TSE da el número del reverso; otro QR no cuenta', () {
      const qr = CodigoLeido('QRCode', 'https://www.consulta.tse.go.cr/x?cedula=102340567&sol=000000000000&sign=x');
      final r = ExtractorCostaRica().extraer(
        const LecturaDocumento(lineas: [LineaOcr('1 9999 0000', 0.9)], codigos: [qr]),
      );
      expect(r.campos[CampoDocumento.cedula]!.valor, '102340567');
      expect(r.campos[CampoDocumento.cedula]!.fuente, FuenteExtraccion.codigo);
      expect(r.campos[CampoDocumento.cedula]!.confianza, greaterThanOrEqualTo(umbralConfianza));
      const ajeno = CodigoLeido('QRCode', 'https://tse.go.cr.otro.com/x?cedula=102340567');
      expect(ExtractorCostaRica.cedulaDeQr(const [ajeno]), isNull);
      expect(
        ExtractorCostaRica.cedulaDeQr(const [CodigoLeido('QRCode', 'http://www.consulta.tse.go.cr/?cedula=102340567')]),
        isNull,
      );
    });

    test('nombre pegado a la etiqueta: la I leída como ¡, | o l', () {
      for (final t in ['Nombre ¡SABEL MARIA', 'Nombre:|SABEL MARIA', 'Nombre:lSABEL MARIA']) {
        final r = ExtractorCostaRica().extraer(LecturaDocumento(lineas: [LineaOcr(t, 0.9)]));
        expect(r.campos[CampoDocumento.nombres]?.valor, 'ISABEL MARIA', reason: t);
      }
      expect(limpiarNombre('¡A MARIA'), 'MARIA');
    });

    test('validaciones cruzadas: lo que no pasa queda dudoso', () {
      const bueno = ValorExtraido('x', 0.95, FuenteExtraccion.mrz);
      ValorExtraido v(String x) => ValorExtraido(x, bueno.confianza, bueno.fuente);
      final r = validarCampos(
        {
          CampoDocumento.cedula: v('023450678'),
          CampoDocumento.nombres: v('ANA 2MARIA'),
          CampoDocumento.apellidos: v('SOLANO PEÑA'),
          CampoDocumento.fechaNacimiento: v('2015-02-30'),
        },
        pais: 'CR',
        tipo: 'cedula',
        hoy: DateTime(2026),
      );
      expect(r[CampoDocumento.cedula]!.confianza, lessThan(umbralConfianza));
      expect(r[CampoDocumento.nombres]!.confianza, lessThan(umbralConfianza));
      expect(r[CampoDocumento.apellidos]!.confianza, 0.95);
      expect(r[CampoDocumento.fechaNacimiento]!.confianza, lessThan(umbralConfianza));
      final menor = validarCampos({CampoDocumento.fechaNacimiento: v('2015-02-10')}, pais: 'CR', tipo: 'cedula', hoy: DateTime(2026));
      expect(menor[CampoDocumento.fechaNacimiento]!.confianza, lessThan(umbralConfianza));
      final enie = validarCampos(
        {CampoDocumento.apellidos: v('SOLANO PENA'), CampoDocumento.nombres: v('ANA')},
        pais: 'CR',
        tipo: 'cedula',
      );
      expect(enie[CampoDocumento.apellidos]!.confianza, lessThan(umbralConfianza));
      expect(enie[CampoDocumento.nombres]!.confianza, 0.95);
      final dimex = validarCampos({CampoDocumento.cedula: v('155812345678')}, pais: 'CR', tipo: 'dimex');
      expect(dimex[CampoDocumento.cedula]!.confianza, 0.95);
    });

    test('DIMEX: fecha sin etiqueta solo si es la única de 18 a 100 años, y se pide revisar', () {
      const lineas = [
        LineaOcr('DIRECCION GENERAL DE MIGRACION Y EXTRANJERIA', 0.9),
        LineaOcr('NICARAGUENSE 02 07 1990', 0.9),
        LineaOcr('Documento No. 155812345678 10 01 2025', 0.9),
        LineaOcr('Expediente No. 1 - 2345 vence 10012027', 0.9),
      ];
      final f = ExtractorCostaRica()
          .extraer(const LecturaDocumento(lineas: lineas))
          .campos[CampoDocumento.fechaNacimiento]!;
      expect(f.valor, '1990-07-02');
      expect(f.confianza, lessThan(umbralConfianza));
      const dos = [...lineas, LineaOcr('OTRA 03 04 1980', 0.9)];
      expect(
        ExtractorCostaRica().extraer(const LecturaDocumento(lineas: dos)).campos[CampoDocumento.fechaNacimiento],
        isNull,
      );
    });

    test('pasadas: si una lee "Nombre:" con Ñ y otra solo la MRZ, queda la Ñ', () {
      const mrz = [
        LineaOcr('IDCRI1234506780<<<<<<<<<<<<<<<', 0.95),
        LineaOcr('8803148M3212312CRI<<<<<<<<<<<2', 0.95),
        LineaOcr('SOLANO<PENA<<LUIS<FERNANDO<<<<', 0.95),
      ];
      const conNombre = [LineaOcr('Nombre: LUIS FERNANDO SOLANO PEÑA', 0.8), ...mrz];
      final r = ExtractorCostaRica().extraer(
        const LecturaDocumento(
          lineas: conNombre,
          pasadas: [PasadaOcr('gris', conNombre, 0.8), PasadaOcr('clahe', mrz, 0.95)],
        ),
      );
      expect(r.campos[CampoDocumento.apellidos]!.valor, 'SOLANO PEÑA');
    });

    test('config: el tipo por defecto es la cédula aunque el jsonb cambie el orden', () {
      final cfg = ConfigSolicitud.desdeJson({
        ...configSolicitud,
        'identificaciones': {
          'dimex': ['cedula_frente'],
          'cedula': ['cedula_frente', 'cedula_reverso'],
        },
      })!;
      expect(cfg.identificaciones.keys, ['cedula', 'dimex']);
      expect(cfg.requeridos(null), ['cedula_frente', 'cedula_reverso']);
      expect(cfg.requeridos('dimex'), ['cedula_frente']);
    });

    test('config: método por defecto solo si está en la lista', () {
      expect(ConfigSolicitud.desdeJson(configSolicitud)!.metodoPorDefecto, 'Efectivo');
      expect(ConfigSolicitud.desdeJson({...configSolicitud, 'metodo_por_defecto': 'Cheque'})!.metodoPorDefecto, isNull);
      expect(ConfigSolicitud.desdeJson({...configSolicitud}..remove('metodo_por_defecto'))!.metodoPorDefecto, isNull);
    });

    test('formato del número por país y tipo (el mismo del servidor)', () {
      expect(identificacionValida('1 2345 0678', pais: 'CR', tipo: 'cedula'), isTrue);
      expect(identificacionValida('023450678', pais: 'CR', tipo: 'cedula'), isFalse);
      expect(identificacionValida('155812345678', pais: 'CR', tipo: 'dimex'), isTrue);
      expect(identificacionValida('255812345678', pais: 'CR', tipo: 'dimex'), isFalse);
      expect(identificacionValida('1 234 567 890', pais: 'CO', tipo: 'cedula'), isTrue);
      expect(identificacionValida('12345', pais: 'CO', tipo: 'cedula'), isFalse);
    });

    test('fecha genérica solo si hay una única fecha plausible', () {
      final una = fechaGenerica(const LecturaDocumento(lineas: [LineaOcr('NACIMIENTO 17-MAY-1990', 0.9)]), hoy: DateTime(2026));
      expect(una!.valor, '1990-05-17');
      expect(fechaGenerica(const LecturaDocumento(lineas: [LineaOcr('17/05/1990 01/02/1985', 0.9)]), hoy: DateTime(2026)), isNull);
    });
  });

  group('formato', () {
    test('montos en la unidad mínima, sin double', () {
      expect(formatearMonto(BigInt.from(1500000), moneda: 'COP', decimales: 0), r'$1.500.000');
      expect(formatearMonto(BigInt.from(150050), moneda: 'CRC', decimales: 2), '₡1.500,50');
      expect(formatearMonto(BigInt.from(150050), moneda: 'PEN', decimales: 2), 'PEN 1.500,50');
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
    final semantica = tester.ensureSemantics();
    final lector = LectorFalso();
    final preparador = PreparadorFalso();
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
        home: PantallaNuevaSolicitud(
          fuente: FuenteFalsa(),
          lector: lector,
          preparador: preparador,
          // Simula otra solicitud en curso con esta cédula.
          cedulaActiva: (cedula, {required propia}) async => cedula == '1999999999',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    FilledButton botonDe(String k) =>
        tester.widget<FilledButton>(find.descendant(of: find.byKey(Key(k)), matching: find.byType(FilledButton)));
    FilledButton boton() => botonDe('solicitud.enviar');
    FilledButton continuar() => botonDe('solicitud.continuar');
    // Paso 1 de 2: solo la identidad; "Continuar" bloqueado hasta validarla.
    expect(find.text(TextosSolicitud.pasoDe(1, 2)), findsOneWidget);
    expect(find.byKey(const Key('solicitud.telefono')), findsNothing);
    expect(continuar().onPressed, isNull);

    Future<void> agregar(String etiqueta) async {
      await tester.tap(find.bySemanticsLabel(TextosSolicitud.agregarDocumento).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(TextosSolicitud.elegirImagen).last);
      // Preparación y vista previa: se usa la foto preparada.
      await tester.runAsync(() async {
        for (var i = 0; i < 50 && find.byKey(const Key('vista.usar')).evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('vista.imagen.0')), findsOneWidget);
      await tester.tap(find.byKey(const Key('vista.usar')));
      await tester.runAsync(() async {
        await tester.pump();
        // Listo cuando se puede volver a agregar (terminaron análisis, compresión y guardado).
        bool listo() =>
            find.text(etiqueta).evaluate().isNotEmpty &&
            tester.widget<CobroZonaCarga>(find.byType(CobroZonaCarga)).alAgregar != null;
        for (var i = 0; i < 100 && !listo(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
    }

    // El espécimen trae MRZ: en Colombia es el reverso (la lectura corrige el lado provisional).
    await agregar('Reverso');
    expect(find.text('Reverso'), findsOneWidget);
    expect(find.text('Frente'), findsNothing);
    // La cédula salió de OCR genérico: lectura dudosa, datos desplegados y el campo resaltado.
    expect(find.text(TextosSolicitud.lecturaDudosa), findsOneWidget);
    expect(find.text('${TextosSolicitud.revisa([TextosSolicitud.camposRevisar['cedula']!])}\n'
        '${TextosSolicitud.faltan([TextosSolicitud.tipo('cedula_frente')])}'), findsOneWidget);
    expect(find.text('ERIKSSON'), findsOneWidget);
    expect(find.text('ANNA MARIA'), findsOneWidget);
    expect(find.text('12 ago 1974'), findsOneWidget);
    expect(find.text('1 234 567 890'), findsOneWidget); // campo
    expect(find.text('Cédula · 1 234 567 890'), findsOneWidget); // encabezado: tipo y número
    expect(find.text('ANNA MARIA ERIKSSON'), findsOneWidget);
    // El avatar es el rostro recortado (no el ícono de persona).
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.person_rounded), findsNothing);
    // La segunda imagen se lee como frente (rostro y texto, sin MRZ).
    await agregar('Frente');
    expect(find.text('Frente'), findsOneWidget);
    expect(find.text('Reverso'), findsOneWidget);
    // El análisis usa la foto preparada, nunca la original (ADR-021).
    expect(preparador.recibidas, hasLength(2));
    expect(lector.leidas.where((l) => preparador.recibidas.any((o) => listEquals(o, l))), isEmpty);
    // Tocar una miniatura abre la imagen (no un selector de tipo).
    await tester.tap(find.ancestor(of: find.text('Frente'), matching: find.byType(CobroMiniaturaCarga)));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(TextosCore.cerrar).last);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);

    TextField campo(String k) =>
        tester.widget<TextField>(find.descendant(of: find.byKey(Key(k)), matching: find.byType(TextField)));
    Finder campoF(String k) => find.descendant(of: find.byKey(Key(k)), matching: find.byType(TextField));

    // Falta confirmar la cédula dudosa.
    expect(continuar().onPressed, isNull);
    await tester.showKeyboard(campoF('solicitud.cedula'));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(continuar().onPressed, isNotNull);
    expect(find.text(TextosSolicitud.datosRevisados), findsOneWidget);
    expect(find.text(TextosSolicitud.lecturaDudosa), findsNothing);

    // Solo cliente nuevo: una cédula que ya es cliente bloquea el paso 1.
    await tester.enterText(campoF('solicitud.cedula'), '1000000001');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.yaEsCliente), findsOneWidget);
    expect(continuar().onPressed, isNull);
    await tester.enterText(campoF('solicitud.cedula'), '1234567890');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.yaEsCliente), findsNothing);
    expect(continuar().onPressed, isNotNull);
    // Otra solicitud activa con la misma cédula: tampoco se continúa.
    await tester.enterText(campoF('solicitud.cedula'), '1999999999');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.solicitudActiva), findsOneWidget);
    expect(continuar().onPressed, isNull);
    await tester.enterText(campoF('solicitud.cedula'), '1234567890');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.solicitudActiva), findsNothing);
    expect(continuar().onPressed, isNotNull);

    // Paso 2 de 2: encabezado fijo con la identidad, y los datos del crédito.
    await tester.tap(find.byKey(const Key('solicitud.continuar')));
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.pasoDe(2, 2)), findsOneWidget);
    expect(find.byKey(const Key('solicitud.documentos')), findsNothing);
    final resumen = find.byKey(const Key('solicitud.resumen'));
    expect(find.descendant(of: resumen, matching: find.text('ANNA MARIA ERIKSSON')), findsOneWidget);
    expect(find.descendant(of: resumen, matching: find.text('Cédula · 1 234 567 890')), findsOneWidget);
    expect(find.descendant(of: resumen, matching: find.byType(TextField)), findsNothing);
    expect(boton().onPressed, isNull);

    await tester.enterText(campoF('solicitud.telefono'), '3001234567');
    await tester.enterText(find.byKey(const Key('solicitud.monto')), '300000');
    await tester.pumpAndSettle();
    expect(find.text('300.000'), findsOneWidget);
    expect(campo('solicitud.telefono').controller!.text, '300 1234567');
    // Método por defecto de la config (P9): ya viene elegido.
    expect(find.descendant(of: find.byKey(const Key('solicitud.metodo')), matching: find.text('Efectivo')), findsOneWidget);
    await tester.tap(find.byKey(const Key('solicitud.metodo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Efectivo').last);
    await tester.pumpAndSettle();
    expect(boton().onPressed, isNull); // falta el consentimiento
    await tester.tap(find.byKey(const Key('solicitud.consentimiento')));
    await tester.pumpAndSettle();
    expect(boton().onPressed, isNotNull);

    // Teléfono inválido para el país: no se puede enviar.
    await tester.enterText(campoF('solicitud.telefono'), '1234567');
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.telefonoInvalido), findsOneWidget);
    expect(boton().onPressed, isNull);
    await tester.enterText(campoF('solicitud.telefono'), '3001234567');
    await tester.pumpAndSettle();
    expect(boton().onPressed, isNotNull);

    // "Volver" regresa al paso 1 con todo lo cargado; y de nuevo al 2 con lo escrito.
    await tester.tap(find.bySemanticsLabel(TextosCore.volver));
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.pasoDe(1, 2)), findsOneWidget);
    expect(find.byType(CobroMiniaturaCarga), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('solicitud.continuar')));
    await tester.pumpAndSettle();
    expect(campo('solicitud.telefono').controller!.text, '300 1234567');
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
    expect(find.text(TextosSolicitud.rangoMonto(r'$50.000', r'$2.000.000')), findsWidgets);
    semantica.dispose();
  });

  testWidgets('foto sin documento detectado: no se puede usar ni se lee', (tester) async {
    tester.view.physicalSize = const Size(1200, 4200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final lector = LectorFalso();
    final preparador = PreparadorFalso(detecta: false);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        buildConfigProvider.overrideWithValue(const BuildConfig(
          serverUrl: 'https://api.prueba.test',
          tenantSlug: 'demo',
          appName: 'Cobro',
          logoAsset: 'x.png',
          moneda: Moneda(codigo: 'COP', decimales: 0),
        )),
        sesionProvider.overrideWithValue(const Sesion(
          usuarioId: 'u1',
          usuario: 'ana',
          nombre: 'Ana',
          rol: 'analista',
          permisos: {'solicitud.crear'},
          tenant: 'demo',
          modulos: ['clientes', 'solicitud'],
          configModulos: {'solicitud': configSolicitud},
        )),
        registroModulosProvider.overrideWithValue(RegistroModulos.crear([ModuloClientesFalso(), SolicitudModule()])),
        servicioSolicitudesProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        theme: construirTemaCobro(),
        home: PantallaNuevaSolicitud(fuente: FuenteFalsa(), lector: lector, preparador: preparador),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(TextosSolicitud.agregarDocumento).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(TextosSolicitud.elegirImagen).last);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.documentoNoDetectado), findsOneWidget);
    expect(find.byKey(const Key('vista.usar')), findsNothing);
    // Repetir vuelve a pedir la foto: otra vez sin documento.
    await tester.tap(find.byKey(const Key('vista.repetir')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(preparador.recibidas, hasLength(2));
    await tester.tap(find.bySemanticsLabel(TextosCore.cerrar).last);
    await tester.pumpAndSettle();
    expect(lector.leidas, isEmpty);
    expect(find.byType(CobroMiniaturaCarga), findsNothing);
  });

  Future<void> abrir(
    WidgetTester tester, {
    required FuenteFalsa fuente,
    required LectorFalso lector,
    Map<String, Object> config = configSolicitud,
    bool esperar = true,
  }) async {
    tester.view.physicalSize = const Size(1200, 4200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        buildConfigProvider.overrideWithValue(const BuildConfig(
          serverUrl: 'https://api.prueba.test',
          tenantSlug: 'demo',
          appName: 'Cobro',
          logoAsset: 'x.png',
          moneda: Moneda(codigo: 'COP', decimales: 0),
        )),
        sesionProvider.overrideWithValue(Sesion(
          usuarioId: 'u1',
          usuario: 'ana',
          nombre: 'Ana',
          rol: 'analista',
          permisos: const {'solicitud.crear'},
          tenant: 'demo',
          modulos: const ['clientes', 'solicitud'],
          configModulos: {'solicitud': config},
        )),
        registroModulosProvider.overrideWithValue(RegistroModulos.crear([ModuloClientesFalso(), SolicitudModule()])),
        servicioSolicitudesProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        theme: construirTemaCobro(),
        home: PantallaNuevaSolicitud(fuente: fuente, lector: lector, preparador: PreparadorFalso()),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(TextosSolicitud.agregarDocumento).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(TextosSolicitud.elegirImagen).last);
    await tester.runAsync(() async {
      for (var i = 0; i < 50 && find.byKey(const Key('vista.usar')).evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    // Todas las fotos en una sola vista previa.
    for (var i = 0; i < fuente.porVez; i++) {
      expect(find.byKey(Key('vista.imagen.$i')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('vista.usar')));
    if (!esperar) return;
    await tester.runAsync(() async {
      bool listo() =>
          find.byType(CobroMiniaturaCarga).evaluate().length == fuente.porVez &&
          tester.widget<CobroZonaCarga>(find.byType(CobroZonaCarga)).alAgregar != null;
      for (var i = 0; i < 100 && !listo(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets('galería: dos imágenes a la vez, cada una a su lado por el contenido', (tester) async {
    final fuente = FuenteFalsa(porVez: 2);
    // La primera es el reverso (MRZ) y la segunda el frente: quedan al revés de lo provisional.
    await abrir(tester, fuente: fuente, lector: LectorFalso(lecturas: const [reversoFalso, frenteFalso]));
    expect(fuente.maximos, [2]);
    expect(find.text('Frente'), findsOneWidget);
    expect(find.text('Reverso'), findsOneWidget);
    expect(find.textContaining('Las dos imágenes'), findsNothing);
    final marcadas = tester.widgetList<CobroMiniaturaCarga>(find.byType(CobroMiniaturaCarga)).where((m) => m.marcada);
    expect(marcadas, isEmpty);
  });

  testWidgets('galería: dos imágenes del mismo lado se marcan hasta quitar una', (tester) async {
    await abrir(tester, fuente: FuenteFalsa(porVez: 2), lector: LectorFalso(lecturas: const [reversoFalso, reversoFalso]));
    expect(find.text(TextosSolicitud.ladoRepetido('reverso')), findsOneWidget);
    expect(find.text(TextosSolicitud.reemplazaUna), findsOneWidget);
    expect(tester.widgetList<CobroMiniaturaCarga>(find.byType(CobroMiniaturaCarga)).every((m) => m.marcada), isTrue);
    await tester.tap(find.bySemanticsLabel(TextosSolicitud.quitarImagen('Frente')));
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.ladoRepetido('reverso')), findsNothing);
    expect(tester.widget<CobroMiniaturaCarga>(find.byType(CobroMiniaturaCarga)).marcada, isFalse);
  });

  testWidgets('tipo de documento automático: sin reconocerlo la lectura falla y no se continúa', (tester) async {
    final cr = <String, Object>{
      ...configSolicitud,
      'identificaciones': {
        'cedula': ['cedula_frente', 'cedula_reverso'],
        'dimex': ['cedula_frente'],
      },
      'pais_documento': 'CR',
      'pais_telefono': 'CR',
    };
    // Texto y rostro sin nada que diga si es cédula o DIMEX.
    const ambiguo = LecturaDocumento(
      lineas: [LineaOcr('DOCUMENTO DE PRUEBA', 0.9), LineaOcr('NOMBRE ANA', 0.9)],
      confianza: 0.9,
      rostro: RectanguloRostro(20, 10, 30, 30),
    );
    await abrir(tester, fuente: FuenteFalsa(), lector: LectorFalso(lecturas: const [ambiguo]), config: cr);
    expect(find.text(TextosSolicitud.noReconocido), findsOneWidget);
    expect(tester.widget<CobroMiniaturaCarga>(find.byType(CobroMiniaturaCarga)).marcada, isTrue);
    // No hay selector manual del tipo.
    expect(find.byKey(const Key('solicitud.identificacion')), findsNothing);
  });

  testWidgets('tipo de documento: el otro lado lo reconoce y se levanta el aviso', (tester) async {
    final cr = <String, Object>{
      ...configSolicitud,
      'identificaciones': {
        'cedula': ['cedula_frente', 'cedula_reverso'],
        'dimex': ['cedula_frente'],
      },
      'pais_documento': 'CR',
      'pais_telefono': 'CR',
    };
    const sinTipo = LecturaDocumento(lineas: [LineaOcr('REVERSO DE PRUEBA', 0.9)], confianza: 0.9);
    const cedula = LecturaDocumento(
      lineas: [LineaOcr('CEDULA DE IDENTIDAD', 0.9), LineaOcr('1 1234 0567', 0.9)],
      confianza: 0.9,
      rostro: RectanguloRostro(20, 10, 30, 30),
    );
    await abrir(tester, fuente: FuenteFalsa(porVez: 2), lector: LectorFalso(lecturas: const [sinTipo, cedula]), config: cr);
    expect(find.text(TextosSolicitud.noReconocido), findsNothing);
    expect(find.text('Cédula · 1 1234 0567'), findsOneWidget);
  });

  testWidgets('tipo de documento automático: DIMEX reconocido en el encabezado', (tester) async {
    final cr = <String, Object>{
      ...configSolicitud,
      'identificaciones': {
        'cedula': ['cedula_frente', 'cedula_reverso'],
        'dimex': ['cedula_frente'],
      },
      'pais_documento': 'CR',
      'pais_telefono': 'CR',
    };
    const dimex = LecturaDocumento(
      lineas: [
        LineaOcr('DIRECCION GENERAL DE MIGRACION Y EXTRANJERIA', 0.9),
        LineaOcr('Documento No. 155812345678', 0.9),
      ],
      confianza: 0.9,
      rostro: RectanguloRostro(20, 10, 30, 30),
    );
    await abrir(tester, fuente: FuenteFalsa(), lector: LectorFalso(lecturas: const [dimex]), config: cr);
    expect(find.text(TextosSolicitud.noReconocido), findsNothing);
    expect(find.text('DIMEX · 1558 1234 5678'), findsOneWidget);
  });

  testWidgets('frente y reverso de documentos distintos: lectura fallida y las dos marcadas', (tester) async {
    final cr = <String, Object>{
      ...configSolicitud,
      'identificaciones': {
        'cedula': ['cedula_frente', 'cedula_reverso'],
        'dimex': ['cedula_frente'],
      },
      'pais_documento': 'CR',
      'pais_telefono': 'CR',
    };
    const frente = LecturaDocumento(
      lineas: [LineaOcr('CEDULA DE IDENTIDAD', 0.9), LineaOcr('1 1234 0567', 0.9)],
      confianza: 0.9,
      rostro: RectanguloRostro(20, 10, 30, 30),
    );
    // Reverso de otra persona: otro número.
    const reversoOtro = LecturaDocumento(
      lineas: [LineaOcr('2 2222 2223', 0.9), LineaOcr('IDCRI<<<<<<<<<<<<<<<<<<<<<<<<', 0.9)],
      confianza: 0.9,
    );
    await abrir(tester, fuente: FuenteFalsa(porVez: 2), lector: LectorFalso(lecturas: const [frente, reversoOtro]), config: cr);
    expect(find.text(TextosSolicitud.noCoinciden), findsOneWidget);
    expect(tester.widgetList<CobroMiniaturaCarga>(find.byType(CobroMiniaturaCarga)).every((m) => m.marcada), isTrue);
    // Quitar la que no corresponde levanta el aviso.
    await tester.tap(find.bySemanticsLabel(TextosSolicitud.quitarImagen('Reverso')));
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.noCoinciden), findsNothing);
  });

  testWidgets('análisis: marco animado con el paso real y borde del resultado al terminar', (tester) async {
    final pausa = Completer<void>();
    await abrir(
      tester,
      fuente: FuenteFalsa(porVez: 1),
      lector: LectorFalso(lecturas: const [reversoFalso], pausa: pausa),
      esperar: false,
    );
    await tester.runAsync(() async {
      for (var i = 0; i < 50 && find.text(TextosSolicitud.leyendoTexto).evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    // Mientras se lee: el paso que de verdad está corriendo, sobre la miniatura que se analiza.
    expect(find.text(TextosSolicitud.leyendoTexto), findsOneWidget);
    final analisis = find.byKey(const Key('solicitud.analisis'));
    expect(tester.widget<CobroAnalisisDocumento>(analisis).resultado, isNull);
    expect(find.descendant(of: analisis, matching: find.byType(CobroMiniaturaCarga)), findsOneWidget);
    pausa.complete();
    await tester.runAsync(() async {
      for (var i = 0; i < 100 && tester.widget<CobroZonaCarga>(find.byType(CobroZonaCarga)).alAgregar == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.text(TextosSolicitud.leyendoTexto), findsNothing);
    expect(tester.widget<CobroAnalisisDocumento>(analisis).resultado, isNot(CobroEstadoProceso.procesando));
    expect(tester.widget<CobroAnalisisDocumento>(analisis).resultado, isNotNull);
  });
}
