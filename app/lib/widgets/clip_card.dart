import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../screens/feed_screens.dart' show PostScreen;
import '../screens/video_screen.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import 'ds.dart';

/// One clip as a card (canvas "1 · Me", Clips tab): the picture with Pep's
/// status on it ("Analysed" in violet once Pep has watched it), then the name,
/// the kind and date, and Pep's one-line note. Clips Pep watched sit on a
/// faint violet card. Two per row in grids, so there's room for the words.
///
/// Press and hold for the clip menu (feedback 8): rename, portfolio, Pitchside,
/// delete. [portfolio] is the current portfolio (ids), when known.
class ClipCard extends StatelessWidget {
  const ClipCard({super.key, required this.video, this.portfolio, this.onChanged, this.width});

  final Video video;
  final List<String>? portfolio;
  final VoidCallback? onChanged;

  /// Fixed width in a carousel; null in a grid.
  final double? width;

  static String kindWord(String k) => switch (k) {
        'match' => 'Match',
        'training' => 'Training',
        'drill' => 'Test or drill',
        'highlight' => 'Highlight',
        _ => 'Clip',
      };

  @override
  Widget build(BuildContext context) {
    final v = video;
    final watched = v.status == 'READY';
    final (label, colour) = watched
        ? ('Analysed', Tk.pep)
        : v.processing
            ? ('Pep is watching', Tk.pep)
            : v.status == 'FAILED'
                ? ("Couldn't read it", Tk.gold)
                : ('Saved', Colors.white);
    final card = Container(
      width: width,
      decoration: BoxDecoration(color: watched ? const Color(0xFF17122A) : Tk.card, borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        AspectRatio(
          aspectRatio: 1,
          child: Stack(fit: StackFit.expand, children: [
            if (v.thumbnailUrl != null)
              Image.network(v.thumbnailUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Tk.card2))
            else
              const ColoredBox(color: Tk.card2, child: Center(child: TIcon('play', size: 20, color: Tk.faint))),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x73000000)]),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 4, 9, 4),
                decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (watched || v.processing) ...[TIcon('pep', size: 12, color: colour), const SizedBox(width: 4)],
                  Text(label, style: TextStyle(fontSize: 11, color: colour)),
                ]),
              ),
            ),
            if (v.postId != null || (portfolio?.contains(v.id) ?? false))
              Positioned(
                left: 8,
                bottom: 8,
                child: Row(children: [
                  if (portfolio?.contains(v.id) ?? false) const _Mark('star', 'Portfolio'),
                  if (v.postId != null) ...[const SizedBox(width: 4), const _Mark('globe', 'On Pitchside')],
                ]),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(11, 9, 11, 11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 14.5, color: Tk.ink)),
            const SizedBox(height: 2),
            Text('${kindWord(v.clipType)} · ${DateFormat('EEE d MMM').format(v.createdAt)}', style: const TextStyle(fontSize: 12, color: Tk.muted)),
            if (v.reviewNote != null) ...[
              const SizedBox(height: 5),
              Text(v.reviewNote!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.35, color: Tk.pep)),
            ],
          ]),
        ),
      ]),
    );
    return Pressable(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoScreen(videoId: v.id))),
      onLongPress: () => showClipMenu(context, v, portfolio: portfolio, onChanged: onChanged),
      semanticLabel: '${v.displayTitle}, $label. Press and hold for more.',
      child: card,
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark(this.icon, this.label);

  final String icon;
  final String label;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        child: Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: Color(0xCC000000), shape: BoxShape.circle),
          child: TIcon(icon, size: 12, color: Colors.white),
        ),
      );
}

