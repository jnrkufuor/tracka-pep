import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracka/widgets/pep_parts.dart' show PlanCalendar, ResultsChart;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tracka/screens/home_screen.dart' show TodayHero;
import 'package:tracka/screens/pep_destinations.dart';
import 'package:tracka/screens/pep_screen.dart';
import 'package:tracka/screens/profile_screen.dart';
import 'package:tracka/screens/review_screens.dart';
import 'package:tracka/screens/shell.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/ds.dart' show BandPill;
import 'package:tracka/widgets/visual_cards.dart' show TileStatus, VisualTile;

import 'screens_test.dart' show fixtures, meWith, readyState;

/// Stage 3 (UX spec v1.1 §7): Pep's overview and four destinations, per goal,
/// fresh and returning, with no bands or comparisons anywhere (D3).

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

Map<String, Object> _copy(String path, void Function(Map<String, dynamic>) edit) {
  final m = jsonDecode(jsonEncode(fixtures[path])) as Map<String, dynamic>;
  edit(m);
  return m.cast<String, Object>();
}

/// Band words and comparisons that must never be on screen (D3, A28).
void _noBands() {
  for (final w in ['Below average', 'Above average', 'Compared with', 'Getting there', 'Work on', 'Growing fast']) {
    expect(find.textContaining(w), findsNothing, reason: w);
  }
  expect(find.byType(BandPill), findsNothing);
}

const _tiles = ['My plan', 'My focus', 'Feedback', 'Progress'];

/// Scroll the page until [f] is built (lists build lazily).
Future<void> _see(WidgetTester tester, Finder f) => tester.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);

