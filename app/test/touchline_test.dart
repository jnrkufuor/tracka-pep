// Touchline, Tracka's icon system (lib/widgets/touchline.dart). These keep
// the rule "every icon is a Touchline icon, except Pep" true as the app grows.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracka/widgets/ds.dart';
import 'package:tracka/widgets/line_icons.g.dart';
import 'package:tracka/widgets/touchline.dart';
import 'package:tracka/widgets/touchline.g.dart';

void main() {
  group('Touchline', () {
    test('every icon has an outline and a solid version', () {
      expect(touchlineSolid.keys.toSet(), touchlineOutline.keys.toSet());
      expect(touchlineOutline.length, greaterThanOrEqualTo(100));
    });

    test('every older icon name is drawn by Touchline, except Pep', () {
      for (final n in linePaths.keys) {
        if (n == 'pep') {
          expect(Touchline.resolve(n), isNull, reason: 'Pep keeps his own eye');
          continue;
        }
        expect(Touchline.resolve(n), isNotNull, reason: '"$n" has no Touchline icon: map it in Touchline.names or draw one');
      }
    });

    test('"-on" means the solid weight', () {
      expect(Touchline.resolve('home-on'), ('home', true));
      expect(Touchline.resolve('heart-on'), ('respect', true));
      expect(Touchline.resolve('heart'), ('respect', false));
    });

    test('every icon name written in the app exists (no silent fallback)', () {
      final named = RegExp(r"""(?:TIcon\(|icon: |IconTile\(icon: |IconDetail\()'([a-z0-9-]+)'""");
      final missing = <String>{};
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart') || f.path.endsWith('.g.dart')) continue;
        for (final m in named.allMatches(f.readAsStringSync())) {
          final n = m.group(1)!;
          if (Touchline.resolve(n) == null && !Touchline.own.contains(n)) missing.add('$n (${f.path})');
        }
      }
      expect(missing, isEmpty);
    });

    // An icon on a coloured background is always the solid weight (user
    // review, Stage 7h). JobCircle.on() is the colour for "a glyph on a job
    // colour", so any TIcon using it must also say solid: true.
    test('icons on coloured circles are solid', () {
      final call = RegExp(r'TIcon\([^;]*?JobCircle\.on\([^)]*\)[^)]*\)');
      final outline = <String>[];
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart') || f.path.endsWith('.g.dart')) continue;
        for (final m in call.allMatches(f.readAsStringSync())) {
          if (!m.group(0)!.contains('solid:')) outline.add('${f.path}: ${m.group(0)}');
        }
      }
      expect(outline, isEmpty);
    });

    testWidgets('draws at phone sizes without errors, outline and solid', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Wrap(children: [
          for (final n in Touchline.all) ...[TIcon(n, size: 16), TIcon(n, size: 24, solid: true)],
        ]),
      ));
      expect(tester.takeException(), isNull);
      expect(find.byType(TIcon), findsNWidgets(Touchline.all.length * 2));
    });
  });
}
