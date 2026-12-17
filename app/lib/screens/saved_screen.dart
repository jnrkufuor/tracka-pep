import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/ds.dart';
import 'feed_screens.dart' show FeedScreen;

/// Saved (UX spec v1.1 §8, §9): the posts you saved on Pitchside, two per
/// row, newest first. One list, reached from Pitchside's header, Me ›
/// Activity and Home's Saved card. It reads GET /v1/saved (Stage 1), which
/// checks every post against the feed's rules again, so a post that was taken
/// down or that you may no longer see drops out by itself.
///
/// Tap one to watch it in the feed player; un-save it there (the same button
/// you saved it with). Nothing here is public: only you see what you saved.
class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  List<FeedPost>? posts;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await context.read<AppState>().api.saved();
      if (mounted) setState(() => posts = p);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  void _open(int i) => openPage<void>(context, FeedScreen(posts: posts, startAt: i)).then((_) => _load()); // un-saved in the player: it leaves the list

  @override
  Widget build(BuildContext context) {
    final p = posts;
    return BPage(
      eyebrow: 'Pitchside',
      title: 'Saved',
      sub: 'Videos you saved to watch again. Only you can see this list.',
      children: [
        if (failed)
          StateView.error(onRetry: () {
            setState(() => failed = false);
            _load();
          })
        else if (p == null)
          const Skeleton(height: 240)
        else if (p.isEmpty)
          EmptyState(
            icon: 'bookmark',
            title: 'Nothing saved yet',
            message: 'Tap Save on a video in the feed and it waits for you here. Only you see what you saved.',
            actionLabel: 'Open the feed',
            onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FeedScreen())),
          )
        else
          LayoutBuilder(builder: (context, box) {
            final w = (box.maxWidth - 10) / 2;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final (i, post) in p.indexed) SizedBox(width: w, child: SavedTile(post: post, onTap: () => _open(i))),
            ]);
          }),
      ],
    );
  }
}

/// One saved post: the thumbnail, who posted it and the caption.
class SavedTile extends StatelessWidget {
  const SavedTile({super.key, required this.post, required this.onTap});

  final FeedPost post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        semanticLabel: 'Saved video by ${post.author.shirtName}',
        child: BThumb(url: post.thumbnailUrl, height: 230, children: [
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(post.author.shirtName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 13, color: Colors.white)),
              if (post.caption.isNotEmpty)
                Text(post.caption, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.3, color: Color(0xE6FFFFFF))),
            ]),
          ),
        ]),
      );
}
