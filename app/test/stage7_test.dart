import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tracka/api/models.dart';
import 'package:tracka/screens/onboarding_screen.dart';
import 'package:tracka/screens/pep_destinations.dart' show MyPlanScreen, planIsOn;
import 'package:tracka/screens/profile_screen.dart';
import 'package:tracka/screens/shell.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/state/goal_config.dart';
import 'package:tracka/state/relevance.dart';
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/board.dart' show BCta;
import 'package:tracka/widgets/goal_switch.dart';
import 'package:tracka/widgets/scout_road.dart';

import 'screens_test.dart' show fixtures, meWith, noReviews, quietWeek, readyState, sentRequests;

/// Stage 7, launch scope: three launch journeys and Explore, offered from a
/// list the server sends. The six goals before them keep working for the
/// accounts that have them, and come back by adding them to the list.

Map<String, Object> _meta(List<String>? offered) {
  final m = jsonDecode(jsonEncode(fixtures['/v1/meta'])) as Map<String, dynamic>;
  if (offered != null) m['offeredGoals'] = offered;
  return m.cast<String, Object>();
}

final _launch = _meta(['discover', 'improve', 'play', 'looking']);

Map<String, Object> _me(String goal, {Map<String, Object> settings = const {}, Map<String, Object?> profile = const {}, Map<String, Object?> top = const {}}) {
  final me = jsonDecode(jsonEncode(meWith(goal: goal, profile: profile, top: top))) as Map<String, dynamic>;
  (me['settings'] as Map<String, dynamic>).addAll(settings);
  return me.cast<String, Object>();
}

Future<AppState> _pump(WidgetTester tester, Widget home, {String? goal, bool fresh = false, Map<String, Object> extra = const {}}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final s = (await tester.runAsync(() => readyState(goal: goal, fresh: fresh, dayOne: fresh, extra: {'/v1/meta': _launch, ...extra})))!;
  await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(value: s, child: MaterialApp(theme: trackaTheme(), home: home)));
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

