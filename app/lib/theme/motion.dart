import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Motion tokens: how long things take and how they ease.
///
/// Concept: motion explains a change (where a sheet came from, that a tap
/// landed); it never carries information on its own. So every animation must
/// still make sense when it is switched off. Some people get dizzy or
/// distracted by movement; phones let them turn it off ("reduce motion" /
/// "remove animations"), and Tracka also has its own switch in
/// Settings › Accessibility. Both end up in [Motion.reduced].
/// The full list per screen is the "Motion, screen by screen" board on the
/// design canvas. See docs/handbook/09-mobile-and-web-apps.md, "Motion and reduce motion".
class Motion {
  Motion._();

  // Durations (match the canvas's motion spec).
  static const press = Duration(milliseconds: 120); // button shrinks to 97%
  static const pop = Duration(milliseconds: 200); // a chip you picked
  static const toastIn = Duration(milliseconds: 270);
  static const select = Duration(milliseconds: 310); // chips, tabs
  static const sheet = Duration(milliseconds: 360);
  static const enter = Duration(milliseconds: 390); // every screen's content
  static const toggle = Duration(milliseconds: 400); // switches
  static const morph = Duration(milliseconds: 500); // the Feed button folding
  static const fill = Duration(milliseconds: 680); // bars, count-ups
  static const toastStay = Duration(seconds: 4);
  static const pulse = Duration(milliseconds: 1600); // loading shapes

  // Stage 7f pacing pass (owner: "let them breathe, like Airbnb"): every
  // transition about 12% longer than the first pass; the tap tier is
  // unchanged, so touching something still answers at once.
  // Stage 7f: the four TIERS every animation picks from (the motion brief:
  // small feedback 100-150 ms, components 180-250, screens 250-350, big
  // spatial moves 300-450). Pick by how far things move and how much of the
  // screen changes, not by taste: bigger change, a little longer.
  static const tap = Duration(milliseconds: 120); // a press, a tick, a heart
  static const component = Duration(milliseconds: 250); // a chip, a tile, a fade between states
  static const screen = Duration(milliseconds: 340); // a page or sheet arriving
  static const spatial = Duration(milliseconds: 450); // a card growing into a page, the card flip
  static const exit = Duration(milliseconds: 245); // leaving is quicker than arriving

  // Easing: ease-out for things arriving, ease-in-out for things changing.
  // Stage 7f pacing pass: a longer, softer landing than easeOutCubic (the
  // last tenth of the move takes a little longer), so things settle
  // instead of stopping. Same start speed, so a tap still answers at once.
  static const arrive = Cubic(.22, 1, .36, 1);
  static const change = Cubic(.45, 0, .2, 1); // in-out, with a longer settle

  /// Things leaving: they speed up as they go (and go quicker than they came).
  static const leave = Curves.easeInCubic;

  /// Big moves (a card into a page, a sheet): a fast start that settles very
  /// softly. Material's "emphasized decelerate" curve.
  static const emphasized = Cubic(.05, .7, .1, 1);

  /// The app's own "reduce motion" switch. Set from the player's settings
  /// (AppState) so widgets don't need to know where it comes from.
  static bool appSetting = false;

  /// True when either the phone or Tracka's setting asks for less motion.
  static bool reduced(BuildContext context) =>
      appSetting || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  /// [d], or no time at all when motion is reduced. Use for any one-off
  /// animation: the change still happens, it just happens at once.
  static Duration of(BuildContext context, Duration d) => reduced(context) ? Duration.zero : d;

  /// Runs [c] to [to] on a [spring], carrying the finger's [velocity] (a
  /// drag let go mid-swipe keeps its speed). Reduced motion: jumps there.
  static TickerFuture springTo(BuildContext context, AnimationController c, double to, {SpringDescription spring = MotionSprings.settle, double velocity = 0}) {
    if (reduced(context)) {
      c.value = to;
      return TickerFuture.complete();
    }
    return c.animateWith(SpringSimulation(spring, c.value, to, velocity, tolerance: const Tolerance(distance: .001, velocity: .01)));
  }
}

/// Springs (Stage 7f). Concept: a SPRING animation has no fixed duration; it
/// moves like a weight on a spring, so it can start from wherever a finger
/// left it, at the finger's speed, and still settle naturally. The DAMPING
/// RATIO says how it settles: 1 settles with no overshoot (what Tracka uses
/// for most things, the brief asks for no bouncing), below 1 overshoots a
/// little. Stiffness is how quick: higher, snappier.
class MotionSprings {
  MotionSprings._();

  /// A press letting go: quick, no overshoot.
  static const press = SpringDescription(mass: 1, stiffness: 900, damping: 60); // ratio 1.0

  /// Most things settling into place (sheets, drags, tiles): soft, no overshoot.
  static const settle = SpringDescription(mass: 1, stiffness: 330, damping: 36.3); // ratio 1.0 (pacing pass: a touch slower)

  /// The player card turning over: heavier, with the faintest settle.
  static const card = SpringDescription(mass: 1, stiffness: 150, damping: 22); // ratio 0.9
}

/// Haptics (Stage 7f): what a tap FEELS like, always paired with something
/// you can see, never instead of it. Three kinds only, so they keep a
/// meaning: [tick] for picking something, [confirm] for doing something,
/// [success] for finishing something. Off with Tracka's reduce-motion switch.
class Haptic {
  Haptic._();

  /// Settings › Accessibility › Vibrate on tap. Off by default (Stage 7f:
  /// a buzz on every tap is not for everyone), and never with Less motion.
  static bool enabled = false;

  static bool get _on => enabled && !Motion.appSetting;

  /// Picking: a chip, a tab, a day, a position.
  static void tick() {
    if (_on) HapticFeedback.selectionClick();
  }

  /// Doing: saving, following, liking, opening the + menu.
  static void confirm() {
    if (_on) HapticFeedback.lightImpact();
  }

  /// Finishing: a session done, a new best, a badge.
  static void success() {
    if (_on) HapticFeedback.mediumImpact();
  }
}

/// Moments worth a small celebration (Stage 7f): Pep listens and hops once.
/// Lives here, not in the Pep widget, so app state can raise one without
/// knowing about widgets.
class Moments {
  Moments._();

  static final cheers = ValueNotifier<int>(0);

  /// Something real was finished: a session logged, Pep's feedback arrived,
  /// a new best. Every Pep on screen hops once, with a firm haptic.
  static void cheer() {
    cheers.value++;
    Haptic.success();
  }
}
