import 'dart:io';

import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory dir;
  late String ruta;
  late SecretStoreMemoria secretos;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('cobro_boveda_');
    ruta = '${dir.path}${Platform.pathSeparator}local.db';
    secretos = SecretStoreMemoria();
  });
  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('usa SQLCipher', () {
    final db = sqlite3.openInMemory();
    final v = db.select('PRAGMA cipher_version');
    db.close();
    expect(v.first.values.first.toString(), isNotEmpty);
  });

  test('crea la clave en el SecretStore y el archivo queda cifrado', () async {
    final boveda = BovedaLocal(secretos: secretos, rutaArchivo: ruta);
    final base = await boveda.abrir();
    await base.guardarAjuste('dato', 'secreto-de-prueba');
    await base.close();

    expect(secretos.valores[ClavesSecretas.claveBaseLocal], hasLength(64));
    final bytes = File(ruta).readAsBytesSync();
    expect(String.fromCharCodes(bytes.take(15)), isNot('SQLite format 3'));
    expect(String.fromCharCodes(bytes).contains('secreto-de-prueba'), isFalse);

    final otra = BovedaLocal(secretos: secretos, rutaArchivo: ruta);
    expect(await (await otra.abrir()).ajuste('dato'), 'secreto-de-prueba');
    await otra.abierta!.close();
  });

  test('sin la clave (o con otra) el archivo no se puede leer', () async {
    final boveda = BovedaLocal(secretos: secretos, rutaArchivo: ruta);
    await (await boveda.abrir()).guardarAjuste('dato', 'x');
    await boveda.abierta!.close();

    final db = sqlite3.open(ruta);
    expect(() => db.select('SELECT * FROM ajustes'), throwsA(isA<SqliteException>()));
    db.close();

    final mala = sqlite3.open(ruta);
    expect(() => configurarCifrado(mala, 'ab' * 32), throwsA(isA<SqliteException>()));
    mala.close();
  });

  test('destruir borra la clave y el archivo', () async {
    final boveda = BovedaLocal(secretos: secretos, rutaArchivo: ruta);
    await (await boveda.abrir()).customStatement('SELECT 1');
    await boveda.destruir();
    expect(secretos.valores.containsKey(ClavesSecretas.claveBaseLocal), isFalse);
    expect(File(ruta).existsSync(), isFalse);
    expect(boveda.abierta, isNull);
  });

  test('un archivo sin su clave se descarta y se crea uno nuevo', () async {
    final boveda = BovedaLocal(secretos: secretos, rutaArchivo: ruta);
    await (await boveda.abrir()).guardarAjuste('dato', 'viejo');
    await boveda.abierta!.close();
    secretos.valores.clear();

    final nueva = BovedaLocal(secretos: secretos, rutaArchivo: ruta);
    expect(await (await nueva.abrir()).ajuste('dato'), isNull);
    await nueva.abierta!.close();
  });
}

