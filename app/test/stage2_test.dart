import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tracka/screens/home_screen.dart';
import 'package:tracka/widgets/visual_cards.dart' show TrialCard;
import 'package:tracka/screens/onboarding_screen.dart';
import 'package:tracka/screens/pitchside_screen.dart' show ChallengeAura;
import 'package:tracka/screens/shell.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/scout_road.dart';

import 'screens_test.dart' show fixtures, meWith, readyState, sentRequests, noReviews;

/// Stage 2 (UX spec v1.1 §4, §6): goal-first onboarding and the adaptive
/// Home, for all six goals, day one and returning, with guardian limits.

Future<AppState> _pump(WidgetTester tester, Widget home, {bool dayOne = false, bool fresh = false, String? goal, Map<String, Object> extra = const {}}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final s = (await tester.runAsync(() => readyState(dayOne: dayOne, fresh: fresh, goal: goal, extra: extra)))!;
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
      // Stage 7g: the returning fixtures have a review nobody has opened, and
      // a new review is a rung of the priority ladder for every goal.
      ('fun', false, () => find.textContaining(RegExp('review ready', caseSensitive: false))),
      ('fun', true, () => find.text('GAME NEAR YOU')),
      // Today's Pep session outranks a new review (the ladder).
      ('school', false, () => find.byType(TodayHero)),
      ('school', true, () => find.byType(TodayHero)),
      ('academy', false, () => find.byType(TodayHero)),
      // Today's Pep session outranks profile preparation (the ladder).
      ('academy', true, () => find.byType(TodayHero)),
      ('standout', false, () => find.text('TEAM TRAINING')),
      ('standout', true, () => find.byType(TodayHero)),
      // Steady: the focus card carries today's session.
      ('better', false, () => find.textContaining("THIS WEEK'S FOCUS")),
      // A new Steady account already has a starter focus (Stage 3 refinement 1).
      ('better', true, () => find.textContaining("THIS WEEK'S FOCUS")),
      // Stage 7f: Explore opens on Pitchside (no top card).
      ('looking', false, () => find.text('On Pitchside')),
      ('looking', true, () => find.text('On Pitchside')),
    ];
    for (final (goal, dayOne, expected) in cases) {
      testWidgets('$goal, ${dayOne ? 'day one' : 'returning'}', (tester) async {
        // Day one is a genuinely new account (nothing inherited).
        final s = await _pump(tester, const Shell(initialTab: 0), goal: goal, dayOne: dayOne, fresh: dayOne);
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
        // Stage 7d: the goal sets order, not access. Explorers can still
        // meet Pep and see feedback; they just never get a plan (above).
        // Never the old "scout-ready" promise or a compulsory photo or height.
        expect(find.textContaining('scout-ready'), findsNothing);
        expect(find.textContaining('Photo, height'), findsNothing);
        // "More" only when the player switched extra cards on (none here).
        expect(find.text('More'), findsNothing);
        expect(find.byType(Scrollable), findsWidgets);
        await tester.pumpWidget(const SizedBox());
        s.dispose();
      });
    }

    testWidgets('a goal never invents a trial: the countdown is only the date the player set', (tester) async {
      final noDate = _copy('/v1/progress', (m) => m.remove('countdown'));
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'school', extra: {'/v1/progress': noDate});
      expect(find.byType(TrialCard), findsNothing);
      expect(find.byType(TodayHero), findsOneWidget);
      // ...but adding one is easy to find.
      expect(find.text('Add your trial date'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets("under 18 without the guardian's games yes: no games offered", (tester) async {
      final noGames = _copy('/v1/games', (m) => m['canJoin'] = false);
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'fun', extra: {'/v1/games': noGames, ...noReviews});
      expect(find.text('GAME NEAR YOU'), findsNothing);
      expect(find.text('Games near you'), findsNothing);
      expect(find.byType(ChallengeAura), findsWidgets); // the challenge leads instead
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
      expect(find.text('Games near you'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Customise lists only the cards this goal can show', (tester) async {
      final s = await _pump(tester, const CustomiseHomeScreen(), goal: 'fun');
      expect(find.text('Your academy pathway'), findsNothing); // Pathway only
      expect(find.text('Games near you'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('a card switched on in Customise shows under "More"', (tester) async {
      final me = meWith(goal: 'school', top: {
        'settings': {
          'mainColour': 'volt',
          'homeLayouts': {
            'school': {'order': ['videos'], 'hidden': <String>[]},
          },
        },
      });
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'school', extra: {'/v1/me': me});
      // Round 7: a small tile in Your game.
      await tester.scrollUntilVisible(find.bySemanticsLabel(RegExp(r'^Videos\.')), 300, scrollable: find.byType(Scrollable).first);
      expect(find.bySemanticsLabel(RegExp(r'^Videos\.')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });

    testWidgets('Casual who asked for a plan gets sessions', (tester) async {
      final w = _copy('/v1/week', (m) => m['sessionsPerWeek'] = 1);
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'fun', extra: {'/v1/week': w});
      await tester.scrollUntilVisible(find.text('Scanning rondo and turns'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Scanning rondo and turns'), findsOneWidget);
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

    // Refinement 7: every goal, start to finish, on a genuinely new account.
    for (final g in ['fun', 'school', 'academy', 'standout', 'better', 'looking']) {
      testWidgets('fresh account, $g: through to All set, nothing assumed', (tester) async {
        final s = await _pump(tester, OnboardingScreen(start: 'goal', goal: g), goal: g, fresh: true);
        sentRequests.clear();
        for (var i = 0; i < 8; i++) {
          if (find.textContaining('All set,').evaluate().isNotEmpty) break;
          if (find.text('YOUR JOURNEY').evaluate().isNotEmpty) {
            await tester.tap(find.text('Amateur league'));
            await tester.pump();
          }
          // "Meet Pep" moves on with "Let's go"; every other page with Continue.
          final cont = find.text('Continue');
          await tester.tap(cont.evaluate().isNotEmpty ? cont.last : find.text("Let's go").last);
          await _settle(tester);
        }
        final onScreen = [for (final t in tester.widgetList<Text>(find.byType(Text))) t.data].whereType<String>().take(12).join(' | ');
        expect(find.textContaining('All set,'), findsOneWidget, reason: onScreen);
        expect(find.text(g == 'looking' ? 'Start exploring' : "Let's go"), findsOneWidget);
        // All set never shows a club, position or level that wasn't given.
        expect(find.textContaining('Local club'), findsNothing);
        expect(find.textContaining('CM'), findsNothing);
        if (g == 'looking') {
          expect(find.text('Just looking, no football needed'), findsOneWidget);
          expect(find.textContaining('U2'), findsNothing); // no age group either
        }
        // What was saved: Explorers and Casual players get no level, club or
        // positions; no one gets sessions they didn't ask for.
        final saved = [
          for (final (m, p, b) in sentRequests)
            if (m == 'PATCH' && p == '/v1/me') jsonDecode(b) as Map<String, dynamic>,
        ];
        expect(saved, isNotEmpty);
        for (final body in saved) {
          if (g == 'looking' || g == 'fun') {
            expect(body.containsKey('level'), isFalse, reason: '$g level');
            expect(body.containsKey('club'), isFalse, reason: '$g club');
            expect(body.containsKey('positions'), isFalse, reason: '$g positions');
            expect((body['settings'] as Map?)?['sessionsPerWeek'], isNull, reason: '$g sessions');
          }
        }
        // No game days, team days or match days are invented for a new account.
        expect([for (final (m, p, _) in sentRequests) if (m == 'POST' && p == '/v1/events') p], isEmpty, reason: '$g events');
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
      expect(stop, findsOneWidget); // still on the personal page
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  });
}
