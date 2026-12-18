import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracka/screens/home_screen.dart' show TodayHero;
import 'package:tracka/screens/pep_screen.dart';
import 'package:tracka/screens/pitchside_screen.dart' show PitchsideScreen;
import 'package:tracka/screens/shell.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/pep.dart';
import 'package:tracka/widgets/reels_row.dart';
import 'package:tracka/widgets/home_parts.dart' show MiniTile;
import 'package:tracka/widgets/tour.dart' show TourKeys;
import 'package:tracka/widgets/ds.dart' show AuraCard;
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
  group('Pep: four Glow doors, same places', () {
    for (final g in ['school', 'academy', 'standout', 'better']) {
      testWidgets('$g, returning', (tester) async {
        final s = await _pump(tester, const PepScreen(), goal: g);
        // Same order as before: My plan, My focus / Video feedback, Progress.
        final at = {for (final t in ['My plan', 'My focus', 'Feedback', 'Progress']) t: tester.getTopLeft(find.text(t))};
        expect(at['My plan']!.dy, at['My focus']!.dy);
        expect(at['My plan']!.dx, lessThan(at['My focus']!.dx));
        expect(at['Feedback']!.dy, greaterThan(at['My plan']!.dy));
        expect(at['Feedback']!.dx, lessThan(at['Progress']!.dx));
        // Colour by job; the review waiting shows as the badge on the edge.
        VisualTile door(String t) => tester.widget<VisualTile>(find.ancestor(of: find.text(t), matching: find.byType(VisualTile)));
        expect(door('My plan').colour, VisualTile.plan);
        expect(door('My focus').colour, VisualTile.focus);
        expect(door('Feedback').colour, VisualTile.feedback);
        expect(door('Feedback').status, TileStatus.fresh);
        expect(door('Progress').colour, VisualTile.progress);
        // Owner, after round 13: the top card is the compact aura card for
        // every goal (Steady's focus a little taller, with the focus photo).
        // Never Home's hero, and no photo card here any more.
        expect(find.byType(AuraCard), findsWidgets);
        expect(find.byType(PhotoActivityCard), findsNothing);
        if (g == 'better') {
          expect(find.byWidgetPredicate((w) => w is AuraCard && w.roomy && w.image == Modules.focusPhoto), findsOneWidget);
        }
        expect(find.byType(TodayHero), findsNothing);
        await _done(tester, s);
      });

      testWidgets('$g, fresh: nothing invented', (tester) async {
        final s = await _pump(tester, const PepScreen(), goal: g, fresh: true);
        final fb = tester.widget<VisualTile>(find.ancestor(of: find.text('Feedback'), matching: find.byType(VisualTile)));
        expect(fb.pep, PepMood.asking); // Pep asking for a video, no thumbnail
        expect(fb.status, TileStatus.empty);
        // Nothing measured: Progress shows the grey dot, no words.
        expect(tester.widget<VisualTile>(find.ancestor(of: find.text('Progress'), matching: find.byType(VisualTile))).status, TileStatus.empty);
        await _done(tester, s);
      });
    }

    testWidgets('one result is a baseline, said in words', (tester) async {
      final s = await _pump(tester, const PepScreen(), goal: 'school', extra: {'/v1/progress': _baselinesOnly()});
      expect(find.text('BASELINE'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('Pep is excited when he has a review waiting', (tester) async {
      final s = await _pump(tester, const PepScreen(), goal: 'school');
      expect(find.byWidgetPredicate((w) => w is PepFace && w.size == 58 && w.mood == PepMood.excited), findsOneWidget);
      await _done(tester, s);
    });
  });

  group('Home: supporting cards in the look their content earns', () {
    testWidgets('academy, returning: today\'s session on top (not repeated), focus and progress as tiles', (tester) async {
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'academy');
      // Stage 7g: today's session is the priority, so it's the top card and
      // isn't repeated in Your game.
      expect(find.byType(TodayHero), findsOneWidget);
      // Round 7: Your game's small tiles (further down: scroll to them).
      await tester.scrollUntilVisible(find.byKey(TourKeys.progress), 300, scrollable: find.byType(Scrollable).first);
      expect(find.bySemanticsLabel(RegExp(r'^Focus\.')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Progress\.')), findsOneWidget);
      expect(find.byType(MiniTile), findsAtLeastNWidgets(2));
      // The old one-line "Focus: …" row is now a card.
      expect(find.textContaining('Focus: '), findsNothing);
      await _done(tester, s);
    });

    testWidgets('school, returning: the trial countdown keeps its big card', (tester) async {
      // Stage 7g: a trial in the next two days is a rung of the ladder (above
      // today's session and a new review), so it leads with its big card.
      final p = jsonDecode(jsonEncode(fixtures['/v1/progress'])) as Map<String, dynamic>;
      final soon = DateTime.now().add(const Duration(days: 1));
      (p['countdown'] as Map<String, dynamic>)['date'] = soon.toIso8601String().substring(0, 10);
      (p['countdown'] as Map<String, dynamic>)['daysLeft'] = 1;
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'school', extra: {'/v1/progress': p.cast<String, Object>()});
      expect(find.byType(TrialCard), findsOneWidget);
      expect(find.byType(PhotoActivityCard), findsWidgets);
      await _done(tester, s);
    });
  });

  group('Round 2: plain cards, short tiles, videos first', () {
    testWidgets('Home tiles are the short kind, plain dark cards', (tester) async {
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'academy');
      // Round 7: Your game is small tiles.
      await tester.scrollUntilVisible(find.byKey(TourKeys.progress), 300, scrollable: find.byType(Scrollable).first);
      expect(find.byType(MiniTile), findsWidgets);
      await _done(tester, s);
    });

    testWidgets('a wide tile shows a real status as its tag', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: trackaTheme(),
        home: Scaffold(
          body: VisualTile(wide: true, title: 'Your focus', sub: 'First touch', icon: 'target', colour: VisualTile.focus, tag: 'Growing', onTap: () {}),
        ),
      ));
      expect(find.text('Growing'), findsOneWidget);
      expect(find.text('First touch'), findsOneWidget);
    });

    testWidgets('Pitchside: the Watch row of real videos comes first', (tester) async {
      final s = await _pump(tester, const PitchsideScreen(), goal: 'fun');
      expect(find.byType(ReelsRow), findsOneWidget);
      expect(find.byType(ReelCard), findsWidgets);
      expect(find.text('Watch others play'), findsNothing); // the old hero
      final row = tester.getTopLeft(find.byType(ReelsRow)).dy;
      expect(row, lessThan(tester.getTopLeft(find.text('Games near you')).dy));
      await _done(tester, s);
    });

    testWidgets('every video card has a working "More" button', (tester) async {
      final s = await _pump(tester, const PitchsideScreen(), goal: 'fun');
      await tester.tap(find.bySemanticsLabel('More').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Report this video'), findsWidgets);
      await _done(tester, s);
    });

    testWidgets('Explore, day one: Pitchside is a row on the page', (tester) async {
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'looking', fresh: true);
      expect(find.text('On Pitchside'), findsOneWidget);
      expect(find.byType(ReelCard), findsWidgets);
      await _done(tester, s);
    });

    testWidgets('Customise is kept on the phone when the server drops it', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final s = await _pump(tester, const SizedBox(), goal: 'fun');
      // The fake server, like the live one today, answers without homeLayouts.
      await tester.runAsync(() => s.saveSettings({
            'homeLayouts': {
              'fun': {'order': <String>[], 'hidden': ['nearby']},
            },
          }));
      expect(s.settings.homeLayouts, isEmpty);
      expect(s.homeLayouts['fun']?['hidden'], ['nearby']);
      final kept = (await tester.runAsync(SharedPreferences.getInstance))!.getString('homeLayouts');
      expect(kept, contains('nearby'));
      await _done(tester, s);
    });
  });
}
