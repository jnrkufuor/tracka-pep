import 'package:material_ui/material_ui.dart';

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
class ReelsRow extends StatelessWidget {
  const ReelsRow({super.key, required this.title, required this.posts, this.onSeeAll, this.link = 'See all'});

  /// The link's words ("Feed" on Pitchside, Stage 7c).
  final String link;

  final String title;
  final List<FeedPost> posts;

  /// "See all". Null: opens the feed with these posts.
  final VoidCallback? onSeeAll;

  /// About 45% of the screen wide (Stage 7c), 9:16 tall.
  static double widthOf(BuildContext context) => (MediaQuery.sizeOf(context).width * .45).clamp(140.0, 260.0);
  static double heightOf(BuildContext context) => widthOf(context) * 16 / 9;

  @override
  Widget build(BuildContext context) {
    void open(int i) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => FeedScreen(posts: posts, startAt: i)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BLab(title, link: link, onLink: onSeeAll ?? () => open(0)),
      const SizedBox(height: 10),
      SizedBox(
        height: heightOf(context),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: posts.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => ReelCard(post: posts[i], onTap: () => open(i)),
        ),
      ),
    ]);
  }
}

/// One tall video card in a [ReelsRow].
class ReelCard extends StatelessWidget {
  const ReelCard({super.key, required this.post, required this.onTap});

  final FeedPost post;
  final VoidCallback onTap;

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
                    : Image.network(p.thumbnailUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
              ),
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
                    const TIcon('heart', size: 13, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(respect, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white, shadows: _shadow)),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: context.accent.main, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
                      child: Text(initial, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Tk.bg)),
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