void main() {
  group('the offered list (launch configuration)', () {
    test('a Stage 6 server sends no list: the six goals, as before', () {
      expect(offeredGoals(null), legacyGoals);
    });

    test('any list works, unknown ids dropped, empty falls back', () {
      expect(offeredGoals(['discover', 'academy', 'scout']), ['discover', 'academy']);
      expect(offeredGoals(['nonsense']), legacyGoals);
      expect(offeredGoals(['improve']), ['improve']);
    });

    test('Meta reads the list, and its absence', () {
      expect(Meta.fromJson(_launch).offeredGoals, ['discover', 'improve', 'play', 'looking']);
      expect(Meta.fromJson(fixtures['/v1/meta']! as Map<String, dynamic>).offeredGoals, isNull);
    });

    test('every goal keeps a configuration, offered or not', () {
      for (final g in [...legacyGoals, 'discover', 'improve', 'play']) {
        expect(goalConfig(g), isNotNull, reason: g);
      }
    });
  });

  group('launch goals reuse existing behaviour', () {
    test('Improve: plan on by default; Steady, Push or Trial-ready from how you play', () {
      expect(goalConfig('improve')!.plan, PlanActivation.byDefault);
      expect(goalConfig('improve')!.behaviour, 'better');
      expect(goalConfig('improve', playsWith: 'friends')!.behaviour, 'better');
      expect(goalConfig('improve', playsWith: 'alone')!.behaviour, 'better');
      expect(goalConfig('improve', playsWith: 'team')!.behaviour, 'standout');
      expect(goalConfig('improve', playsWith: 'team', hasDate: true)!.behaviour, 'school');
      // Still one experience to the player.
      for (final v in ['friends', 'team', null]) {
        expect(goalConfig('improve', playsWith: v)!.label, 'Improve my game');
        expect(goalConfig('improve', playsWith: v)!.id, 'improve');
      }
      // The same Home as the goal it reuses.
      expect(goalConfig('improve', playsWith: 'team')!.primaryOrder, goalConfig('standout')!.primaryOrder);
    });

    test('Find my game is the Casual experience: Pep optional, plan opt-in', () {
      final c = goalConfig('play')!;
      expect(c.behaviour, 'fun');
      expect(c.plan, PlanActivation.optIn);
      expect(c.primaryOrder, goalConfig('fun')!.primaryOrder);
      expect(c.label, 'Find my game');
    });

    test('Get discovered: profile first, plan opt-in, tests and feedback optional', () {
      final c = goalConfig('discover')!;
      expect(c.plan, PlanActivation.optIn);
      expect(c.primaryOrder.first, HomeCard.pathway);
      expect(c.feature(Feature.cardShare), Prominence.prominent);
      expect(c.feature(Feature.portfolio), Prominence.prominent);
      expect(c.feature(Feature.tests), Prominence.available);
      expect(c.feature(Feature.videoFeedback), Prominence.available);
      expect(c.feature(Feature.plan), Prominence.available);
    });

    test('nothing in the launch goals promises scouts or a place', () {
      for (final g in ['discover', 'improve', 'play']) {
        for (final v in [null, 'team']) {
          final c = goalConfig(g, playsWith: v)!;
          final t = '${c.label} ${c.line} ${c.modeText}'.toLowerCase();
          expect(t, isNot(contains('scouts are')), reason: g);
          expect(t, isNot(contains('guarantee')), reason: g);
          expect(t, isNot(contains('get signed')), reason: g);
        }
      }
    });
  });

  group('Home', () {
    test('Get discovered leads with the profile, never a plan', () {
      final f = HomeFacts(goal: 'discover', today: DateTime(2026, 12, 15), hasSession: true, hasFocus: true, dayOne: true);
      final plan = resolveHome(f);
      expect(plan.primary, HomeCard.pathway);
      expect(plan.all, isNot(contains(HomeCard.session)));
      // Stage 7d: the plan only as an offer (a starter), never a plan.
      expect(plan.starters.contains(HomeCard.week) || !plan.all.contains(HomeCard.week), isTrue);
    });

    test('Improve turned off: no sessions, focus or week on Home', () {
      final on = resolveHome(HomeFacts(goal: 'improve', today: DateTime(2026, 12, 15), hasSession: true, hasFocus: true));
      expect(on.all, contains(HomeCard.session));
      final off = resolveHome(HomeFacts(goal: 'improve', today: DateTime(2026, 12, 15), hasSession: true, hasFocus: true, planOn: false));
      expect(off.all.where(planCards.contains), isEmpty);
    });

    test('Improve with a team puts the team first, like Push', () {
      final p = resolveHome(HomeFacts(goal: 'improve', playsWith: 'team', today: DateTime(2026, 12, 15), hasTeam: true, hasSession: true));
      expect(p.primary, HomeCard.team);
    });

    testWidgets('Get discovered, day one: the profile card, before any step is done', (tester) async {
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'discover', fresh: true);
      expect(find.text('Your player profile'), findsOneWidget);
      expect(find.text('Finish'), findsNothing); // only once every step is done
      expect(find.text('Do your first test'), findsNothing); // profile first, not training first
      expect(find.textContaining('academy'), findsNothing);
      await _done(tester, s);
    });

    testWidgets('the steps rate nothing and ask for no training', (tester) async {
      final s = await _pump(tester, const SizedBox(), goal: 'discover', fresh: true);
      final titles = {for (final step in profileSteps(s, go: const {})) step.title};
      expect(titles, contains('Show how you play'));
      expect(titles.any((t) => t.contains('test') || t.contains('Train')), isFalse);
      await _done(tester, s);
    });
  });

  group('onboarding', () {
    testWidgets('a Stage 7 server: three choices, Get discovered first, Explore as a link', (tester) async {
      final s = await _pump(tester, const OnboardingScreen(start: 'goal'), fresh: true, goal: 'discover');
      final top = {for (final t in ['Get discovered', 'Improve my game', 'Find my game']) t: tester.getTopLeft(find.text(t)).dy};
      expect(top['Get discovered']!, lessThan(top['Improve my game']!));
      expect(top['Improve my game']!, lessThan(top['Find my game']!));
      expect(find.textContaining('Just looking around'), findsOneWidget);
      for (final old in ['Make my school team', 'Get into an academy', 'Stand out where I play', 'Just get better', 'Play more, have fun']) {
        expect(find.text(old), findsNothing, reason: old);
      }
      await _done(tester, s);
    });

    testWidgets('a Stage 6 server (no list): the six goals, as before', (tester) async {
      final s = await _pump(tester, const OnboardingScreen(start: 'goal'), fresh: true, goal: 'fun', extra: {'/v1/meta': _meta(null)});
      expect(find.text('Get into an academy'), findsOneWidget);
      expect(find.text('Get discovered'), findsNothing);
      await _done(tester, s);
    });

    testWidgets('Improve asks how you play; skipping saves nothing invented', (tester) async {
      final s = await _pump(tester, const OnboardingScreen(start: 'plays', goal: 'improve'), fresh: true, goal: 'improve');
      expect(find.text('How do you usually play?'), findsOneWidget);
      expect(find.text('With a team'), findsOneWidget);
      expect(find.text('Just getting started'), findsOneWidget);
      // No pathway to choose here.
      expect(find.text('Get into an academy'), findsNothing);
      await _done(tester, s);
    });

    testWidgets('Get discovered: position and foot are optional', (tester) async {
      final s = await _pump(tester, const OnboardingScreen(start: 'profile', goal: 'discover'), fresh: true, goal: 'discover');
      final cta = tester.widget<BCta>(find.widgetWithText(BCta, 'Continue'));
      expect(cta.onTap, isNotNull); // nothing chosen, and they can still go on
      await _done(tester, s);
    });
  });

  group('goal switching and existing accounts', () {
    testWidgets('an academy account keeps its goal, listed first, plus the offered ones', (tester) async {
      // Nothing scheduled today and no new review, so the goal decides.
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'academy', extra: {...noReviews, '/v1/week': quietWeek('academy')});
      expect(Goals.forPicker(s), ['academy', 'discover', 'improve', 'play', 'looking']);
      expect(s.me!.profile.goal, 'academy');
      // Its Home is unchanged: the academy pathway still leads.
      expect(find.text('Your academy pathway'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('a launch account on a server that hides its goal keeps it', (tester) async {
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'discover', extra: {'/v1/meta': _meta(['improve', 'looking']), ...noReviews});
      expect(Goals.forPicker(s), ['discover', 'improve', 'looking']);
      expect(find.text('Your player profile'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets("a saved layout for another goal is left as it was", (tester) async {
      final s = await _pump(tester, const Shell(initialTab: 0), goal: 'discover', extra: {
        '/v1/me': _me('discover', settings: {
          'homeLayouts': {
            'academy': {'order': <String>[], 'hidden': ['challenge']},
          },
        }),
      });
      expect(s.homeLayouts.keys, ['academy']);
      await _done(tester, s);
    });
  });

  group('plan activation', () {
    testWidgets('Improve: on by default, and can be turned off', (tester) async {
      final s = await _pump(tester, const MyPlanScreen(), goal: 'improve');
      expect(planIsOn(s), isTrue);
      await tester.scrollUntilVisible(find.text('How you usually play'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('How you usually play'), findsOneWidget);
      sentRequests.clear();
      // The button sits under the screen's footer in a test window, so
      // scroll it into the built part of the list, then call it.
      await tester.scrollUntilVisible(find.text('Turn the plan off', skipOffstage: false), 200, scrollable: find.byType(Scrollable).first);
      tester.widget<BCta>(find.widgetWithText(BCta, 'Turn the plan off', skipOffstage: false)).onTap!();
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      final patch = sentRequests.where((r) => r.$1 == 'PATCH' && r.$2 == '/v1/me').map((r) => r.$3).join();
      expect(patch, contains('"sessionsPerWeek":0'));
      expect(patch, isNot(contains('planOptIn')));
      await _done(tester, s);
    });

    testWidgets('Get discovered and Find my game: off until asked for', (tester) async {
      for (final g in ['discover', 'play']) {
        final s = await _pump(tester, const MyPlanScreen(), goal: g);
        expect(planIsOn(s), isFalse, reason: g);
        expect(find.text('Turn on a plan', skipOffstage: false), findsOneWidget, reason: g);
        await _done(tester, s);
      }
    });
  });

  group('sharing permissions and privacy', () {
    testWidgets('Me, Get discovered: Portfolio and Share card sit under the card', (tester) async {
      final s = await _pump(tester, const ProfileScreen(), goal: 'discover', extra: {
        '/v1/me': _me('discover', profile: {'birthDate': '2000-01-01', 'age': 26}),
      });
      expect(find.bySemanticsLabel('Portfolio'), findsOneWidget);
      expect(find.bySemanticsLabel('Share'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('under 18 without the guardian yes: sharing says so, the server decides', (tester) async {
      final s = await _pump(tester, const ProfileScreen(), goal: 'discover', extra: {
        '/v1/me': _me('discover', top: {
          'permissions': {'account': true, 'post': true, 'shareCard': false, 'search': false, 'games': false},
        }),
      });
      expect(find.text('Under 18: your guardian says yes first'), findsOneWidget);
      // The Share card button only shows when sharing is allowed.
      expect(find.bySemanticsLabel('Share'), findsNothing);
      await _done(tester, s);
    });

    testWidgets('under 18 the photo step asks only for words', (tester) async {
      // The returning fixture player is 16.
      final s = await _pump(tester, const SizedBox(), goal: 'discover');
      final steps = profileSteps(s, go: const {});
      expect(steps[1].title, 'Add a few words about your game');
      expect(steps[1].sub, contains('photo stays off your card'));
      await _done(tester, s);
    });

    test('a bio from the server shows only when sent (adults only, server-side)', () {
      final c = PlayerCard.fromJson({'shirtName': 'A. MENSAH', 'initials': 'AM', 'bio': 'Left-footed winger'});
      expect(c.bio, 'Left-footed winger');
      final none = PlayerCard.fromJson({'shirtName': 'A. MENSAH', 'initials': 'AM'});
      expect(none.bio, isNull);
    });
  });
}
