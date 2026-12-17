import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Tracka's switch (Stage 7f): the knob slides on a spring, stretches a
/// little while you hold it, and the track fills with your colour when it's
/// on. Drop-in for Flutter's [Switch].
class TSwitch extends StatefulWidget {
  const TSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<TSwitch> createState() => _TSwitchState();
}

class _TSwitchState extends State<TSwitch> with SingleTickerProviderStateMixin {
  late final AnimationController _x = AnimationController.unbounded(vsync: this, value: widget.value ? 1 : 0);
  bool _held = false;

  // The same size as the switch it replaces (BSwitch).
  static const _w = 48.0;
  static const _h = 28.0;
  static const _knob = 22.0;

  @override
  void didUpdateWidget(TSwitch old) {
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
                  // Held: the knob stretches sideways a little.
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
                        child: DecoratedBox(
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
