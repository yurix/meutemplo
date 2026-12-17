import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_templo/appearance.dart';

void main() {
  test('Contraste de texto e de controles em todas as paletas', () {
    for (final dark in [true, false]) {
      for (final high in [true, false]) {
        final theme = refuge(dark, high, {});
        final scheme = theme.colorScheme;
        double ratio(Color a, Color b) {
          final values = [a.computeLuminance(), b.computeLuminance()]..sort();
          return (values.last + .05) / (values.first + .05);
        }

        expect(
          ratio(scheme.onSurface, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          ratio(scheme.onPrimary, scheme.primary),
          greaterThanOrEqualTo(4.5),
        );
        for (final icon in theme.extension<DetailColors>()!.icons) {
          expect(ratio(icon, scheme.surface), greaterThanOrEqualTo(3));
        }
      }
    }
  });
  test('Baixa estimulação neutraliza detalhes e preserva escolhas', () {
    final prefs = {'low': true, 'sat': 'Normal', 'sound': true};
    final t = refuge(false, false, prefs);
    expect(t.extension<DetailColors>()!.icons.toSet(), {
      t.colorScheme.onSurface,
    });
    expect(prefs['sound'], true);
  });
}
