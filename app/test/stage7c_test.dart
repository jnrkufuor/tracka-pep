import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracka/api/models.dart' show absUrl;
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/board.dart' show BPepNote, BRoundButton, UnderlineTabs;
import 'package:tracka/widgets/visual_cards.dart' show TileStatus, VisualTile;
import 'package:tracka/widgets/ds.dart' show PillRow;
import 'package:tracka/widgets/pep.dart' show PepMood;
import 'package:tracka/widgets/player.dart' show VideoFrame;

/// Stage 7c: polish from the phone walkthrough.

Widget _app(Widget child) => MaterialApp(theme: trackaTheme(), home: Scaffold(body: Center(child: child)));

void main() {
  test('links from local storage become absolute', () {
    expect(absUrl('/files/photos/a.jpg'), endsWith('/files/photos/a.jpg'));
    expect(absUrl('/files/photos/a.jpg')!.startsWith('http'), isTrue);
    expect(absUrl('https://cdn.example.com/a.jpg'), 'https://cdn.example.com/a.jpg');
    expect(absUrl(null), isNull);
  });

  testWidgets("Pep's action is a full-width button in the card", (tester) async {
    await tester.pumpWidget(_app(BPepNote(mood: PepMood.asking, title: 'Want me to watch this?', text: 'Tips.', chip: 'Let Pep watch it', onTap: () {})));
    final button = tester.getSize(find.text('Let Pep watch it'));
    expect(button.height, greaterThan(0));
    expect(tester.getSize(find.ancestor(of: find.text('Let Pep watch it'), matching: find.byType(Container)).first).height, 52);
  });

  testWidgets('a suggested row has no "Suggested" label', (tester) async {
    await tester.pumpWidget(_app(PillRow(icon: 'camera', title: 'Add a video', suggested: true, onTap: () {})));
    expect(find.textContaining('Suggested'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Pep suggests this')), findsOneWidget);
  });

  testWidgets('round buttons still tap through their little move', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(BRoundButton(icon: 'settings', label: 'Settings', onTap: () => taps++)));
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('a loading video keeps its space (no jump)', (tester) async {
    await tester.pumpWidget(_app(const SingleChildScrollView(child: VideoFrame(controller: null))));
    await tester.pump(const Duration(milliseconds: 100));
    final h = tester.getSize(find.byType(VideoFrame)).height;
    expect(h, greaterThan(200));
  });

  testWidgets('underline tabs switch and show which is open', (tester) async {
    var v = 'a';
    await tester.pumpWidget(_app(StatefulBuilder(
      builder: (_, set) => SizedBox(width: 360, child: UnderlineTabs<String>(options: const {'a': 'Skills', 'b': 'Videos'}, value: v, onChanged: (x) => set(() => v = x))),
    )));
    await tester.tap(find.text('Videos'));
    await tester.pumpAndSettle();
    expect(v, 'b');
  });

  testWidgets("Pep's doors: a dot for nothing, something and new", (tester) async {
    for (final st in TileStatus.values) {
      await tester.pumpWidget(_app(SizedBox(width: 180, child: VisualTile(title: 'My plan', sub: '', icon: 'calendar', colour: VisualTile.plan, status: st, onTap: () {}))));
      expect(find.bySemanticsLabel(RegExp(switch (st) { TileStatus.empty => 'nothing yet', TileStatus.some => 'something here', TileStatus.fresh => 'something new' })), findsOneWidget);
    }
  });

  testWidgets('the gear turns and comes back', (tester) async {
    await tester.pumpWidget(_app(BRoundButton(icon: 'gear', label: 'Settings', onTap: () {})));
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pump(const Duration(milliseconds: 500));
    final r = tester.widgetList<Transform>(find.descendant(of: find.byType(BRoundButton), matching: find.byType(Transform))).last;
    expect(r.transform.isIdentity(), isTrue);
  });
}
