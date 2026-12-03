import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tracka/screens/home_screen.dart';
import 'package:tracka/screens/onboarding_screen.dart';
import 'package:tracka/screens/shell.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/scout_road.dart';

import 'screens_test.dart' show fixtures, meWith, readyState;

/// Stage 2 (UX spec v1.1 §4, §6): goal-first onboarding and the adaptive
/// Home, for all six goals, day one and returning, with guardian limits.

Future<AppState> _pump(WidgetTester tester, Widget home, {bool dayOne = false, String? goal, Map<String, Object> extra = const {}}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final s = (await tester.runAsync(() => readyState(dayOne: dayOne, goal: goal, extra: extra)))!;
  await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
    value: s,
    child: MaterialApp(theme: trackaTheme(), home: home),
  ));
  await _settle(tester);
  return s;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Map<String, Object> _copy(String path, void Function(Map<String, dynamic>) edit) {
  final m = jsonDecode(jsonEncode(fixtures[path])) as Map<String, dynamic>;
  edit(m);
  return m.cast<String, Object>();
}

void main() {
  group('Home: one next action per goal', () {
    // (goal, day one?, what the big card shows)
    final cases = <(String, bool, Finder Function())>[
      ('fun', false, () => find.text('GAME NEAR YOU')),
      ('fun', true, () => find.text('GAME NEAR YOU')),
      ('school', false, () => find.byType(CountdownCard)),
      ('school', true, () => find.byType(TodayHero)),
      ('academy', false, () => find.byType(ScoutRoad)),
      ('academy', true, () => find.byType(ScoutRoad)),
      ('standout', false, () => find.byType(TodayHero)),
      ('standout', true, () => find.byType(TodayHero)),
      ('better', false, () => find.text("THIS WEEK'S FOCUS")),
      ('better', true, () => find.byType(TodayHero)),
      ('looking', false, () => find.text('Saved')),
      ('looking', true, () => find.text('WORTH A WATCH')),
    ];
    for (final (goal, dayOne, expected) in cases) {
      testWidgets('$goal, ${dayOne ? 'day one' : 'returning'}', (tester) async {
        final s = await _pump(tester, const Shell(initialTab: 0), goal: goal, dayOne: dayOne);
        expect(expected(), findsWidgets);
        // Fewer things: no day-one checklist, and the old full sections are gone.
        expect(find.text('Start here'), findsNothing);
        expect(find.text('Your numbers'), findsNothing);
        if (goal == 'fun' || goal == 'looking') {
          // No plan by default for Casual, none at all for Explore.
          expect(find.byType(TodayHero), findsNothing);
          expect(find.byType(WeekCard), findsNothing);
        }
        if (goal != 'academy') expect(find.byType(ScoutRoad), findsNothing);
        await tester.pumpWidget(const SizedBox());
        s.dispose();
      });
    }

    testWidgets('a goal never invents a trial: the countdown is only the date the player set', (tester) async {
      final noDate = _copy('/v1/progress', (m) => m.remove('countdown'));
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'school', extra: {'/v1/progress': noDate});
      expect(find.byType(CountdownCard), findsNothing);
      expect(find.byType(TodayHero), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets("under 18 without the guardian's games yes: no games offered", (tester) async {
      final noGames = _copy('/v1/games', (m) => m['canJoin'] = false);
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'fun', extra: {'/v1/games': noGames});
      expect(find.text('GAME NEAR YOU'), findsNothing);
      expect(find.text('Near you'), findsNothing);
      expect(find.text('Challenges'), findsWidgets); // the next useful thing instead
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets("a card you took off this goal's Home stays off", (tester) async {
      final me = meWith(goal: 'fun', top: {
        'settings': {
          'mainColour': 'volt',
          'homeLayouts': {
            'fun': {'order': <String>[], 'hidden': ['nearby', 'game']},
          },
        },
      });
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'fun', extra: {'/v1/me': me});
      expect(find.text('GAME NEAR YOU'), findsNothing);
      expect(find.text('Near you'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Customise lists only the cards this goal can show', (tester) async {
      final s = await _pump(tester, const CustomiseHomeScreen(), goal: 'fun');
      expect(find.text('Next profile step'), findsNothing); // Pathway only
      expect(find.text('Near you'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  });

  group('landing', () {
    testWidgets('Explorers land on Pitchside', (tester) async {
      final s = await _pump(tester, const Shell(), goal: 'looking');
      expect(tester.state<ShellState>(find.byType(Shell)).index, 1);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    for (final g in ['fun', 'school', 'academy', 'standout', 'better']) {
      testWidgets('$g lands on Home', (tester) async {
        final s = await _pump(tester, const Shell(), goal: g);
        expect(tester.state<ShellState>(find.byType(Shell)).index, 0);
        await tester.pumpWidget(const SizedBox());
        s.dispose();
      });
    }
  });

  group('onboarding asks only what the goal needs', () {
    // goal → the page after "Your goal" (eyebrow), or the All set button.
    final next = {
      'fun': 'HOW YOU PLAY',
      'school': 'YOUR JOURNEY',
      'academy': 'YOUR JOURNEY',
      'standout': 'YOUR JOURNEY',
      'better': 'YOUR JOURNEY',
      'looking': null,
    };
    for (final MapEntry(key: g, value: eyebrow) in next.entries) {
      testWidgets(g, (tester) async {
        final s = await _pump(tester, OnboardingScreen(start: 'goal', goal: g));
        expect(find.text('YOUR GOAL'), findsOneWidget);
        await tester.tap(find.text('Continue'));
        await _settle(tester);
        if (eyebrow != null) {
          expect(find.text(eyebrow), findsOneWidget);
        } else {
          // Explorer: straight to All set, one way in.
          expect(find.text('Start exploring'), findsOneWidget);
          expect(find.text('Show me around first'), findsNothing);
        }
        await tester.pumpWidget(const SizedBox());
        s.dispose();
      });
    }

    testWidgets('player profile can be skipped (nothing required)', (tester) async {
      final s = await _pump(tester, const OnboardingScreen(start: 'profile', goal: 'better'));
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      expect(find.text('SCHEDULE'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('under-18 sign-up paused: a clear stop, no way past', (tester) async {
      final me = meWith(top: {'under18Signup': false});
      final s = await _pump(tester, const OnboardingScreen(start: 'personal'), extra: {'/v1/me': me});
      final stop = find.textContaining("isn't open to players under 18");
      await tester.scrollUntilVisible(stop, 300, scrollable: find.byType(Scrollable).first);
      expect(stop, findsOneWidget);
      expect(find.text('They have already said yes'), findsNothing);
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      expect(find.text('PERSONAL DETAILS'), findsOneWidget); // still here
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  });
}
