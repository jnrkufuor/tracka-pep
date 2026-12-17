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
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({super.key, required this.child, this.radius = 999, this.depth = 1, this.tint = .5, this.fallback});

  final Widget child;

  /// Corner radius (999: a pill or a circle).
  final double radius;

  /// How strongly it bends (0-1).
  final double depth;

  /// How much white it adds (0-1): more on busy photos, less on black.
  final double tint;

  /// What to draw without the shader; by default a light blur.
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

  @override
  Widget build(BuildContext context) {
    final program = _program;
    final shape = BorderRadius.circular(radius);
    if (program == null) {
      return fallback?.call(child) ??
          ClipRRect(
            borderRadius: shape,
            child: BackdropFilter.grouped(
              filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: shape,
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x1FFFFFFF), Color(0x05FFFFFF), Color(0x0DFFFFFF)],
                    stops: [0, .5, 1],
                  ),
                  border: Border.all(color: const Color(0x40FFFFFF), width: .8),
                ),
                child: child,
              ),
            ),
          );
    }
    // Repaint when anything that moves the glass on screen moves: the page
    // scrolling (both ways) and page transitions.
    final route = ModalRoute.of(context);
    final watch = <Listenable>[
      if (Scrollable.maybeOf(context, axis: Axis.vertical)?.position case final p?) p,
      if (Scrollable.maybeOf(context, axis: Axis.horizontal)?.position case final p?) p,
      if (route?.animation case final a?) a,
      if (route?.secondaryAnimation case final a?) a,
    ];
    return ClipRRect(
      borderRadius: shape,
      child: _LiquidLayer(
        program: program,
        radius: radius,
        depth: depth,
        tint: tint,
        dpr: MediaQuery.devicePixelRatioOf(context),
        watch: watch,
        child: child,
      ),
    );
  }
}

class _LiquidLayer extends SingleChildRenderObjectWidget {
  const _LiquidLayer({required this.program, required this.radius, required this.depth, required this.tint, required this.dpr, required this.watch, super.child});

  final ui.FragmentProgram program;
  final double radius;
  final double depth;
  final double tint;
  final double dpr;
  final List<Listenable> watch;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLiquid(program, radius, depth, tint, dpr, watch);


  @override
  void updateRenderObject(BuildContext context, _RenderLiquid r) {
    r
      ..radius = radius
      ..bend = depth
      ..tint = tint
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
      ..setFloat(8, tint);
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
