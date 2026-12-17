import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../api/models.dart';
import '../screens/feed_screens.dart' show FeedScreen, showPostMenu;
import '../theme/theme.dart';
import 'board.dart' show BLab;
import 'ds.dart';

/// A row of videos you swipe sideways, like the Reels row in other social
/// apps: tall 9:16 cards with the video's own picture, who posted it, and
/// how much respect it got. Videos come first; words stay small.
///
/// Why a row and not one big card: one hero shows one video, and a player
/// scrolling Pitchside or Home wants to *see* that there is more. A row says
/// "there's plenty here" at a glance, and every card opens the feed at that
/// video. Concept: a HORIZONTAL CAROUSEL (handbook chapter 09, exercise 37).
///
/// The "…" button opens the same menu as the feed (save, report, take your
/// own post down), so it is never a dead control.
class ReelsRow extends StatefulWidget {
  const ReelsRow({super.key, required this.title, required this.posts, this.onSeeAll, this.link = 'See all', this.isFeed = true});

  /// These videos come from the feed (open them in the full feed). Saved
  /// videos are only yours, so they open as their own list.
  final bool isFeed;

  /// The link's words ("Feed" on Pitchside, Stage 7c).
  final String link;

  final String title;
  final List<FeedPost> posts;

  /// "See all". Null: opens the feed with these posts.
  final VoidCallback? onSeeAll;

  /// About 45% of the screen wide (Stage 7c), 9:16 tall.
  static double widthOf(BuildContext context) => (MediaQuery.sizeOf(context).width * .5).clamp(150.0, 300.0);
  static double heightOf(BuildContext context) => widthOf(context) * 16 / 9;

  @override
  State<ReelsRow> createState() => _ReelsRowState();
}

class _ReelsRowState extends State<ReelsRow> {
  /// Only the card in focus plays its preview (Round 7): the first one until
  /// you scroll, then whichever card has moved to the front.
  final _scroll = ScrollController();
  int _focus = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final step = ReelsRow.widthOf(context) + 10;
      final i = ((_scroll.offset + step * .4) / step).floor().clamp(0, widget.posts.length - 1);
      if (i != _focus) setState(() => _focus = i);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final posts = widget.posts, title = widget.title, link = widget.link, onSeeAll = widget.onSeeAll;
    final heightOf = ReelsRow.heightOf;
    // Stage 7f: a tapped video opens the real feed there, with every feed
    // feature (For you, Following), not a bare list of these videos.
    void open(int i) => openPage<void>(context, FeedScreen(posts: posts, startAt: i, isFeed: widget.isFeed));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BLab(title, link: link, onLink: onSeeAll ?? () => open(0)),
      const SizedBox(height: 10),
      SizedBox(
        height: heightOf(context),
        child: ListView.separated(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: posts.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          // Only the card in focus plays; the rest show their covers.
          itemBuilder: (_, i) => ReelCard(post: posts[i], onTap: () => open(i), preview: i == _focus),
        ),
      ),
    ]);
  }
}

/// One tall video card in a [ReelsRow].
class ReelCard extends StatelessWidget {
  const ReelCard({super.key, required this.post, required this.onTap, this.preview = false});

  final FeedPost post;
  final VoidCallback onTap;

  /// Play the first seconds silently on a loop (Stage 7d).
  final bool preview;

  static const _shadow = [Shadow(color: Color(0x8C000000), blurRadius: 2, offset: Offset(0, 1)), Shadow(color: Color(0x59000000), blurRadius: 10)];

