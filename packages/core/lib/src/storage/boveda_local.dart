import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart';

import 'base_local.dart';
import 'secret_store.dart';

/// SQLCipher no está cargado (se cargó SQLite sin cifrado). Nunca se abre la base así.
class SqlCipherNoDisponible implements Exception {
  @override
  String toString() => 'SQLCipher no está disponible: la base local no se abre sin cifrado';
}

/// Abre y destruye la base local cifrada. La clave (256 bits aleatorios) vive solo en el
/// SecretStore. Borrar la clave deja el archivo ilegible: eso hace [destruir].
class BovedaLocal {
  BovedaLocal({required this.secretos, required this.rutaArchivo});

  final SecretStore secretos;
  final String rutaArchivo;
  BaseLocal? _base;

  BaseLocal? get abierta => _base;

  Future<BaseLocal> abrir() async {
    final actual = _base;
    if (actual != null) return actual;
    var clave = await secretos.leer(ClavesSecretas.claveBaseLocal);
    if (clave == null) {
      // Clave nueva: un archivo viejo sin su clave es basura ilegible.
      final f = File(rutaArchivo);
      if (f.existsSync()) f.deleteSync();
      clave = _claveAleatoria();
      await secretos.escribir(ClavesSecretas.claveBaseLocal, clave);
    }
    final hex = clave;
    final base = BaseLocal(NativeDatabase(File(rutaArchivo), setup: (db) => configurarCifrado(db, hex)));
    _base = base;
    return base;
  }

  /// Borra la clave y el archivo. Se llama cuando el servidor revoca el dispositivo.
  Future<void> destruir() async {
    await secretos.borrar(ClavesSecretas.claveBaseLocal);
    final b = _base;
    _base = null;
    if (b != null) await b.close();
    for (final sufijo in ['', '-wal', '-shm', '-journal']) {
      final f = File('$rutaArchivo$sufijo');
      if (f.existsSync()) f.deleteSync();
    }
  }

  static String _claveAleatoria() {
    final r = Random.secure();
    return List.generate(32, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}

/// Aplica la clave cruda de 256 bits y verifica que de verdad se cargó SQLCipher.
void configurarCifrado(Database db, String claveHex) {
  final version = db.select('PRAGMA cipher_version');
  if (version.isEmpty || (version.first.values.first?.toString() ?? '').isEmpty) {
    throw SqlCipherNoDisponible();
  }
  db.execute("PRAGMA key = \"x'$claveHex'\"");
  // Falla aquí (y no más tarde) si la clave no corresponde al archivo.
  db.select('SELECT count(*) FROM sqlite_master');
}
