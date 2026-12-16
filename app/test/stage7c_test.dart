import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracka/api/models.dart' show absUrl;
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/board.dart' show BPepNote, BRoundButton;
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
}