void main() {
  group('Pep overview per goal', () {
    for (final fresh in [true, false]) {
      final when = fresh ? 'fresh' : 'returning';
      for (final g in ['school', 'academy', 'standout', 'better']) {
        testWidgets('$g, $when: the four destinations, nothing from Home repeated', (tester) async {
          final s = await _pump(tester, const PepScreen(), goal: g, fresh: fresh);
          for (final t in _tiles) {
            expect(find.text(t), findsOneWidget, reason: t);
          }
          // Profile preparation is Pathway's alone (spec §7).
          expect(find.textContaining('Profile preparation'), g == 'academy' ? findsWidgets : findsNothing);
          // Home already shows today's hero card and the numbers: not again here.
          expect(find.byType(TodayHero), findsNothing);
          expect(find.byType(NumberRow), findsNothing);
          await _see(tester, find.text('Health and recovery'));
          expect(find.text('Health and recovery'), findsOneWidget);
          _noBands();
          await _done(tester, s);
        });
      }

      testWidgets('Casual, $when: light, no plan unless asked', (tester) async {
        final s = await _pump(tester, const PepScreen(), goal: 'fun', fresh: fresh);
        expect(find.text('My plan'), findsNothing);
        expect(find.text('My focus'), findsNothing);
        expect(find.text('Turn on a plan', skipOffstage: false), findsOneWidget);
        expect(find.text('Get a video looked at'), findsOneWidget);
        // Further down since feedback and results became picture tiles.
        await _see(tester, find.text('Health and recovery'));
        expect(find.text('Health and recovery'), findsOneWidget);
        _noBands();
        await _done(tester, s);
      });

      testWidgets('Explore, $when: Meet Pep, one-off feedback, no grids', (tester) async {
        final s = await _pump(tester, const PepScreen(), goal: 'looking', fresh: fresh);
        expect(find.text('Ask Pep about a video'), findsOneWidget);
        expect(find.text('Choose a goal'), findsOneWidget);
        for (final t in ['My plan', 'My focus', 'Progress']) {
          expect(find.text(t), findsNothing, reason: t);
        }
        _noBands();
        await _done(tester, s);
      });
    }

    testWidgets('Casual who turned the plan on gets the four destinations', (tester) async {
      final w = _copy('/v1/week', (m) => m['sessionsPerWeek'] = 1);
      final s = await _pump(tester, const PepScreen(), goal: 'fun', extra: {'/v1/week': w});
      for (final t in _tiles) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text('Turn on a plan'), findsNothing);
      await _done(tester, s);
    });

    testWidgets("Push: the team's next session is the next step", (tester) async {
      final s = await _pump(tester, const PepScreen(), goal: 'standout');
      expect(find.textContaining('Team training'), findsWidgets);
      await _done(tester, s);
    });

    testWidgets('Trial-ready: the trial date is easy to find', (tester) async {
      final noDate = _copy('/v1/progress', (m) => m.remove('countdown'));
      final s = await _pump(tester, const PepScreen(), goal: 'school', extra: {'/v1/progress': noDate});
      expect(find.text('Add your trial date'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('in pain: rest first, before anything else', (tester) async {
      final s = await _pump(tester, const PepScreen(), goal: 'standout', extra: {'/v1/health': {'status': 'pain'}});
      expect(find.textContaining('Rest first'), findsOneWidget);
      expect(find.textContaining('Next:'), findsNothing); // no training suggested
      // My plan shows the grey dot while resting.
      expect(tester.widget<VisualTile>(find.ancestor(of: find.text('My plan'), matching: find.byType(VisualTile))).status, TileStatus.empty);
      await _done(tester, s);
    });
  });

  testWidgets('the four doors keep their places for every development goal', (tester) async {
    for (final g in ['school', 'academy', 'standout', 'better']) {
      final s = await _pump(tester, const PepScreen(), goal: g);
      final at = [for (final t in _tiles) tester.getTopLeft(find.text(t))];
      expect(at[0].dy, at[1].dy, reason: g); // plan and focus side by side
      expect(at[0].dx < at[1].dx, isTrue, reason: g);
      expect(at[2].dy, at[3].dy, reason: g); // feedback and progress below
      expect(at[2].dy > at[0].dy && at[2].dx < at[3].dx, isTrue, reason: g);
      await _done(tester, s);
    }
  });

  group('pain pauses training everywhere', () {
    for (final g in ['standout', 'better', 'fun']) {
      testWidgets('Home, $g: rest first, nothing to train or play leads', (tester) async {
        final s = await _pump(tester, const Shell(initialTab: 0), goal: g, extra: {'/v1/health': {'status': 'pain'}});
        expect(find.textContaining('Rest first'), findsOneWidget);
        expect(find.text('TEAM TRAINING'), findsNothing);
        expect(find.text("THIS WEEK'S FOCUS"), findsNothing);
        expect(find.text('GAME NEAR YOU'), findsNothing);
        await _done(tester, s);
      });
    }

    testWidgets('My plan: sessions paused, the week (with team days) still shown', (tester) async {
      final s = await _pump(tester, const MyPlanScreen(), goal: 'standout', extra: {'/v1/health': {'status': 'pain'}});
      expect(find.textContaining('paused'), findsWidgets);
      // Stage 7g: the week calendar stays, with team days; no session card.
      expect(find.byType(PlanCalendar), findsOneWidget);
      expect(find.text('Start'), findsNothing);
      await _done(tester, s);
    });
  });

  group('the four destinations', () {
    testWidgets('My plan: the week, then the next session and the schedule', (tester) async {
      final s = await _pump(tester, const MyPlanScreen(), goal: 'standout');
      expect(find.text('My plan'), findsOneWidget);
      // Stage 7g: a week you can tap, then the day, then small chips.
      expect(find.byType(PlanCalendar), findsOneWidget);
      await _see(tester, find.text('Full schedule'));
      expect(find.text('Full schedule'), findsOneWidget);
      expect(find.text('Sessions'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('My plan, Casual without a plan: an honest empty state', (tester) async {
      final s = await _pump(tester, const MyPlanScreen(), goal: 'fun', fresh: true);
      // Stage 7g: your football only, and an offer (never forced).
      expect(find.byType(PlanCalendar), findsOneWidget);
      await _see(tester, find.text('Want sessions between your games?'));
      expect(find.text('Want sessions between your games?'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('My focus: priorities and why; bests live in Me and Progress', (tester) async {
      final s = await _pump(tester, const FocusScreen(), goal: 'school');
      expect(find.text('My focus'), findsOneWidget);
      expect(find.text('Your best so far'), findsNothing);
      _noBands();
      await _done(tester, s);
    });

    testWidgets('My focus, Steady: the test is optional', (tester) async {
      final s = await _pump(tester, const FocusScreen(), goal: 'better');
      // Round 11: the section label is in small caps (OPTIONAL TEST).
      final optional = find.textContaining('Optional test');
      await _see(tester, optional);
      expect(optional, findsWidgets);
      await _done(tester, s);
    });

    testWidgets('My focus, fresh: a real starting focus from onboarding, and a related test', (tester) async {
      final s = await _pump(tester, const FocusScreen(), goal: 'school', fresh: true);
      expect(find.text('Passing forward'), findsOneWidget);
      // Stage 7g: said plainly that it's a starting point, not something
      // Pep saw; the related test is a small optional chip.
      expect(find.textContaining('Starter focus'), findsOneWidget);
      await _see(tester, find.textContaining('Optional test'));
      expect(find.textContaining('Optional test'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('Video feedback: newest review, a related tip, then the history', (tester) async {
      final s = await _pump(tester, const ReviewsScreen(), goal: 'academy');
      // Stage 7g: the latest review's footage first, then Pep's line.
      expect(find.text('Video feedback'), findsOneWidget);
      expect(find.textContaining('LATEST'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('Progress: tests and match videos are separate, each labelled', (tester) async {
      final s = await _pump(tester, const NumbersScreen(), goal: 'school');
      // Stage 7g: tests and videos in their own sections, each labelled.
      expect(find.textContaining(RegExp('pep test', caseSensitive: false)), findsWidgets);
      await _see(tester, find.text('From your videos'));
      expect(find.text('From your videos'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('Progress: one result is a baseline, not a trend', (tester) async {
      final one = _copy('/v1/progress', (m) {
        final n = (m['numbers'] as List).first as Map<String, dynamic>;
        n['results'] = [(n['results'] as List).first];
        m['numbers'] = [n];
      });
      final s = await _pump(tester, const NumbersScreen(), goal: 'school', extra: {'/v1/progress': one});
      expect(find.text('Progress'), findsOneWidget);
      // A starting point, never a change (Stage 7g).
      expect(find.textContaining(RegExp('starting point', caseSensitive: false)), findsWidgets);
      expect(find.byType(ResultsChart), findsNothing);
      await _done(tester, s);
    });

    testWidgets('Progress, fresh: nothing measured, nothing invented', (tester) async {
      final s = await _pump(tester, const NumbersScreen(), goal: 'better', fresh: true);
      // Stage 7g: no empty dashboard, one way to get a starting point.
      expect(find.textContaining(RegExp('your starting point', caseSensitive: false)), findsOneWidget);
      expect(find.byType(ResultsChart), findsNothing);
      await _done(tester, s);
    });
  });

  testWidgets('Me: skills show measurements, never bands or comparisons', (tester) async {
    final me = meWith(goal: 'academy');
    final s = await _pump(tester, const ProfileScreen(), goal: 'academy', extra: {'/v1/me': me});
    await _see(tester, find.text('4.2/MIN'));
    expect(find.text('4.2/MIN'), findsWidgets);
    _noBands();
    await _done(tester, s);
  });
}
