import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Liquid glass (Stage 7f): glass that BENDS what's behind it, not just
/// blurs it. Near the rim the picture is pulled in like through a thick
/// lens, the colours split a touch, and a lit edge runs round the top-left;
/// the middle stays clear. Used for Tracka's glass buttons, icon buttons,
/// the positions on the pitch, the switches' knobs and the floating search.
///
/// How: a fragment shader (shaders/liquid_glass.frag) used as a BACKDROP
/// filter. It needs Impeller, Flutter's newer graphics engine (on by default
/// on Android and iPhone). Where it isn't available (older phones on the old
/// engine, tests, the web) the glass falls back to the soft blur it had
/// before, so nothing breaks. Handbook chapter 09, exercise 56.
class LiquidGlass extends StatefulWidget {
  const LiquidGlass({super.key, required this.child, this.radius = 999, this.depth = 1, this.tint = .5, this.fallback});

  final Widget child;

  /// Corner radius (999: a pill or a circle).
  final double radius;

  /// How strongly the bevel bends (0-1).
  final double depth;

  /// How much white it adds (0-1): a touch more on busy photos.
  final double tint;

  /// What to draw without the shader; by default [LiquidGlass.lite].
  final Widget Function(Widget child)? fallback;

  static ui.FragmentProgram? _program;

  /// Whether the real liquid glass is on (the shader loaded).
  static bool get ready => _program != null;

  /// Load the shader once, at start-up. Quietly does nothing where shader
  /// filters aren't supported.
  static Future<void> load() async {
    try {
      if (!ui.ImageFilter.isShaderFilterSupported) return;
      _program = await ui.FragmentProgram.fromAsset('shaders/liquid_glass.frag');
    } catch (_) {
      _program = null;
    }
  }

  /// The light version, for phones without the shader (Stage 7f refinement):
  /// a light blur (shared with the other glass on screen), a clear middle,
  /// and a lit hairline only on the top-left of the rim instead of an even
  /// white border. It can't bend what's behind; it gets the light right.
  static Widget lite(Widget child, {double radius = 999}) {
    final shape = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter.grouped(
        filter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
        child: CustomPaint(
          foregroundPainter: GlassRimPainter(radius: radius),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: shape,
              // Thickness: lighter just inside the top, darker just inside the bottom.
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x14FFFFFF), Color(0x03FFFFFF), Color(0x00FFFFFF), Color(0x14000000)],
                stops: [0, .28, .7, 1],
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  State<LiquidGlass> createState() => _LiquidGlassState();
}

class _LiquidGlassState extends State<LiquidGlass> with SingleTickerProviderStateMixin {
  /// 0 at rest, 1 while a finger is on it: the glass bends a little more and
  /// its highlight brightens and swings (in the tap tier, out more softly).
  late final AnimationController _press = AnimationController(vsync: this, duration: Motion.tap, reverseDuration: Motion.component);

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _down() {
    if (!Motion.reduced(context)) _press.animateTo(1, curve: Motion.arrive);
  }

  void _up() {
    if (_press.value > 0) _press.animateBack(0, curve: Motion.arrive);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final program = LiquidGlass._program;
    if (program == null) return w.fallback?.call(w.child) ?? LiquidGlass.lite(w.child, radius: w.radius);
    // Repaint when anything that moves the glass on screen moves: the page
    // scrolling (both ways), page transitions, and the press.
    final route = ModalRoute.of(context);
    final watch = <Listenable>[
      _press,
      if (Scrollable.maybeOf(context, axis: Axis.vertical)?.position case final p?) p,
      if (Scrollable.maybeOf(context, axis: Axis.horizontal)?.position case final p?) p,
      if (route?.animation case final a?) a,
      if (route?.secondaryAnimation case final a?) a,
    ];
    // Listener only watches the finger; the tap still goes to the button.
    return Listener(
      onPointerDown: (_) => _down(),
      onPointerUp: (_) => _up(),
      onPointerCancel: (_) => _up(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(w.radius),
        child: _LiquidLayer(
          program: program,
          radius: w.radius,
          depth: w.depth,
          tint: w.tint,
          press: _press,
          dpr: MediaQuery.devicePixelRatioOf(context),
          watch: watch,
          child: w.child,
        ),
      ),
    );
  }
}

/// The lit hairline of the light version: bright on the top-left of the
/// rim, fading to nothing by the middle, a faint touch on the far edge.
class GlassRimPainter extends CustomPainter {
  const GlassRimPainter({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(r.deflate(.4), Radius.circular(radius.clamp(0, size.shortestSide / 2)));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x8CFFFFFF), Color(0x1AFFFFFF), Color(0x00FFFFFF), Color(0x14FFFFFF)],
        stops: [0, .35, .6, 1],
      ).createShader(r);
    canvas.drawRRect(rr, paint);
  }

  @override
  bool shouldRepaint(GlassRimPainter old) => old.radius != radius;
}

class _LiquidLayer extends SingleChildRenderObjectWidget {
  const _LiquidLayer({required this.program, required this.radius, required this.depth, required this.tint, required this.press, required this.dpr, required this.watch, super.child});

