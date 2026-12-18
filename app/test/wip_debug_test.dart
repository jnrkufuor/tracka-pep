import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tracka/screens/profile_screen.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/theme/theme.dart';

import 'screens_test.dart' show readyState;

void main() {
  testWidgets('debug: Me Activity tab', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = (await tester.runAsync(() => readyState(goal: 'school')))!;
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(value: s, child: MaterialApp(theme: trackaTheme(), home: const ProfileScreen())));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    debugPrint('DBG Activity texts: ${find.text('Activity').evaluate().length}');
    debugPrint('DBG PageViews: ${find.byType(PageView).evaluate().length}');
    await tester.tap(find.text('Activity').first);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final pv = find.byType(PageView);
    if (pv.evaluate().isNotEmpty) {
      final c = tester.widget<PageView>(pv.first).controller;
      debugPrint('DBG page: ${c?.hasClients == true ? c!.page : 'none'}');
    }
    debugPrint('DBG saved onstage: ${find.text('Saved posts').evaluate().length} offstage-incl: ${find.text('Saved posts', skipOffstage: false).evaluate().length}');
    for (final e in find.byType(SizedBox, skipOffstage: false).evaluate().take(0)) {
      debugPrint('$e');
    }
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
}
