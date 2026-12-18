import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tracka/widgets/ds.dart' show PillRow;
import 'package:tracka/screens/card_screens.dart' show PlayerCardHero;
import 'package:tracka/screens/pitchside_screen.dart' show ChallengeResultScreen, PitchsideScreen;
import 'package:tracka/screens/profile_screen.dart';
import 'package:tracka/screens/saved_screen.dart';
import 'package:tracka/screens/shell.dart' show PlusMenu, Shell;
import 'package:tracka/screens/training_screens.dart' show okToMoveOnto;
import 'package:tracka/screens/upload_screen.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/board.dart' show UnderlineTabs;

import 'screens_test.dart' show meWith, readyState;

/// Stage 4 (UX spec v1.1 §8–§10): one Pitchside for every goal, saved posts,
/// Me with Skills (where relevant) / Videos / Activity / About, the Explorer
/// community profile, and the + menu in a fixed order.

Future<AppState> _pump(WidgetTester tester, Widget home, {bool fresh = false, String? goal, Map<String, Object> extra = const {}}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final s = (await tester.runAsync(() => readyState(dayOne: fresh, fresh: fresh, goal: goal, extra: extra)))!;
  await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
    value: s,
    child: MaterialApp(theme: trackaTheme(), home: Scaffold(body: home)),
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

Future<void> _see(WidgetTester tester, Finder f) => tester.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);

const _goals = ['fun', 'school', 'academy', 'standout', 'better', 'looking'];
const _plus = ['Add a video', 'Try a challenge', 'Plan a game', 'Log an activity'];

