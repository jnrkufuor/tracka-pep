import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tracka/screens/home_screen.dart' show CountdownCard, TodayHero;
import 'package:tracka/screens/pep_screen.dart';
import 'package:tracka/screens/shell.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/pep.dart';
import 'package:tracka/widgets/visual_cards.dart';

import 'screens_test.dart' show fixtures, readyState;

/// Visual pass (Phase 1): three card types, pictures only from real data.
/// The goal-aware hierarchy (state/relevance.dart) is unchanged; these check
/// that the looks follow the rules in widgets/visual_cards.dart.

Future<AppState> _pump(WidgetTester tester, Widget home, {bool fresh = false, String? goal, Map<String, Object> extra = const {}}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final s = (await tester.runAsync(() => readyState(dayOne: fresh, fresh: fresh, goal: goal, extra: extra)))!;
  await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
    value: s,
    child: MaterialApp(theme: trackaTheme(), home: home),
  ));
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  return s;
}

Future<void> _done(WidgetTester tester, AppState s) async {
  await tester.pumpWidget(const SizedBox());
  s.dispose();
}

/// Progress where every measurement has a single result: baselines only.
Map<String, Object> _baselinesOnly() {
  final p = jsonDecode(jsonEncode(fixtures['/v1/progress'])) as Map<String, dynamic>;
  for (final n in (p['numbers'] as List).cast<Map<String, dynamic>>()) {
    n['results'] = [(n['results'] as List).last];
  }
  return p.cast<String, Object>();
}

void main() {
  group('Pep: four doors, same places, each with its own picture', () {
    for (final g in ['school', 'academy', 'standout', 'better']) {
      testWidgets('$g, returning', (tester) async {
        final s = await _pump(tester, const PepScreen(), goal: g);
        // Same order as before: My plan, My focus / Video feedback, Progress.
        final at = {for (final t in ['My plan', 'My focus', 'Video feedback', 'Progress']) t: tester.getTopLeft(find.text(t))};
        expect(at['My plan']!.dy, at['My focus']!.dy);
        expect(at['My plan']!.dx, lessThan(at['My focus']!.dx));
        expect(at['Video feedback']!.dy, greaterThan(at['My plan']!.dy));
        expect(at['Video feedback']!.dx, lessThan(at['Progress']!.dx));
        // Pictures from real data.
        expect(find.byType(WeekStripArt), findsOneWidget);
        expect(find.byType(SkillArt), findsOneWidget);
        expect(find.byType(ThumbArt), findsOneWidget);
        expect(find.text('Review ready'), findsOneWidget);
        expect(find.byType(SparkArt), findsOneWidget); // the sprint has five results
        // The next step is a compact photo card, not Home's big hero.
        expect(find.byType(PhotoActivityCard), findsOneWidget);
        expect(find.byType(TodayHero), findsNothing);
        await _done(tester, s);
      });

      testWidgets('$g, fresh: nothing invented', (tester) async {
        final s = await _pump(tester, const PepScreen(), goal: g, fresh: true);
        expect(find.byType(ThumbArt), findsNothing); // no video, no thumbnail
        expect(find.byType(SparkArt), findsNothing); // nothing measured, no line
        expect(find.byType(PepArt), findsOneWidget); // Pep asking for a video instead
        expect(find.text('Nothing measured yet'), findsOneWidget);
        await _done(tester, s);
      });
    }

    testWidgets('one result is a baseline: no line drawn', (tester) async {
      final s = await _pump(tester, const PepScreen(), goal: 'school', extra: {'/v1/progress': _baselinesOnly()});
      expect(find.byType(SparkArt), findsNothing);
      expect(find.textContaining('baseline set'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets("Pep is excited when he has a review waiting", (tester) async {
      final s = await _pump(tester, const PepScreen(), goal: 'school');
      expect(find.byWidgetPredicate((w) => w is PepFace && w.size == 58 && w.mood == PepMood.excited), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('Video feedback is in Pep\'s violet', (tester) async {
      final s = await _pump(tester, const PepScreen(), goal: 'academy');
      final tile = tester.widget<VisualTile>(find.ancestor(of: find.text('Video feedback'), matching: find.byType(VisualTile)));
      expect(tile.aura, Aura.pep);
      await _done(tester, s);
    });
  });

  group('Home: supporting cards in the look their content earns', () {
    testWidgets('academy, returning: session as a photo card, focus and progress as pictures', (tester) async {
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'academy');
      expect(find.byType(PhotoActivityCard), findsWidgets);
      expect(find.byType(SkillArt), findsOneWidget);
      expect(find.byType(SparkArt), findsOneWidget);
      // The old one-line "Focus: …" row is now a tile.
      expect(find.textContaining('Focus: '), findsNothing);
      await _done(tester, s);
    });

    testWidgets('school, returning: the trial countdown keeps its big card', (tester) async {
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'school');
      expect(find.byType(CountdownCard), findsOneWidget);
      expect(find.byType(PhotoActivityCard), findsWidgets);
      await _done(tester, s);
    });

    testWidgets('fresh accounts: no thumbnails or lines on Home', (tester) async {
      for (final g in ['fun', 'school', 'academy', 'standout', 'better', 'looking']) {
        final s = await _pump(tester, const Shell(initialTab: 0), goal: g, fresh: true);
        expect(find.byType(ThumbArt), findsNothing, reason: g);
        expect(find.byType(SparkArt), findsNothing, reason: g);
        await _done(tester, s);
      }
    });
  });
}
