import 'package:intl/intl.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../screens/feed_screens.dart' show PostScreen;
import '../screens/video_screen.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import 'ds.dart';

/// One video as a card (canvas "1 · Me", Videos tab): the picture with Pep's
/// status on it in frosted glass ("Analysed" once Pep has watched it), then
/// the name, the kind and the date on a plain dark card. Pep's notes stay on
/// the video's own page. Two per row in grids.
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
        _ => 'Video',
      };

  @override
  Widget build(BuildContext context) {
    final v = video;
    final watched = v.status == 'READY';
    final (label, colour) = watched
        ? ('Analysed', Colors.white)
        : v.processing
            ? ('Pep is watching', Colors.white)
            : v.status == 'FAILED'
                ? ("Couldn't read it", Tk.gold)
                : ('Saved', Colors.white);
    final card = Container(
      width: width,
      decoration: BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(18)),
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
              child: Glass(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(7, 5, 10, 5),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (watched || v.processing) ...[TIcon('pep', size: 12, color: colour), const SizedBox(width: 4)],
                    Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: colour)),
                  ]),
                ),
              ),
            ),
            if (v.postId != null || (portfolio?.contains(v.id) ?? false))
              Positioned(
                left: 8,
                bottom: 8,
                child: Row(children: [
                  if (portfolio?.contains(v.id) ?? false) const _Mark('portfolio', 'Portfolio'),
                  if (v.postId != null) ...[const SizedBox(width: 4), const _Mark('clip', 'On Pitchside')],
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
          ]),
        ),
      ]),
    );
    return Pressable(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoScreen(videoId: v.id))),
      onLongPress: () {
        // A small buzz so you know the hold worked (the only vibration in the app).
        HapticFeedback.mediumImpact();
        showClipMenu(context, v, portfolio: portfolio, onChanged: onChanged);
      },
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
        child: Glass(
          child: SizedBox(width: 26, height: 26, child: Center(child: TIcon(icon, size: 12, color: Colors.white))),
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
              title: 'Rename video',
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
            icon: 'portfolio',
            color: context.accent.main,
            title: inPortfolio ? 'Take out of your portfolio' : 'Add to your portfolio',
            onTap: () {
              final next = [...picked!];
              if (inPortfolio) {
                next.remove(v.id);
              } else if (next.length >= 6) {
                Navigator.of(ctx).pop();
                showToast(context, 'Your portfolio is full', detail: 'Up to 6 videos. Take one out first.', ok: false, aboveTabs: false);
                return;
              } else {
                next.add(v.id);
              }
              act(ctx, () async {
                final saved = await s.api.updateCard(portfolio: next);
                // Say so honestly if the server didn't keep it (an older
                // server kept only clips Pep had watched).
                if (!inPortfolio && !saved.portfolio.contains(v.id)) {
                  throw "This clip couldn't go in your portfolio yet. Try again after Pep has watched it.";
                }
              }, inPortfolio ? 'Taken out of your portfolio' : 'Added to your portfolio');
            },
          ),
        if (v.postId != null)
          PillRow(
            icon: 'clip',
            color: Tk.blue,
            title: 'Take it off Pitchside',
            onTap: () => act(ctx, () => s.api.deletePost(v.postId!), 'Taken off Pitchside'),
          )
        // Any clip that opened can go on Pitchside: Pep's review is optional.
        else if (v.status != 'FAILED')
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
            final ok = await confirmSheet(context, title: 'Delete this video?', text: "The video and Pep's notes on it are deleted for good.", action: 'Delete it');
            if (!ok) return;
            try {
              await s.deleteVideo(v.id);
              onChanged?.call();
              if (context.mounted) showToast(context, 'Video deleted', aboveTabs: false);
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