/// The clip menu that slides up from the bottom: rename, add to or take out
/// of your portfolio, post on Pitchside or take it down, delete. The
/// portfolio is fetched if not passed in.
Future<void> showClipMenu(BuildContext context, Video v, {List<String>? portfolio, VoidCallback? onChanged}) async {
  final s = context.read<AppState>();
  var picked = portfolio;
  if (picked == null) {
    try {
      picked = (await s.api.card()).portfolio;
    } catch (_) {
      picked = null;
    }
  }
  if (!context.mounted) return;
  final inPortfolio = picked?.contains(v.id) ?? false;
  final canPortfolio = v.status == 'READY' || v.status == 'SAVED';

  Future<void> act(BuildContext ctx, Future<void> Function() f, String done) async {
    Navigator.of(ctx).pop();
    try {
      await f();
      await s.refresh();
      onChanged?.call();
      if (context.mounted) showToast(context, done, aboveTabs: false);
    } catch (e) {
      if (context.mounted) showToast(context, "Couldn't do that", detail: '$e', ok: false, aboveTabs: false);
    }
  }

  await showEditSheet<void>(
    context,
    title: v.displayTitle,
    child: Builder(
      builder: (ctx) => Column(children: [
        PillRow(
          icon: 'pencil',
          title: 'Rename',
          onTap: () async {
            Navigator.of(ctx).pop();
            var title = v.title;
            await showEditSheet<void>(
              context,
              title: 'Rename clip',
              child: TextFormField(
                initialValue: title,
                autofocus: true,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Title', hintText: 'Sunday match, 2nd half'),
                onChanged: (x) => title = x,
              ),
            );
            if (title.trim() != v.title) {
              await s.renameVideo(v.id, title.trim());
              onChanged?.call();
            }
          },
        ),
        if (canPortfolio && picked != null)
          PillRow(
            icon: 'star',
            color: context.accent.main,
            title: inPortfolio ? 'Take out of your portfolio' : 'Add to your portfolio',
            onTap: () {
              final next = [...picked!];
              if (inPortfolio) {
                next.remove(v.id);
              } else if (next.length >= 6) {
                Navigator.of(ctx).pop();
                showToast(context, 'Your portfolio is full', detail: 'Up to 6 clips. Take one out first.', ok: false, aboveTabs: false);
                return;
              } else {
                next.add(v.id);
              }
              act(ctx, () => s.api.updateCard(portfolio: next), inPortfolio ? 'Taken out of your portfolio' : 'Added to your portfolio');
            },
          ),
        if (v.postId != null)
          PillRow(
            icon: 'globe',
            color: Tk.blue,
            title: 'Take it off Pitchside',
            onTap: () => act(ctx, () => s.api.deletePost(v.postId!), 'Taken off Pitchside'),
          )
        else if (v.status == 'READY')
          PillRow(
            icon: 'share',
            color: Tk.blue,
            title: 'Post on Pitchside',
            onTap: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostScreen(videoId: v.id))).then((_) {
                s.refresh();
                onChanged?.call();
              });
            },
          ),
        PillRow(
          icon: 'trash',
          color: Tk.gold,
          titleColor: Tk.gold,
          title: 'Delete',
          onTap: () async {
            Navigator.of(ctx).pop();
            final ok = await confirmSheet(context, title: 'Delete this clip?', text: "The video and Pep's notes on it are deleted for good.", action: 'Delete it');
            if (!ok) return;
            try {
              await s.deleteVideo(v.id);
              onChanged?.call();
              if (context.mounted) showToast(context, 'Clip deleted', aboveTabs: false);
            } catch (e) {
              if (context.mounted) showToast(context, "Couldn't delete it", detail: '$e', ok: false, aboveTabs: false);
            }
          },
        ),
      ]),
    ),
  );
}

/// Clips two to a row (feedback 8: bigger, room for the words). Rows line up
/// at the top; a card with Pep's note is a little taller, which is fine.
class ClipGrid extends StatelessWidget {
  const ClipGrid({super.key, required this.videos, this.portfolio, this.onChanged});

  final List<Video> videos;
  final List<String>? portfolio;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < videos.length; i += 2)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: ClipCard(video: videos[i], portfolio: portfolio, onChanged: onChanged)),
              const SizedBox(width: 10),
              Expanded(child: i + 1 < videos.length ? ClipCard(video: videos[i + 1], portfolio: portfolio, onChanged: onChanged) : const SizedBox()),
            ]),
          ),
      ]);
}

/// A row of clip cards you swipe through (Portfolio, On your feed).
class ClipCarousel extends StatelessWidget {
  const ClipCarousel({super.key, required this.videos, this.portfolio, this.onChanged, this.lead});

  final List<Video> videos;
  final List<String>? portfolio;
  final VoidCallback? onChanged;

  /// A first tile (the portfolio's "Add").
  final Widget? lead;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (lead != null) ...[lead!, const SizedBox(width: 10)],
          for (final (i, v) in videos.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            ClipCard(video: v, width: 160, portfolio: portfolio, onChanged: onChanged),
          ],
        ]),
      );
}
