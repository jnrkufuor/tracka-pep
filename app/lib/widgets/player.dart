import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../api/models.dart' show Moment;
import '../theme/theme.dart';
import 'ds.dart';

/// The video's slider (Stage 7c): drag or tap anywhere on it to move through
/// the clip, with the time so far and the length either side. Pep's moments
/// sit on the track as dots you can tap (lime = went well, gold = work on).
///
/// Why a real slider: a thin line with a 2 px playhead was hard to hit and
/// gave no sense of where you were. A thick track with a round thumb is the
/// control people already know from every other video app.
class VideoScrubber extends StatefulWidget {
  const VideoScrubber({super.key, required this.controller, this.moments = const [], this.onLight = false});

  final VideoPlayerController controller;
  final List<Moment> moments;

  /// Drawn over the video itself (the feed): white, with a soft shadow.
  final bool onLight;

  @override
  State<VideoScrubber> createState() => _VideoScrubberState();
}

class _VideoScrubberState extends State<VideoScrubber> {
  double? _dragging; // seconds, while the thumb is held

  static String _t(double s) {
    final m = s ~/ 60;
    final r = (s % 60).floor().toString().padLeft(2, '0');
    return '$m:$r';
  }

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: widget.controller,
      builder: (context, v, _) {
        final total = v.duration.inMilliseconds / 1000;
        final now = _dragging ?? v.position.inMilliseconds / 1000;
        final text = TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          fontFeatures: const [FontFeature.tabularFigures()],
          shadows: widget.onLight ? const [Shadow(color: Color(0x99000000), blurRadius: 6)] : null,
        );
        return Row(children: [
          Text(_t(now.clamp(0, total)), style: text),
          Expanded(
            child: Stack(alignment: Alignment.center, children: [
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 5,
                  activeTrackColor: a.main,
                  inactiveTrackColor: const Color(0x40FFFFFF),
                  thumbColor: Colors.white,
                  overlayColor: a.main.withValues(alpha: .18),
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
                ),
                child: Slider(
                  value: total <= 0 ? 0 : now.clamp(0, total),
                  max: total <= 0 ? 1 : total,
                  onChangeStart: (x) => setState(() => _dragging = x),
                  onChanged: (x) => setState(() => _dragging = x),
                  onChangeEnd: (x) async {
                    await widget.controller.seekTo(Duration(milliseconds: (x * 1000).round()));
                    if (mounted) setState(() => _dragging = null);
                  },
                ),
              ),
              if (total > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: false,
                    child: LayoutBuilder(
                      builder: (context, box) => Stack(children: [
                        for (final m in widget.moments)
                          Positioned(
                            // The slider leaves 20 px either side for its thumb.
                            left: 20 + (box.maxWidth - 40) * (m.atSeconds / total).clamp(0, 1) - 5,
                            top: box.maxHeight / 2 - 13,
                            child: GestureDetector(
                              onTap: () => widget.controller.seekTo(Duration(milliseconds: (m.atSeconds * 1000).round())),
                              child: Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(color: m.good ? a.main : Tk.gold, shape: BoxShape.circle, border: Border.all(color: Tk.bg, width: 2)),
                              ),
                            ),
                          ),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
          Text(_t(total), style: text),
        ]);
      },
    );
  }
}

/// The video's frame (Stage 7c), the same size before and after the video
/// loads, so the words under it never jump down. While it loads: the cover
/// (when there is one) under a shimmer, like Home's loading cards. Loaded:
/// the video fitted inside, tap anywhere to play or pause, a big glass play
/// button while paused, and the slider underneath.
class VideoFrame extends StatelessWidget {
  const VideoFrame({super.key, required this.controller, this.cover, this.moments = const [], this.failed});

  final VideoPlayerController? controller;
  final String? cover;
  final List<Moment> moments;

  /// Shown in place of the video when it won't play.
  final Widget? failed;

  /// Tall clips get a tall frame, but never more than 62% of the screen.
  static double heightFor(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return (size.width - 32) * 16 / 9 > size.height * .62 ? size.height * .62 : (size.width - 32) * 16 / 9;
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final h = heightFor(context);
    final ready = c != null && c.value.isInitialized;
    return Column(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(Tk.rCard),
        child: SizedBox(
          height: h,
          width: double.infinity,
          child: ColoredBox(
            color: Colors.black,
            child: failed != null && !ready
                ? failed!
                : !ready
                    ? Stack(fit: StackFit.expand, children: [
                        if (cover != null) Image.network(cover!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                        Opacity(opacity: cover != null ? .55 : 1, child: Skeleton(height: h, radius: 0)),
                      ])
                    : GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => c.value.isPlaying ? c.pause() : c.play(),
                        child: Stack(fit: StackFit.expand, children: [
                          Center(child: AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c))),
                          ValueListenableBuilder<VideoPlayerValue>(
                            valueListenable: c,
                            builder: (_, v, __) => AnimatedOpacity(
                              opacity: v.isPlaying ? 0 : 1,
                              duration: const Duration(milliseconds: 150),
                              child: const Center(
                                child: Glass(strong: true, child: SizedBox(width: 64, height: 64, child: Center(child: TIcon('play', size: 24, color: Colors.white)))),
                              ),
                            ),
                          ),
                        ]),
                      ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      SizedBox(
        height: 44,
        child: ready ? VideoScrubber(controller: c, moments: moments) : const SizedBox(),
      ),
    ]);
  }
}
