import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import '../widgets/midnight.dart';

/// The splash: Tracka Midnight, "Living Neon" (approved design, Stage 7i).
///
/// Pure black, the Tracka mark perfectly still in the middle, light moving
/// slowly inside it, and a small ring near the bottom while the app checks
/// for a saved login ([AppState.start]). Nothing else: no words, no zoom, no
/// bounce. Always lime, whatever main colour the player picked: the logo is
/// the brand, not a setting.
///
/// What the splash does NOT do (concept: NEVER WAIT FOR AN ANIMATION):
/// * decide when to leave. [TrackaApp] swaps it out the moment
///   [AppState.stage] moves on, even halfway through a loop. A fast phone
///   sees it for a blink; a slow network sees the four-second loop repeat,
///   seamlessly, for as long as it takes.
/// * run when no one sees it. The one controller stops when the app goes to
///   the background and is disposed with the screen. A normal resume never
///   shows it again (the stage doesn't go back to `starting`).
///
/// It starts where the phone's own launch screen leaves off: the native
/// launch (black, the same lime mark in the same place, set up by
/// tool/setup_platforms.sh) hands over to this first frame without a jump.
///
/// Reduce motion (the phone's setting): a still mark, a still ring, and the
/// words "Loading Tracka" for screen readers.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _c = AnimationController(vsync: this, duration: Midnight.loop);
  bool _still = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = Motion.reduced(context);
    _run();
  }

  void _run() {
    if (_still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // Offscreen: no frames. Back: carry on from where it was.
    if (s == AppLifecycleState.resumed) {
      _run();
    } else {
      _c.stop(canceled: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final w = mq.size.width, h = mq.size.height;
    // The ring sits at 90.28% of the height, but never under the gesture bar.
    final ringScale = math.min(w, 480) / 360;
    final ringY = math.min(h * 0.9028, h - mq.padding.bottom - 24 * ringScale);
    return ColoredBox(
      color: const Color(0xFF000000),
      child: Semantics(
        label: 'Loading Tracka',
        liveRegion: true,
        child: Stack(children: [
          Center(child: MidnightMark(phase: _c, width: Midnight.markWidth(w))),
          Positioned(
            left: 0,
            right: 0,
            top: ringY - 10 * ringScale,
            child: Center(child: MidnightRing(phase: _c, scale: ringScale)),
          ),
        ]),
      ),
    );
  }
}
