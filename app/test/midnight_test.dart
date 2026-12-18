import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracka/screens/splash_screen.dart';
import 'package:tracka/widgets/midnight.dart';

/// Tracka Midnight (the splash): the motion is the design's maths, it loops
/// without a seam, it never holds the app back, and reduce motion stills it.
void main() {
  group('the design maths (alive.cjs)', () {
    test('glows at the start of the loop', () {
      final g = Midnight.glows(0);
      expect(g[0].centre, const Offset(178, 98));
      expect(g[1].centre, const Offset(92, 190));
      expect(g[2].centre, const Offset(20, 98));
      expect([for (final x in g) x.radius], [152, 115, 95]);
      expect([for (final x in g) x.colour], const [Color(0xFF8BE500), Color(0xFFBDFF00), Color(0xFFFAFF81)]);
    });

    test('glows a quarter of the way (one second in)', () {
      final g = Midnight.glows(.25);
      expect(g[0].centre.dx, closeTo(92, 1e-9));
      expect(g[0].centre.dy, closeTo(189, 1e-9));
      expect(g[1].centre.dx, closeTo(92, 1e-9)); // sin(π) = 0
      expect(g[2].centre.dy, closeTo(24, 1e-9));
    });

    test('the loop has no seam', () {
      for (final p in [0.0, .13, .5, .87]) {
        final a = Midnight.glows(p), b = Midnight.glows(p + 1);
        for (var i = 0; i < 3; i++) {
          expect((a[i].centre - b[i].centre).distance, lessThan(1e-9));
        }
        final r = Midnight.arc(p), s = Midnight.arc(p + 1);
        expect(((s.start - r.start) / (2 * math.pi)) % 1, anyOf(closeTo(0, 1e-9), closeTo(1, 1e-9)));
        expect(s.sweep, closeTo(r.sweep, 1e-9));
      }
    });

    test('the ring always shows some arc and never a full circle', () {
      for (var i = 0; i < 400; i++) {
        final s = Midnight.arc(i / 400).sweep;
        expect(s, inInclusiveRange(1.3 - 1e-9, 4.3 + 1e-9));
      }
    });

    test('size: 184/720 of the phone, at most 128', () {
      expect(Midnight.markWidth(360), 92);
      expect(Midnight.markWidth(412), closeTo(105.3, .1));
      expect(Midnight.markWidth(1024), 128);
    });

    test('the mark is the brand SVG, placed as the design places it', () {
      final b = Midnight.markPath.getBounds();
      expect(b.left, closeTo(0.5, 1));
      expect(b.right, closeTo(183.5, 1));
      expect(b.top, closeTo(0.53, .1));
      expect(b.bottom, closeTo(194.5, 1.5));
      // Inside the two circles and the body; outside in the gaps.
      expect(Midnight.markPath.contains(const Offset(124, 22)), isTrue);
      expect(Midnight.markPath.contains(const Offset(146, 148)), isTrue);
      expect(Midnight.markPath.contains(const Offset(150, 78)), isTrue);
      expect(Midnight.markPath.contains(const Offset(20, 20)), isFalse);
    });
  });

  Widget host(Widget child, {bool reduce = false}) => MaterialApp(
        home: MediaQuery(data: MediaQueryData(size: const Size(360, 780), disableAnimations: reduce), child: child),
      );

  testWidgets('it keeps moving for as long as loading takes', (tester) async {
    await tester.pumpWidget(host(const SplashScreen()));
    expect(find.byType(MidnightMark), findsOneWidget);
    expect(find.byType(MidnightRing), findsOneWidget);
    expect(find.byType(Text), findsNothing); // no words on the splash
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(tester.hasRunningAnimations, isTrue); // 12.5 s: three loops and still going
    expect(find.bySemanticsLabel('Loading Tracka'), findsOneWidget);
  });

  testWidgets('it leaves the moment the app is ready, mid-loop', (tester) async {
    final ready = ValueNotifier(false);
    await tester.pumpWidget(host(ValueListenableBuilder(
      valueListenable: ready,
      builder: (_, r, __) => r ? const SizedBox(key: ValueKey('next')) : const SplashScreen(),
    )));
    await tester.pump(const Duration(milliseconds: 1300)); // a third of the way through
    ready.value = true;
    await tester.pump();
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.byKey(const ValueKey('next')), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse); // the controller went with it
  });

  testWidgets('reduce motion: a still mark and ring', (tester) async {
    await tester.pumpWidget(host(const SplashScreen(), reduce: true));
    expect(find.byType(MidnightMark), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.bySemanticsLabel('Loading Tracka'), findsOneWidget);
  });

  testWidgets('no frames in the background', (tester) async {
    await tester.pumpWidget(host(const SplashScreen()));
    await tester.pump(const Duration(milliseconds: 300));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('draws on a tablet without growing past 128', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(data: const MediaQueryData(size: Size(1024, 1366)), child: const SplashScreen()),
    ));
    expect(tester.getSize(find.byType(MidnightMark)).width, 128);
  });
}