  final ui.FragmentProgram program;
  final double radius;
  final double depth;
  final double tint;
  final Animation<double> press;
  final double dpr;
  final List<Listenable> watch;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLiquid(program, radius, depth, tint, dpr, watch)..press = press;


  @override
  void updateRenderObject(BuildContext context, _RenderLiquid r) {
    r
      ..radius = radius
      ..bend = depth
      ..tint = tint
      ..press = press
      ..dpr = dpr
      ..watch = watch;
    r.markNeedsPaint();
  }
}

/// Draws the child over a backdrop layer whose filter is the lens shader,
/// told exactly where on screen the glass is (in pixels) on every paint.
class _RenderLiquid extends RenderProxyBox {
  _RenderLiquid(ui.FragmentProgram program, this.radius, this.bend, this.tint, this.dpr, List<Listenable> watch)
      : _shader = program.fragmentShader(),
        _watch = watch;

  final ui.FragmentShader _shader;
  double radius;

  /// How strongly it bends (RenderObject already has a `depth`: its place in the tree).
  double bend;
  double tint;
  double dpr;
  Animation<double>? press;
  List<Listenable> _watch;

  set watch(List<Listenable> next) {
    if (attached) {
      for (final l in _watch) {
        l.removeListener(markNeedsPaint);
      }
      for (final l in next) {
        l.addListener(markNeedsPaint);
      }
    }
    _watch = next;
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    for (final l in _watch) {
      l.addListener(markNeedsPaint);
    }
  }

  @override
  void detach() {
    for (final l in _watch) {
      l.removeListener(markNeedsPaint);
    }
    super.detach();
  }

  @override
  void dispose() {
    _shader.dispose();
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final at = localToGlobal(Offset.zero) * dpr;
    // Uniforms 0-1 (the input's size) are set by the engine.
    _shader
      ..setFloat(2, at.dx)
      ..setFloat(3, at.dy)
      ..setFloat(4, size.width * dpr)
      ..setFloat(5, size.height * dpr)
      ..setFloat(6, radius * dpr)
      ..setFloat(7, bend)
      ..setFloat(8, tint)
      ..setFloat(9, press?.value ?? 0)
      ..setFloat(10, dpr);
    final l = (layer as BackdropFilterLayer?) ?? BackdropFilterLayer();
    l.filter = ui.ImageFilter.shader(_shader);
    layer = l;
    context.pushLayer(l, super.paint, offset);
  }
}

/// A switch whose knob is a drop of liquid glass (Stage 7f): it slides on a
/// spring, stretches a little while you hold it, and the track fills with
/// your colour when it's on. Drop-in for Flutter's [Switch].
class LiquidSwitch extends StatefulWidget {
  const LiquidSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<LiquidSwitch> createState() => _LiquidSwitchState();
}

class _LiquidSwitchState extends State<LiquidSwitch> with SingleTickerProviderStateMixin {
  late final AnimationController _x = AnimationController.unbounded(vsync: this, value: widget.value ? 1 : 0);
  bool _held = false;

  // The same size as the switch it replaces (BSwitch).
  static const _w = 48.0;
  static const _h = 28.0;
  static const _knob = 22.0;

  @override
  void didUpdateWidget(LiquidSwitch old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) Motion.springTo(context, _x, widget.value ? 1 : 0, spring: MotionSprings.settle);
  }

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  void _toggle() {
    final f = widget.onChanged;
    if (f == null) return;
    Haptic.tick();
    f(!widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final on = widget.onChanged != null;
    return Semantics(
      toggled: widget.value,
      enabled: on,
      onTap: on ? _toggle : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggle,
        onTapDown: (_) => setState(() => _held = true),
        onTapUp: (_) => setState(() => _held = false),
        onTapCancel: () => setState(() => _held = false),
        child: Opacity(
          opacity: on ? 1 : .45,
          child: SizedBox(
            width: _w,
            height: _h,
            child: Center(
              child: AnimatedBuilder(
                animation: _x,
                builder: (_, __) {
                  final t = _x.value.clamp(0.0, 1.0);
                  // Held: the drop stretches sideways, like liquid.
                  final kw = _knob + (_held ? 6 : 0);
                  final left = 3 + t * (_w - kw - 6);
                  return SizedBox(
                    width: _w,
                    height: _h,
                    child: Stack(clipBehavior: Clip.none, children: [
                      // The track fills with your colour as the knob moves.
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color.lerp(const Color(0xFF2A2A2A), a.main, t),
                            borderRadius: BorderRadius.circular(_h),
                          ),
                        ),
                      ),
                      AnimatedPositioned(
                        duration: Motion.of(context, Motion.tap),
                        curve: Motion.arrive,
                        left: left,
                        top: (_h - _knob) / 2,
                        width: kw,
                        height: _knob,
                        // At rest a solid white knob; while you hold it or
                        // it slides, it turns into a drop of liquid glass
                        // you can see the track through (like iOS 26).
                        child: (_held || (t > .02 && t < .98)) && LiquidGlass.ready
                            ? const LiquidGlass(tint: .35, child: SizedBox.expand())
                            : DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Color.lerp(const Color(0xFF8A8F80), a.on, t),
                                  borderRadius: BorderRadius.circular(_knob),
                                ),
                              ),
                      ),
                    ]),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
