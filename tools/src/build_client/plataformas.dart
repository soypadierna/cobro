import 'modelo.dart';

/// Archivos de branding por plataforma (relativos a app/). Los archivos nativos de la app
/// ya los incluyen; aquí solo se generan sus valores por cliente.
Map<String, String> generarBrandingPlataformas(ConfigCliente c) => {
      // Android: build.gradle.kts lee applicationId y appName.
      'android/cobro_build.properties': [
        '# GENERADO por tools/build_client. NO EDITAR A MANO.',
        'applicationId=${c.packageId}',
        'appName=${_escaparProperties(c.appName)}',
        '',
      ].join('\n'),
      // Windows: título de ventana, metadatos del .exe y nombre del ejecutable.
      'windows/runner/cobro_build.h': [
        '// GENERADO por tools/build_client. NO EDITAR A MANO.',
        '#pragma once',
        '#define COBRO_APP_NAME_W L"${_escaparCWide(c.appName)}"',
        '#define COBRO_APP_NAME_RC "${_escaparC(c.appName)}"',
        '#define COBRO_PACKAGE_ID_RC "${c.packageId}"',
        '#define COBRO_BINARY_NAME_RC "cobro_${c.slug}"',
        '',
      ].join('\n'),
      'windows/cobro_build.cmake': [
        '# GENERADO por tools/build_client. NO EDITAR A MANO.',
        'set(BINARY_NAME "cobro_${c.slug}")',
        '',
      ].join('\n'),
      // iOS (preparado): bundle id y nombre visible.
      'ios/Flutter/CobroBuild.xcconfig': [
        '// GENERADO por tools/build_client. NO EDITAR A MANO.',
        'PRODUCT_BUNDLE_IDENTIFIER=${c.packageId}',
        'COBRO_APP_NAME=${c.appName}',
        '',
      ].join('\n'),
      // Íconos (flutter_launcher_icons).
      'cobro_icons.yaml': [
        '# GENERADO por tools/build_client. NO EDITAR A MANO.',
        'flutter_launcher_icons:',
        '  image_path: "${c.icon.replaceAll(r'\', '/')}"',
        '  android: true',
        '  ios: true',
        '  remove_alpha_ios: true',
        '  windows:',
        '    generate: true',
        '    icon_size: 256',
        '',
      ].join('\n'),
    };

String _escaparProperties(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r == 0x5C) {
      b.write(r'\\');
    } else if (r < 0x20 || r > 0x7E) {
      b.write('\\u${r.toRadixString(16).padLeft(4, '0')}');
    } else {
      b.writeCharCode(r);
    }
  }
  return b.toString();
}

String _escaparC(String s) => s.replaceAll(r'\', r'\\').replaceAll('"', r'\"');

String _escaparCWide(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r == 0x22 || r == 0x5C) {
      b.write('\\${String.fromCharCode(r)}');
    } else if (r < 0x20 || r > 0x7E) {
      b.write(r > 0xFFFF ? '\\U${r.toRadixString(16).padLeft(8, '0')}' : '\\u${r.toRadixString(16).padLeft(4, '0')}');
    } else {
      b.writeCharCode(r);
    }
  }
  return b.toString();
}
