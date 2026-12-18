import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tracka/screens/guardian_screens.dart';
import 'package:tracka/screens/card_screens.dart' show PlayerCardHero;
import 'package:tracka/screens/profile_screen.dart';
import 'package:tracka/screens/shell.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/theme/theme.dart';

import 'screens_test.dart' show fixtures, meWith, readyState;

/// Stage 5 (UX spec v1.1 §12, D1): the player's guardian page tells the
/// truth (no texts are sent while there's no SMS provider), each permission
/// has its own state, Explorers can hide their card, and the Stage 4
/// carry-overs (labels, age group, pain) hold.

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

Map<String, Object> _guardian(Map<String, Object> changes) {
  final g = jsonDecode(jsonEncode(fixtures['/v1/guardian'])) as Map<String, dynamic>;
  g.addAll(changes);
  return g.cast<String, Object>();
}

void main() {
  testWidgets("waiting, texts not live: says nothing was sent, no 'Send again'", (tester) async {
    final me = meWith(goal: 'academy', top: {'needsGuardian': true, 'guardianStatus': 'pending'});
    final s = await _pump(tester, const GuardianScreen(), goal: 'academy', extra: {
      '/v1/me': me,
      '/v1/guardian': _guardian({'status': 'pending', 'textsLive': false, 'selfConfirm': false}),
    });
    expect(find.textContaining("aren't switched on yet"), findsOneWidget);
    expect(find.text('Send again'), findsNothing);
    expect(find.textContaining('We texted'), findsNothing);
    await _done(tester, s);
  });

  testWidgets('approved: each permission shows its own state', (tester) async {
    final s = await _pump(tester, const GuardianScreen(), goal: 'academy');
    expect(find.text('Allowed'), findsNWidgets(2)); // posting, card
    expect(find.text('Your guardian took it back'), findsOneWidget); // search
    expect(find.text('Waiting for your guardian'), findsOneWidget); // games
    await _done(tester, s);
  });

  testWidgets('Explorer with a card can hide it; nothing is deleted', (tester) async {
    final s = await _pump(tester, const ProfileScreen(initialTab: 'activity'), goal: 'looking');
    await tester.scrollUntilVisible(find.text('Hide my player card'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Hide my player card'), findsOneWidget);
    await _done(tester, s);
  });

  testWidgets('Explorer who hid the card sees "Show my player card"', (tester) async {
    final me = jsonDecode(jsonEncode(meWith(goal: 'looking'))) as Map<String, dynamic>;
    (me['settings'] as Map<String, dynamic>)['playerCard'] = false;
    final s = await _pump(tester, const ProfileScreen(), goal: 'looking', extra: {'/v1/me': me.cast<String, Object>()});
    expect(find.text('Show my player card'), findsOneWidget);
    expect(find.text('Your player card is hidden'), findsOneWidget);
    await _done(tester, s);
  });

  testWidgets('age and age group always agree', (tester) async {
    final s = await _pump(tester, const ProfileScreen(), goal: 'school', fresh: true);
    // Stage 7b: the details are on the back of the card.
    final hero = tester.widget<PlayerCardHero>(find.byType(PlayerCardHero));
    expect(hero.facts.firstWhere((f) => f.$1 == 'Age').$2, '20 (Adult)');
    expect(hero.facts.any((f) => f.$2.contains('(U17)')), isFalse);
    await _done(tester, s);
  });

  testWidgets('in pain, nothing on Home offers to start training', (tester) async {
    final s = await _pump(tester, const Shell(initialTab: 0), goal: 'school', extra: {'/v1/health': {'status': 'pain'}});
    expect(find.text('Start'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('^Start')), findsNothing);
    // Stage 7g: safety is the priority: the rest card takes the top slot.
    expect(find.textContaining('Rest first'), findsWidgets);
    await _done(tester, s);
  });
}
