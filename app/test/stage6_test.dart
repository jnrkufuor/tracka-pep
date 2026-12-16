import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tracka/screens/card_screens.dart';
import 'package:tracka/screens/games_screens.dart';
import 'package:tracka/screens/guardian_screens.dart';
import 'package:tracka/screens/shell.dart';
import 'package:tracka/screens/video_screen.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/theme/theme.dart';

import 'screens_test.dart' show fixtures, meWith, readyState;

/// Stage 6 safety (UX spec v1.1 §12): only a parent or legal guardian can be
/// chosen to approve, contact wording admits there is no contact service, and
/// under-18s can join games but not put them on.

Future<AppState> _pump(WidgetTester tester, Widget home, {String? goal, Map<String, Object> extra = const {}}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final s = (await tester.runAsync(() => readyState(goal: goal, extra: extra)))!;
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

Map<String, Object> _games(bool canJoin, bool canHost) {
  final g = jsonDecode(jsonEncode(fixtures['/v1/games'])) as Map<String, dynamic>;
  g['canJoin'] = canJoin;
  g['canHost'] = canHost;
  return g.cast<String, Object>();
}

void main() {
  testWidgets("guardian number sheet: Parent or Legal guardian, never Coach", (tester) async {
    final s = await _pump(tester, Builder(
      builder: (context) => TextButton(onPressed: () => showGuardianNumberSheet(context, null), child: const Text('open')),
    ));
    await tester.tap(find.text('open'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Parent'), findsOneWidget);
    expect(find.text('Legal guardian'), findsOneWidget);
    expect(find.text('Coach'), findsNothing);
    expect(find.textContaining('not a coach'), findsOneWidget);
    await _done(tester, s);
  });

  testWidgets('+ menu, under 18 with the games yes: can join, not put on', (tester) async {
    final s = await _pump(tester, const PlusMenu(), goal: 'fun');
    expect(find.text('Plan a game'), findsOneWidget);
    expect(find.text('Under 18: you can join games, not put them on'), findsOneWidget);
    await _done(tester, s);
  });

  testWidgets('+ menu, adult: Plan a game has no under-18 note', (tester) async {
    final me = meWith(goal: 'fun', profile: {'age': 20, 'birthDate': '2006-05-02'});
    final s = await _pump(tester, const PlusMenu(), goal: 'fun', extra: {'/v1/me': me});
    expect(find.text('Plan a game'), findsOneWidget);
    expect(find.textContaining('Under 18'), findsNothing);
    await _done(tester, s);
  });

  testWidgets("Games near you: no 'Plan a game' link when the server says can't host", (tester) async {
    final s = await _pump(tester, const SingleChildScrollView(child: GamesNearYou()), extra: {'/v1/games': _games(true, false)});
    expect(find.text('Plan a game'), findsNothing);
    expect(find.textContaining('you can join games, not put them on'), findsOneWidget);
    await _done(tester, s);
  });

  testWidgets("Games near you: adults keep 'Plan a game'", (tester) async {
    final s = await _pump(tester, const SingleChildScrollView(child: GamesNearYou()), extra: {'/v1/games': _games(true, true)});
    expect(find.text('Plan a game'), findsOneWidget);
    await _done(tester, s);
  });

  testWidgets('no screen promises contact through the guardian', (tester) async {
    final s = await _pump(tester, const PrivacyScreen());
    await tester.scrollUntilVisible(find.text('No direct messages'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Nobody can contact you through Tracka'), findsOneWidget);
    expect(find.textContaining('Contact goes through'), findsNothing);
    await _done(tester, s);
  });

  testWidgets("a video that won't play keeps the page and says so", (tester) async {
    final s = await _pump(tester, const VideoScreen(videoId: 'gone'), extra: {
      '/v1/videos/gone': {
        'id': 'gone', 'title': 'Sunday match', 'clipType': 'match', 'createdAt': '2026-11-22T15:00:00Z',
        'status': 'READY', 'videoUrl': 'https://storage.invalid/missing.mp4',
      },
    });
    expect(find.text('Sunday match'), findsWidgets);
    expect(find.textContaining("won't play right now"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await _done(tester, s);
  });
}
