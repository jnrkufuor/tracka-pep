import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'loopy_icons.g.dart' show trackaMarkSvgBody;

/// Tracka Midnight, "Living Neon": the splash's moving light (approved design,
/// Stage 7i). The mark never moves; only the colour inside it does, and a
/// small ring at the bottom says "still loading".
///
/// The motion is a port of the design's reference renderer (alive.cjs), so
/// the numbers below are the design's, not tuning. Everything happens in ONE
/// 184 x 196 box (the mark's own coordinates), scaled once to the screen.
///
/// Concepts (handbook chapter 09, exercise 80):
/// * PERIODIC MOTION LOOPS FOR FREE. Every position is cos/sin of a = 2πp,
///   p going 0→1 over four seconds. sin(2a), cos(a) and 3a all return to
///   where they started when p wraps, so the loop has no seam to hide.
/// * PAINT, DON'T REBUILD. The painters listen to the animation themselves
///   (`repaint:`), so each frame skips build and layout entirely, and a
///   RepaintBoundary keeps the redraw to the mark and the ring. The logo's
///   outline is parsed once and kept ([markPath]).
/// * CLIP ONCE. The design paints lime, then three soft radial glows, then
///   masks the lot by the logo. Clipping to the logo first gives the same
///   picture with no offscreen layer, which matters on low-end Android.
class Midnight {
  Midnight._();

  /// One loop. Never stretched to "finish": the app leaves when it's ready.
  static const loop = Duration(seconds: 4);

  static const lime = Color(0xFFE5FF00);
  static const track = Color(0xFF282E09);

  /// The mark's box (the design's local coordinates).
  static const box = Size(184, 196);

  /// The three glows at phase p (0..1): centre, radius, colour, in box units.
  static List<({Offset centre, double radius, Color colour})> glows(double p) {
    final a = 2 * math.pi * p;
    return [
      (centre: Offset(92 + 86 * math.cos(a), 98 + 91 * math.sin(a)), radius: 152, colour: const Color(0xFF8BE500)),
      (centre: Offset(92 + 74 * math.sin(2 * a), 98 + 92 * math.cos(a)), radius: 115, colour: const Color(0xFFBDFF00)),
      (centre: Offset(92 - 72 * math.cos(a), 98 - 74 * math.sin(a)), radius: 95, colour: const Color(0xFFFAFF81)),
    ];
  }

  /// The ring's arc at phase p: where it starts and how far it goes (radians,
  /// clockwise from the positive x axis). It means "waiting", never a percentage.
  static ({double start, double sweep}) arc(double p) {
    final a = 2 * math.pi * p;
    return (start: 3 * a - 0.55 * math.sin(3 * a), sweep: 2.8 + 1.5 * math.sin(3 * a));
  }

  /// The mark's width on a screen [width] wide: 184/720 of the phone, at most
  /// 128 on tablets. Height keeps the 184:196 box.
  static double markWidth(double width) => math.min(width * 184 / 720, 128);

  static Path? _path;

  /// The Tracka mark's outline in box units, from the same SVG the rest of the
  /// app draws (`trackaMarkSvgBody`, made by scripts/build_brand.py), placed
  /// the way the design places it: (0, 0.53), 184 x 194.94.
  static Path get markPath => _path ??= _parse(trackaMarkSvgBody)
      .transform(Float64List.fromList([184 / 185, 0, 0, 0, 0, 194.94 / 196, 0, 0, 0, 0, 1, 0, 0, 0.53, 0, 1]));

  /// The mark's two circles and one path. A tiny reader for the commands the
  /// mark uses (M, L, Q, C, Z): the brand script writes absolute ones only.
  static Path _parse(String svg) {
    final out = Path()..fillType = PathFillType.nonZero;
    for (final m in RegExp(r'<circle cx="([\d.]+)" cy="([\d.]+)" r="([\d.]+)"').allMatches(svg)) {
      out.addOval(Rect.fromCircle(center: Offset(double.parse(m[1]!), double.parse(m[2]!)), radius: double.parse(m[3]!)));
    }
    final d = RegExp(r' d="([^"]+)"').firstMatch(svg)![1]!;
    final tokens = RegExp(r'[MLQCZ]|-?[\d.]+').allMatches(d).map((m) => m[0]!).toList();
    var i = 0;
    double n() => double.parse(tokens[i++]);
    final p = Path();
    while (i < tokens.length) {
      switch (tokens[i++]) {
        case 'M':
          p.moveTo(n(), n());
        case 'L':
          p.lineTo(n(), n());
        case 'Q':
          p.quadraticBezierTo(n(), n(), n(), n());
        case 'C':
          p.cubicTo(n(), n(), n(), n(), n(), n());
        case 'Z':
          p.close();
      }
    }
    out.addPath(p, Offset.zero);
    return out;
  }
}

/// The mark with the living light inside it. [phase] is the splash's single
/// repeating controller (0..1); a stopped one gives a still mark.
class MidnightMark extends StatelessWidget {
  const MidnightMark({super.key, required this.phase, required this.width});

  final Animation<double> phase;
  final double width;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size(width, width * Midnight.box.height / Midnight.box.width),
          painter: _MarkPainter(phase),
        ),
      );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.phase) : super(repaint: phase);

  final Animation<double> phase;
  final _fill = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / Midnight.box.width;
    canvas.save();
    canvas.scale(s);
    canvas.clipPath(Midnight.markPath);
    final r = Offset.zero & Midnight.box;
    canvas.drawRect(r, _fill..shader = null..color = Midnight.lime);
    for (final g in Midnight.glows(phase.value)) {
      _fill.shader = RadialGradient(
        colors: [g.colour, g.colour.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: g.centre, radius: g.radius));
      canvas.drawRect(r, _fill);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.phase != phase;
}

/// The small loading ring: a dark track and a lime arc that breathes as it
/// turns. [scale] is 1 on a 360-wide phone (radius 8, stroke 2).
class MidnightRing extends StatelessWidget {
  const MidnightRing({super.key, required this.phase, this.scale = 1});

  final Animation<double> phase;
  final double scale;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(size: Size.square(20 * scale), painter: _RingPainter(phase, scale)),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.phase, this.scale) : super(repaint: phase);

  final Animation<double> phase;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: c, radius: 8 * scale);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * scale
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, 8 * scale, pen..color = Midnight.track);
    final a = Midnight.arc(phase.value);
    canvas.drawArc(rect, a.start, a.sweep, false, pen..color = Midnight.lime);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.phase != phase || old.scale != scale;
}
