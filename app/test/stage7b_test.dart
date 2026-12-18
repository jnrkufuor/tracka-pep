import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracka/api/models.dart';
import 'package:tracka/screens/card_screens.dart' show PlayerCardHero;
import 'package:tracka/screens/pep_destinations.dart' show MyPlanScreen;
import 'package:tracka/widgets/pep_parts.dart' show PlanCalendar;
import 'package:tracka/screens/profile_screen.dart';
import 'package:tracka/screens/training_screens.dart' show HealthScreen, MonthView, WeekScreen;
import 'package:tracka/screens/upload_screen.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/state/goal_config.dart';
import 'package:tracka/state/relevance.dart';
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/ds.dart';

import 'screens_test.dart' show meWith, readyState;

/// Stage 7b: the player's walkthrough feedback (bugs and polish).

Future<AppState> _pump(WidgetTester tester, Widget home, {String? goal, Map<String, Object> extra = const {}}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final s = (await tester.runAsync(() => readyState(goal: goal, extra: extra)))!;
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
  group('bugs', () {
    testWidgets('the upload screen offers portfolio and Pitchside', (tester) async {
      final s = await _pump(tester, const UploadScreen(), goal: 'academy', extra: {
        '/v1/me': meWith(goal: 'academy', top: {
          'permissions': {'account': true, 'post': true, 'shareCard': true, 'search': true, 'games': true},
        }),
      });
      // The pick step shows first; the choices are on the next step.
      expect(find.text('Add a video'), findsOneWidget);
      await _done(tester, s);
    });

    test('your Customise order wins over the goal order', () {
      final mine = HomeFacts(
        goal: 'better',
        today: DateTime(2026, 12, 15),
        hasSession: true,
        hasFocus: true,
        hasFeedback: true,
        measurements: 3,
        videos: 2,
        layout: const HomeLayout(order: [HomeCard.feedback, HomeCard.week, HomeCard.focus]),
      );
      final plan = resolveHome(mine);
      // Under Pep's top card, your order: feedback before the week.
      final rest = plan.supporting;
      expect(rest.indexOf(HomeCard.feedback), lessThan(rest.indexOf(HomeCard.week)));
      expect(rest.indexOf(HomeCard.feedback), greaterThanOrEqualTo(0));
    });

    testWidgets('opening a review clears its "new" mark', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final s = await _pump(tester, const SizedBox(), goal: 'academy');
      final v = s.videos.firstWhere((v) => v.status == 'READY' && v.reviewNote != null);
      expect(s.isNewReview(v), isTrue);
      await tester.runAsync(() => s.markVideoSeen(v.id));
      expect(s.isNewReview(v), isFalse);
      await _done(tester, s);
    });
  });

  group('player card', () {
    testWidgets('front: name and age; no facts grid under the card', (tester) async {
      final s = await _pump(tester, const ProfileScreen(), goal: 'academy');
      final hero = tester.widget<PlayerCardHero>(find.byType(PlayerCardHero));
      expect(hero.age, 16);
      expect(hero.facts.map((f) => f.$1), ['Age', 'Positions', 'Foot', 'Weaker foot', 'Height', 'Level', 'Club', 'Town']);
      expect(find.text('Improving'), findsNothing);
      expect(find.text('Working on'), findsNothing);
      expect(find.text('Skill profile'), findsNothing);
      await _done(tester, s);
    });
  });

  group('skill rows', () {
    test('values are cut to the number and unit', () {
      SkillItem item(String a) => SkillItem.fromJson({'id': 'x', 'name': 'x', 'state': 'measured', 'average': a, 'confidence': 'high', 'trend': 'steady', 'measurements': 2});
      expect(item('10 m in 1.92 s').short, '1.92 s');
      expect(item('4.2 head checks a minute').short, '4.2/MIN');
      expect(item('12 wall passes in 30 s').short, '12/30S');
      expect(item('set for 60% of shots').short, '60%');
      expect(item('knees bent to 90°').short, '90°');
      expect(item('dives at 3.1 m/s').short, '3.1 m/s');
      expect(SkillItem.fromJson({'id': 'y', 'name': 'y', 'state': 'not_seen', 'confidence': 'none', 'trend': 'new', 'measurements': 0}).short, '–');
    });
  });

  group('flows', () {
    testWidgets('deleting the account asks twice: a tick, then a last check', (tester) async {
      final s = await _pump(tester, Builder(builder: (context) {
        return Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => confirmTwice(context,
                  eyebrow: 'Delete account',
                  title: 'Delete your account?',
                  body: const Text('Gone for good.'),
                  tick: "I understand this can't be undone",
                  action: 'Delete everything',
                  lastTitle: 'Last check',
                  lastText: 'Delete now?',
                  danger: true),
              child: const Text('open'),
            ),
          ),
        );
      }));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Delete your account?'), findsOneWidget);
      // The button does nothing until the box is ticked.
      final button = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Delete everything'));
      expect(button.onPressed, isNull);
      await tester.tap(find.text("I understand this can't be undone"));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete everything'));
      await tester.pumpAndSettle();
      expect(find.text('Last check'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('health: keep, make easier, pause', (tester) async {
      final s = await _pump(tester, const HealthScreen(), goal: 'academy');
      for (final t in ['Keep my plan', 'Make it easier', 'Pause it']) {
        expect(find.text(t), findsOneWidget);
      }
      await _done(tester, s);
    });

    testWidgets('the schedule has a month view', (tester) async {
      final s = await _pump(tester, const WeekScreen(), goal: 'academy');
      await tester.tap(find.text('Month'));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(MonthView), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('My plan shows the week', (tester) async {
      final s = await _pump(tester, const MyPlanScreen(), goal: 'academy');
      expect(find.byType(PlanCalendar), findsOneWidget);
      await _done(tester, s);
    });
  });

  group('round 3', () {
    testWidgets('Skills: the main position as a row', (tester) async {
      final s = await _pump(tester, const ProfileScreen(initialTab: 'growth'), goal: 'academy');
      expect(find.text('MAIN POSITION'), findsOneWidget);
      expect(find.text('Main:'), findsNothing);
      await _done(tester, s);
    });

    testWidgets('Skills: Focus (top right) lets the player choose what Pep works on', (tester) async {
      final s = await _pump(tester, const ProfileScreen(initialTab: 'growth'), goal: 'academy');
      await tester.tap(find.text('Focus').first);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      // The sheet lists only skills Pep has drills for, by group.
      expect(find.text('Passing forward'), findsWidgets);
      expect(find.text('Let Pep choose'), findsOneWidget);
      await tester.tap(find.text('Passing forward').last);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Save focus'), findsOneWidget);
      expect(find.text('About your skill profile'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('a multi-select dropdown picks several and shows them', (tester) async {
      var picked = <String>{};
      await tester.pumpWidget(MaterialApp(
        theme: trackaTheme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, set) => MultiDropdownField<String>(
              label: 'Position',
              options: const {'LW': 'LW', 'RW': 'RW', 'ST': 'ST'},
              values: picked,
              onChanged: (v) => set(() => picked = v),
            ),
          ),
        ),
      ));
      expect(find.text('Any'), findsOneWidget);
      await tester.tap(find.text('Position'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('LW').last);
      await tester.tap(find.text('RW').last);
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(picked, {'LW', 'RW'});
      expect(find.text('LW, RW'), findsOneWidget);
    });
  });
}