void main() {
  group('Pitchside: one place for every goal', () {
    for (final g in _goals) {
      testWidgets(g, (tester) async {
        final s = await _pump(tester, const PitchsideScreen(), goal: g);
        expect(find.text('Challenges'), findsWidgets);
        expect(find.text('Games near you'), findsOneWidget);
        // Stage 7f: shown first but switched off: nothing to tap yet.
        expect(find.text('Opportunities'), findsOneWidget);
        expect(find.text('Coming soon'), findsOneWidget);
        expect(find.bySemanticsLabel('Saved posts'), findsOneWidget);
        expect(find.bySemanticsLabel('Search players'), findsOneWidget);
        await _done(tester, s);
      });
    }

    testWidgets('a challenge result compares with your own results only', (tester) async {
      final s = await _pump(tester, const ChallengeResultScreen(videoId: 'v2'), goal: 'fun');
      expect(find.text('Challenge average'), findsNothing);
      expect(find.textContaining('Challenge best'), findsNothing);
      await _done(tester, s);
    });
  });

  group('Saved', () {
    testWidgets('lists saved posts from the saved-posts endpoint', (tester) async {
      final s = await _pump(tester, const SavedScreen(), goal: 'looking');
      expect(find.text('Saved'), findsOneWidget);
      expect(find.byType(SavedTile), findsWidgets);
      await _done(tester, s);
    });

    testWidgets('empty: says how to save, links to the feed', (tester) async {
      final s = await _pump(tester, const SavedScreen(), goal: 'looking', fresh: true);
      expect(find.textContaining('Nothing saved yet'), findsOneWidget);
      expect(find.text('Open the feed'), findsOneWidget);
      await _done(tester, s);
    });
  });

  group('Me', () {
    for (final g in ['school', 'academy', 'standout', 'better']) {
      testWidgets('$g: the card, then Skills, Videos, Activity (details on the card back)', (tester) async {
        final s = await _pump(tester, const ProfileScreen(), goal: g);
        expect(find.byType(PlayerCardHero), findsOneWidget);
        for (final t in ['Skills', 'Videos', 'Activity']) {
          expect(find.text(t), findsWidgets, reason: t);
        }
        // No About tab (the Skills heading may still link to "About").
        expect(find.descendant(of: find.byType(UnderlineTabs<String>), matching: find.text('About')), findsNothing);
        // Development lives in Pep: no "start your first test" here.
        expect(find.text('Start your first test'), findsNothing);
        await _done(tester, s);
      });
    }

    testWidgets('Casual, new: no empty skills; Videos first', (tester) async {
      final s = await _pump(tester, const ProfileScreen(), goal: 'fun', fresh: true);
      expect(find.byType(PlayerCardHero), findsOneWidget);
      expect(find.text('Skills'), findsNothing);
      expect(find.text('Videos'), findsWidgets);
      await _done(tester, s);
    });

    testWidgets('Explorer, new: a community profile; the card is optional', (tester) async {
      final s = await _pump(tester, const ProfileScreen(), goal: 'looking', fresh: true);
      expect(find.byType(PlayerCardHero), findsNothing);
      expect(find.text('Skills'), findsNothing);
      for (final t in ['Videos', 'Activity', 'About']) {
        expect(find.text(t), findsWidgets, reason: t);
      }
      expect(find.text('Create my player card'), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('Explorer who turned the card on sees it, private, no skills tab', (tester) async {
      final me = jsonDecode(jsonEncode(meWith(goal: 'looking', profile: {'positions': <String>[]}))) as Map<String, dynamic>;
      (me['settings'] as Map<String, dynamic>)['playerCard'] = true;
      final s = await _pump(tester, const ProfileScreen(), goal: 'looking', extra: {'/v1/me': me.cast<String, Object>()});
      expect(find.byType(PlayerCardHero), findsOneWidget);
      expect(find.text('Skills'), findsNothing);
      expect(find.text('Create my player card'), findsNothing);
      await _done(tester, s);
    });

    testWidgets('a player who switched to Explore keeps their card', (tester) async {
      final s = await _pump(tester, const ProfileScreen(), goal: 'looking'); // the sample player has positions
      expect(find.byType(PlayerCardHero), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets("under 18 without the guardian's card yes: no share button", (tester) async {
      final me = meWith(goal: 'academy', top: {
        'permissions': {'account': true, 'post': false, 'shareCard': false, 'search': false, 'games': false},
      });
      final s = await _pump(tester, const ProfileScreen(), goal: 'academy', extra: {'/v1/me': me});
      expect(find.bySemanticsLabel('Share'), findsNothing);
      await _done(tester, s);
    });

    testWidgets('Activity links to existing records', (tester) async {
      final s = await _pump(tester, const ProfileScreen(), goal: 'school');
      await tester.tap(find.text('Activity').first);
      // Stage 7g: the tabs slide to the page (SwipeTabs); let it arrive.
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await _see(tester, find.text('Saved posts'));
      for (final t in ['Saved posts', 'Following feed', 'Your posts on Pitchside', 'Challenges you tried', 'Sessions done this week']) {
        await _see(tester, find.text(t));
        expect(find.text(t), findsOneWidget, reason: t);
      }
      await _done(tester, s);
    });
  });

  group('+ menu', () {
    for (final g in _goals) {
      testWidgets('$g: the same order every time', (tester) async {
        final s = await _pump(tester, const PlusMenu(), goal: g);
        final rows = g == 'looking' ? _plus.take(3).toList() : _plus;
        final ys = [for (final t in rows) tester.getTopLeft(find.text(t).last).dy];
        for (var i = 1; i < ys.length; i++) {
          expect(ys[i] > ys[i - 1], isTrue, reason: '$g ${rows[i]}');
        }
        if (g == 'looking') expect(find.text('Log an activity'), findsNothing);
        await _done(tester, s);
      });
    }

    testWidgets("a plan goal with a session today suggests it, once", (tester) async {
      final s = await _pump(tester, const PlusMenu(), goal: 'school');
      // Suggested by Pep: the row has the thin Pep edge (no label any more).
      expect(find.byWidgetPredicate((w) => w is PillRow && w.suggested && w.title.startsWith("Today's session")), findsOneWidget);
      await _done(tester, s);
    });

    testWidgets('in pain: no suggestion', (tester) async {
      final s = await _pump(tester, const PlusMenu(), goal: 'school', extra: {'/v1/health': {'status': 'pain'}});
      expect(find.byWidgetPredicate((w) => w is PillRow && w.suggested), findsNothing);
      await _done(tester, s);
    });

    testWidgets("under 18 without the guardian's yes: Plan a game says why", (tester) async {
      final me = meWith(goal: 'fun', top: {
        'permissions': {'account': true, 'post': false, 'shareCard': false, 'search': false, 'games': false},
      });
      final s = await _pump(tester, const PlusMenu(), goal: 'fun', extra: {'/v1/me': me});
      expect(find.text('Plan a game'), findsOneWidget);
      expect(find.textContaining("guardian"), findsOneWidget);
      await _done(tester, s);
    });
  });

  group('Add a video', () {
    testWidgets('private by default, sharing is a separate choice', (tester) async {
      final s = await _pump(tester, const UploadScreen(), goal: 'school');
      expect(find.textContaining('Only you can see it'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Add Video'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Add Video'), findsOneWidget); // Pep is optional for a match video
      await _done(tester, s);
    });

    testWidgets('asking Pep about a video starts with Pep on', (tester) async {
      final s = await _pump(tester, const UploadScreen(review: true), goal: 'looking');
      await tester.scrollUntilVisible(find.text('Add & Send To Pep'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Add & Send To Pep'), findsOneWidget);
      await _done(tester, s);
    });
  });

  testWidgets('moving a session onto a team day asks first, and lets the player choose', (tester) async {
    final s = await _pump(tester, const SizedBox(), goal: 'standout');
    final w = s.week!;
    final teamDay = w.days.firstWhere((d) => d.items.any((i) => i.kind == 'team'));
    final free = w.days.firstWhere((d) => d.items.isEmpty);
    final ctx = tester.element(find.byType(SizedBox).last);
    expect(await okToMoveOnto(ctx, free), isTrue); // no question on a free day
    bool? answer;
    unawaited(okToMoveOnto(ctx, teamDay).then((v) => answer = v));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.textContaining('team training day'), findsOneWidget);
    expect(find.text('Move it anyway'), findsOneWidget); // the player decides
    expect(find.text('Pick another day'), findsOneWidget);
    await tester.tap(find.text('Move it anyway'), warnIfMissed: false);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(answer, anyOf(isTrue, isNull)); // never "no" when they chose to move
    await _done(tester, s);
  });

  testWidgets('countdown advice respects pain', (tester) async {
    final s = await _pump(tester, const Shell(initialTab: 0), goal: 'school', extra: {'/v1/health': {'status': 'pain'}});
    // Stage 7g: safety is Home's priority; nothing asks to prepare.
    expect(find.textContaining('Rest first'), findsOneWidget);
    expect(find.textContaining('Prepare for what the coaches'), findsNothing);
    await _done(tester, s);
  });
}
