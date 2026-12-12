import 'package:cobro_core/cobro_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('el tema expone los tokens como ThemeExtension', () {
    final t = construirTemaCobro();
    expect(t.extension<CobroTokens>(), isNotNull);
    expect(t.colorScheme.primary, tokensBase.colores.primario);
  });

  test('aplica theme_overrides del cliente', () {
    final t = construirTemaCobro(overridesColores: {'primario': '#0B5FFF'});
    expect(t.extension<CobroTokens>()!.colores.primario, const Color(0xFF0B5FFF));
    expect(t.colorScheme.primary, const Color(0xFF0B5FFF));
  });

  test('rechaza claves o colores inválidos', () {
    expect(() => construirTemaCobro(overridesColores: {'rosado': '#FFFFFF'}), throwsArgumentError);
    expect(() => colorDesdeHex('azul'), throwsFormatException);
  });

  testWidgets('context.tokens está disponible en los widgets', (tester) async {
    late CobroTokens leidos;
    await tester.pumpWidget(MaterialApp(
      theme: construirTemaCobro(),
      home: Builder(builder: (context) {
        leidos = context.tokens;
        return const SizedBox();
      }),
    ));
    expect(leidos.espacios.m, tokensBase.espacios.m);
  });
}