  @override
  Widget build(BuildContext context) {
    final p = post;
    final respect = p.respect >= 1000 ? '${(p.respect / 1000).toStringAsFixed(1)}k' : '${p.respect}';
    final initial = p.author.initials.isEmpty ? '?' : p.author.initials.substring(0, 1);
    return Semantics(
      button: true,
      label: '${p.author.shirtName}. $respect respect. ${p.caption}',
      child: SizedBox(
        width: ReelsRow.widthOf(context),
        child: Pressable(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(fit: StackFit.expand, children: [
              ColoredBox(
                color: Tk.card,
                child: p.thumbnailUrl == null
                    ? const Center(child: TIcon('play', size: 28, color: Tk.muted))
                    : netImage(p.thumbnailUrl!, fit: BoxFit.cover, decodeWidth: 420, errorBuilder: (_, __, ___) => const SizedBox()),
              ),
              if (preview && !Motion.reduced(context)) ReelPreview(url: p.videoUrl),
              // A shade at the top and the bottom only, so the words read and
              // the middle of the picture stays bright.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x59000000), Color(0x00000000), Color(0x00000000), Color(0x99000000)],
                    stops: [0, .25, .6, 1],
                  ),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: Semantics(
                  container: true,
                  button: true,
                  label: 'More',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => showPostMenu(context, p),
                    child: const SizedBox(width: 44, height: 44, child: Center(child: _Dots())),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    TIcon(post.respected ? 'heart-on' : 'heart', size: 13, color: post.respected ? Tk.red : Colors.white),
                    const SizedBox(width: 4),
                    Text(respect, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white, shadows: _shadow)),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    // Round 10: the photo fills the whole circle; the white
                    // ring is drawn ON TOP (foregroundDecoration), so it no
                    // longer pushes the photo in and leaves a coloured gap.
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(color: context.accent.main, shape: BoxShape.circle),
                      foregroundDecoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
                      // An adult's photo (Stage 7d); under 18, initials only (the server decides).
                      child: p.author.photoUrl != null
                          ? SizedBox.expand(child: netImage(p.author.photoUrl!, decodeWidth: 96, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Center(child: Text(initial, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Tk.bg)))))
                          : Text(initial, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Tk.bg)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(p.author.shirtName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 12.5, color: Colors.white, shadows: _shadow)),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Three small dots: the "more" mark (the icon set has none).
class _Dots extends StatelessWidget {
  const _Dots();

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Container(
            width: 4,
            height: 4,
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 3)]),
          ),
        ],
      ]);
}


/// A silent preview of a clip (Stage 7d, round 6): the first [clip] plays
/// [loops] times back to back with no gap, then it rests for [rest] and goes
/// again, so a row of videos feels alive without becoming noise. Concept: PROGRESSIVE ENHANCEMENT. The cover is drawn
/// underneath; if the video can't load (offline, slow, a test), the cover is
/// simply what you see. It never plays with "reduce motion" on.
class ReelPreview extends StatefulWidget {
  const ReelPreview({super.key, required this.url, this.clip = const Duration(milliseconds: 3500), this.loops = 3, this.rest = const Duration(seconds: 4)});

  final String url;
  final Duration clip;
  final int loops;
  final Duration rest;

  /// Off under widget tests (no video plugin there, and no timers left over).
  static bool get enabled => !WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  State<ReelPreview> createState() => _ReelPreviewState();
}

class _ReelPreviewState extends State<ReelPreview> {
  VideoPlayerController? _c;
  Timer? _wait;
  bool _ready = false;
  bool _resting = false;
  bool _seeking = false;
  int _played = 0;

  @override
  void initState() {
    super.initState();
    if (ReelPreview.enabled) _start();
  }

  Future<void> _start() async {
    final c = VideoPlayerController.networkUrl(Uri.parse(widget.url), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    _c = c;
    try {
      await c.initialize();
      await c.setVolume(0);
      c.addListener(_tick);
      await c.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      // Stays on the cover.
    }
  }

  void _tick() {
    final c = _c;
    if (c == null || _resting || _seeking || !c.value.isPlaying) return;
    final end = c.value.duration < widget.clip ? c.value.duration - const Duration(milliseconds: 100) : widget.clip;
    if (c.value.position >= end) {
      _played++;
      if (_played < widget.loops) {
        // Straight back to the start: no pause between these.
        _seeking = true;
        c.seekTo(Duration.zero).whenComplete(() => _seeking = false);
        return;
      }
      _played = 0;
      _resting = true;
      c.pause();
      _wait = Timer(widget.rest, () async {
        if (!mounted || _c == null) return;
        await c.seekTo(Duration.zero);
        _resting = false;
        if (_onScreen) await c.play();
      });
    }
  }

  /// Paused when its tab is hidden or another page covers it.
  bool _onScreen = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Stage 7f: a sheet or menu over Home doesn't stop the preview; only a
    // whole page on top (or another tab) does.
    final on = TickerMode.of(context) && !coveredByPage(context);
    if (on == _onScreen) return;
    _onScreen = on;
    final c = _c;
    if (c == null || !_ready) return;
    if (on && !_resting) {
      c.play();
    } else if (!on) {
      c.pause();
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    _c?.removeListener(_tick);
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (!_ready || c == null) return const SizedBox.shrink();
    return AnimatedOpacity(
      opacity: _resting ? 0 : 1,
      duration: const Duration(milliseconds: 300),
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)),
      ),
    );
  }
}
