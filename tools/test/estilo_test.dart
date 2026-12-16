import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Raíz real del repo: funciona con `dart test` desde tools/ o desde la raíz.
final raizRepo = p.basename(Directory.current.path) == 'tools' ? Directory.current.parent.path : Directory.current.path;

/// Patrones prohibidos fuera de packages/core/lib/src/theme (ADR-017): los módulos y la app usan
/// tokens y componentes, nunca colores ni tamaños literales.
final prohibidos = <String, RegExp>{
  'color literal': RegExp(r'Color\(0x|Color\.fromARGB|Color\.fromRGBO|Colors\.(?!transparent\b)\w+'),
  'tamaño de fuente literal': RegExp(r'fontSize:\s*\d'),
  'espaciado literal': RegExp(r'EdgeInsets\.\w+\([^)]*\b\d+(\.\d+)?\b'),
  'medida literal': RegExp(r'(height|width|dimension|size):\s*\d'),
  'radio literal': RegExp(r'(BorderRadius|Radius)\.circular\(\s*\d'),
  // ADR-020: todos los modales usan CobroModal / CobroHoja (una sola transición, en core).
  'modal fuera de core': RegExp(
    r'\b(showModalBottomSheet|showDialog|showGeneralDialog|showCupertinoSheet|showCupertinoModalPopup|'
    r'showCupertinoDialog|showDatePicker|showTimePicker|showBottomSheet)\s*[<(]|\b(CupertinoSheetRoute|DialogRoute|'
    r'ModalBottomSheetRoute|RawDialogRoute)\b',
  ),
};

void main() {
  test('ningún módulo ni la app usan colores o tamaños literales ni modales propios', () {
    final dirs = [
      Directory(p.join(raizRepo, 'app', 'lib')),
      for (final base in ['modules', 'modules_mock'])
        if (Directory(p.join(raizRepo, base)).existsSync())
          for (final m in Directory(p.join(raizRepo, base)).listSync().whereType<Directory>())
            Directory(p.join(m.path, 'lib')),
    ].where((d) => d.existsSync());
    expect(dirs, isNotEmpty);
    final hallazgos = <String>[];
    for (final d in dirs) {
      for (final f in d.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        if (f.path.endsWith('.g.dart')) continue;
        final lineas = f.readAsLinesSync();
        for (var i = 0; i < lineas.length; i++) {
          final l = lineas[i].trimLeft();
          if (l.startsWith('//')) continue;
          for (final e in prohibidos.entries) {
            if (e.value.hasMatch(l)) hallazgos.add('${p.relative(f.path, from: raizRepo)}:${i + 1}: ${e.key}: $l');
          }
        }
      }
    }
    expect(hallazgos, isEmpty, reason: hallazgos.join('\n'));
  });
}
