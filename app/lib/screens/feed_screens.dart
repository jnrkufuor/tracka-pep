import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/ds.dart';
import '../widgets/player.dart';
import '../widgets/pep.dart';
import 'guardian_screens.dart';
import 'pitchside_screen.dart' show ChallengeAura, ChallengeRecordScreen, EventRow;
import '../widgets/board.dart' show BCta, BLab, BPage, BRow, bNote, GlassAppBar;

/// Pitchside's Feed, a player's page, search, and posting your own clip
/// (canvas: Pitchside › Feed, Another player's profile, Search players).
///
/// Rules the server enforces and these screens follow (pep/players/pitchside.py):
/// no messages, only shirt names (never full names or towns), and Pep never
/// appears on other players' clips.

/// The vertical feed: For you / Following, one clip per screen.
class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key, this.posts, this.startAt = 0, this.initialTab = 'for_you', this.isFeed = false});

  /// These posts ARE the feed (Pitchside's Community row): start on the one
  /// you tapped, with the full feed around it (For you, Following).
  final bool isFeed;

  /// "for_you" or "following" (Me › Activity › Following opens Following).
  final String initialTab;

  /// Show these posts (a player's page) instead of loading the feed.
  final List<FeedPost>? posts;
  final int startAt;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  String tab = 'for_you';
  List<FeedPost>? posts;
  bool failed = false;
  int page = 0;

  @override
  void initState() {
    super.initState();
    page = widget.startAt;
    tab = widget.initialTab;
    if (widget.posts != null) {
      posts = widget.posts;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      posts = null;
      failed = false;
    });
    try {
      final r = await context.read<AppState>().api.feed(tab: tab);
      if (mounted) setState(() => posts = r.posts);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = posts;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        if (failed)
          StateView.error(onRetry: _load)
        else if (p == null)
          const Center(child: CircularProgressIndicator())
        else if (p.isEmpty)
          StateView(
            icon: 'clip',
            title: tab == 'following' ? 'Nothing from players you follow yet' : 'No videos yet',
            message: tab == 'following'
                ? 'Follow players from their videos or from search, and their posts show here.'
                : 'When players your age post videos, they show here.',
            actionLabel: 'Find players',
            onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen())),
          )
        else
          PageView.builder(
            scrollDirection: Axis.vertical,
            controller: PageController(initialPage: widget.startAt),
            itemCount: p.length,
            onPageChanged: (i) => setState(() => page = i),
            itemBuilder: (_, i) => FeedPage(post: p[i], active: i == page, onChanged: () => setState(() {})),
          ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Row(children: [
              // Frosted on the video, never a dark box.
              GlassButton(icon: 'back', label: 'Back', size: 44, onTap: () => Navigator.of(context).pop()),
              const Spacer(),
              if (widget.posts == null || widget.isFeed)
                for (final (k, label) in const [('for_you', 'For you'), ('following', 'Following')])
                  Pressable(
                    onTap: () {
                      if (tab == k) return;
                      setState(() => tab = k);
                      _load();
                    },
                    semanticLabel: label,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(label, style: TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: tab == k ? Colors.white : const Color(0x99FFFFFF))),
                        const SizedBox(height: 4),
                        Container(width: 24, height: 2.5, decoration: BoxDecoration(color: tab == k ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(9))),
                      ]),
                    ),
                  ),
              const Spacer(),
              GlassButton(icon: 'search', label: 'Search', size: 44, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen()))),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// One clip in the feed. Plays only while on screen (saves data and battery).
class FeedPage extends StatefulWidget {
  const FeedPage({super.key, required this.post, required this.active, this.onChanged});

  final FeedPost post;
  final bool active;
  final VoidCallback? onChanged;

  @override
  State<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<FeedPage> {
  VideoPlayerController? _c;

  @override
  void initState() {
    super.initState();
    if (widget.active) _start();
  }

  @override
  void didUpdateWidget(FeedPage old) {
    super.didUpdateWidget(old);
    if (widget.active && _c == null) _start();
    if (!widget.active && _c != null) _stop();
  }

  Future<void> _start() async {
    final c = VideoPlayerController.networkUrl(Uri.parse(widget.post.videoUrl));
    _c = c;
    try {
      await c.initialize();
      await c.setLooping(true);
      if (mounted && widget.active) await c.play();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _stop() {
    _c?.dispose();
    _c = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  Future<void> _respect() async {
    Haptic.confirm(); // Stage 7f: you feel it land, at once
    final p = widget.post;
    final s = context.read<AppState>();
    setState(() {
      p.respected = !p.respected;
      p.respect += p.respected ? 1 : -1;
    });
    try {
      await s.api.respect(p.id, p.respected);
    } catch (_) {
      if (mounted) {
        setState(() {
          p.respected = !p.respected;
          p.respect += p.respected ? 1 : -1;
        });
      }
    }
  }

  Future<void> _save() async {
    Haptic.confirm(); // Stage 7f: you feel it land, at once
    final p = widget.post;
    setState(() => p.saved = !p.saved);
    try {
      await context.read<AppState>().api.savePost(p.id, p.saved);
    } catch (_) {
      if (mounted) setState(() => p.saved = !p.saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.post;
    final c = _c;
    return Stack(fit: StackFit.expand, children: [
      GestureDetector(
        onTap: () => c == null ? null : (c.value.isPlaying ? c.pause() : c.play()),
        child: c != null && c.value.isInitialized
            ? FittedBox(fit: BoxFit.cover, child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)))
            : (p.thumbnailUrl != null
                ? netImage(p.thumbnailUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Tk.card))
                : const ColoredBox(color: Tk.card)),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xCC000000)]),
        ),
      ),
      // Move through the clip, or pause it (Stage 7c): the same slider as
      // the video page, over the bottom of the video.
      if (c != null && c.value.isInitialized)
        Positioned(left: 12, right: 12, bottom: 4, child: ClipSlider(controller: c, onLight: true)),
      // Stage 7e: loading or buffering, a thin white line along the very bottom.
      Positioned(left: 0, right: 0, bottom: 0, child: BufferLine(controller: c)),
      // Tap to pause: the play button shows while it's paused.
      if (c != null && c.value.isInitialized)
        IgnorePointer(
          child: ValueListenableBuilder<VideoPlayerValue>(
            valueListenable: c,
            builder: (_, v, __) => AnimatedOpacity(
              opacity: v.isPlaying ? 0 : 1,
              duration: const Duration(milliseconds: 150),
              child: const Center(child: Glass(strong: true, child: SizedBox(width: 64, height: 64, child: Center(child: TIcon('play', size: 24, color: Colors.white))))),
            ),
          ),
        ),
      Positioned(
        right: 10,
        bottom: 110,
        child: Column(children: [
          // On a photo: white, or the icon's job colour when on. Never lime.
          _Side(icon: 'heart', label: '${p.respect}', on: p.respected, colour: Tk.red, onTap: _respect, semantic: 'Respect'),
          _Side(icon: 'bookmark', label: 'Save', on: p.saved, colour: Tk.gold, onTap: _save, semantic: 'Save'),
          _Side(icon: 'settings', label: 'More', onTap: () => showPostMenu(context, p), semantic: 'More'),
        ]),
      ),
      Positioned(
        left: 16,
        right: 80,
        bottom: 56,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            onTap: p.mine ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlayerScreen(id: p.author.id))),
            child: Row(children: [
              _Avatar(p.author.initials, photo: p.author.photoUrl),
              const SizedBox(width: 10),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.author.shirtName, style: TType.rowTitle.copyWith(color: Colors.white)),
                  Text(p.author.line, style: const TextStyle(fontSize: 12.5, color: Tk.inkSoft)),
                ]),
              ),
            ]),
          ),
          if (p.caption.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(p.caption, style: const TextStyle(fontSize: 14, color: Colors.white, height: 1.4)),
          ],
          if (p.challenge != null) ...[
            const SizedBox(height: 8),
            Glass(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const TIcon('trophy', size: 13, color: Colors.white),
                const SizedBox(width: 6),
                Text(p.challenge!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: Colors.white)),
              ]),
            ),
          ],
        ]),
      ),
    ]);
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.initials, {this.photo});

  final String initials;

  /// An adult's photo (Stage 7d); under 18 it's always initials.
  final String? photo;
  static const size = 40.0;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        clipBehavior: Clip.antiAlias,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Tk.field),
        child: photo != null
            ? SizedBox.expand(child: netImage(photo!, decodeWidth: (size * 3).round(), fit: BoxFit.cover, errorBuilder: (_, __, ___) => Center(child: _letters())))
            : _letters(),
      );

  Widget _letters() => Text(initials, style: TextStyle(fontFamily: TType.display, fontSize: size * 0.34, fontWeight: FontWeight.w600, color: Tk.ink));
}

class _Side extends StatelessWidget {
  const _Side({required this.icon, required this.label, required this.semantic, this.onTap, this.on = false, this.colour = Tk.ink});

  final String icon;
  final String label;
  final String semantic;
  final VoidCallback? onTap;
  final bool on;
  final Color colour;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semantic,
        selected: on,
        // Stage 7f: the same press as every other button (no ripple).
        child: Pressable(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Column(children: [
              Glass(
                strong: true,
                child: SizedBox(
                  width: 46,
                  height: 46,
                  // Liking pops the heart; saving floats the bookmark up (Stage 7c).
                  child: Center(
                    // Stage 7f: only turning it ON pops (undoing is quiet).
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(on),
                      tween: Tween(begin: on ? 0 : 1, end: 1),
                      duration: Motion.of(context, Motion.screen),
                      builder: (_, t, child) {
                        final bump = math.sin(t * math.pi);
                        return icon == 'bookmark'
                            ? Transform.translate(offset: Offset(0, -5 * bump), child: child)
                            : Transform.scale(scale: 1 + .3 * bump, child: child);
                      },
                      // Stage 7d: liked and saved fill in, like the open tab.
                      child: TIcon(on && (icon == 'heart' || icon == 'bookmark') ? '$icon-on' : icon, size: 20, color: on ? colour : Colors.white),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.white, fontWeight: FontWeight.w500)),
            ]),
          ),
        ),
      );
}

/// Report, block, or delete your own post. Reporting hides the clip for you at once.
Future<void> showPostMenu(BuildContext context, FeedPost p) {
  final s = context.read<AppState>();
  return showEditSheet<void>(
    context,
    title: p.mine ? 'Your post' : null,
    child: Builder(
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (p.mine)
          OutlinedButton(
            onPressed: () async {
              if (!await confirmSheet(ctx, title: 'Take this post down?', text: 'It comes off Pitchside. The video stays in your library.', action: 'Take it down')) return;
              await s.api.deletePost(p.id);
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (context.mounted) showToast(context, 'Taken down', detail: 'The video is still in your library.', aboveTabs: false);
            },
            child: const Text('Take it down'),
          )
        else ...[
          // Dark pill rows with coloured icons (canvas: a clip's more menu).
          PillRow(
            icon: 'users',
            title: "Go to ${p.author.shirtName}'s profile",
            onTap: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlayerScreen(id: p.author.id)));
            },
          ),
          PillRow(
            icon: 'close',
            color: Tk.amber,
            title: 'Hide videos from this player',
            onTap: () async {
              await s.api.block(p.author.id, true);
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (context.mounted) showToast(context, 'Blocked ${p.author.shirtName}', detail: "You won't see each other. Undo it in Settings.", aboveTabs: false);
            },
          ),
          PillRow(
            icon: 'flag',
            title: 'Report this video',
            titleColor: Tk.gold,
            onTap: () async {
              Navigator.of(ctx).pop();
              await showEditSheet<void>(
                context,
                title: 'What is wrong with it?',
                child: Builder(
                  builder: (c2) => Column(children: [
                    for (final (k, t) in const [
                      ('unsafe', 'Someone could get hurt'),
                      ('bullying', 'Bullying or mean'),
                      ('not_football', 'Not football'),
                      ('fake', 'Fake or not theirs'),
                      ('other', 'Something else'),
                    ])
                      PillRow(
                        icon: 'flag',
                        title: t,
                        onTap: () async {
                          await s.api.report(p.id, k);
                          if (c2.mounted) Navigator.of(c2).pop();
                          if (context.mounted) showToast(context, 'Thanks for telling us', detail: "You won't see this video again.", aboveTabs: false);
                        },
                      ),
                  ]),
                ),
              );
            },
          ),
          const SheetClose('Cancel'),
        ],
      ]),
    ),
  );
}

/// Another player's page: no messages, ever. Follow and respect only.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.id});

  final String id;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  PlayerPage? p;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await context.read<AppState>().api.player(widget.id);
      if (mounted) setState(() => p = v);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  /// Shown at once (Stage 7f: an OPTIMISTIC update); the server catches up,
  /// and a failed save puts it back and says so.
  bool? _followingNow;

  Future<void> _follow() async {
    Haptic.confirm();
    final v = p!;
    final want = !(_followingNow ?? v.player.following);
    setState(() => _followingNow = want);
    try {
      await context.read<AppState>().api.follow(v.player.id, want);
      await _load();
      if (mounted) setState(() => _followingNow = null);
    } catch (e) {
      if (!mounted) return;
      setState(() => _followingNow = null);
      showToast(context, "Couldn't follow", detail: '$e', ok: false, aboveTabs: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = p;
    if (failed) {
      return Scaffold(
        appBar: GlassAppBar(),
        body: StateView(icon: 'users', title: "Can't show this player", message: 'They may have made their profile private.', actionLabel: 'Back', onAction: () => Navigator.of(context).pop()),
      );
    }
    if (v == null) return const BPage(children: [Skeleton(height: 320), Skeleton(height: 120)]);
    final a = context.accent;
    String k(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';
    Widget fact(String label, String value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label.toUpperCase(), style: TType.eyebrow.copyWith(fontSize: 10)),
            const SizedBox(height: 3),
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 14, color: Tk.ink)),
          ]),
        );
    Widget stat(String n, String label) => Expanded(
          child: Column(children: [
            Text(n, style: TType.stat.copyWith(fontSize: 22, color: Tk.ink)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12, color: Tk.muted)),
          ]),
        );
    final pl = v.player;
    final names = pl.shirtName.split(RegExp(r'[ .]+')).where((x) => x.isNotEmpty).toList();
    // Canvas "Another player's profile": the player card (big shirt number,
    // a colour mesh, name and position), Follow and Respect, facts, numbers, clips.
    return BPage(
      children: [
        SizedBox(
          height: 300,
          child: Stack(children: [
            if (v.shirtNumber != null)
              Positioned(
                left: 20,
                top: 0,
                child: Text('${v.shirtNumber}',
                    style: TextStyle(
                      fontFamily: TType.display,
                      fontSize: 120,
                      height: 1,
                      fontWeight: FontWeight.w600,
                      foreground: Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 2
                        ..color = Tk.ink,
                    )),
              ),
            Positioned(
              left: 30,
              right: 30,
              bottom: 0,
              height: 180,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Tk.rTile),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xFF7A2E3C), Color(0xFFB0414F)]),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (names.length > 1) Text(names.first, style: const TextStyle(fontSize: 13, color: Colors.white)),
                  Row(children: [
                    Expanded(child: Text(names.isEmpty ? pl.shirtName : names.last, style: const TextStyle(fontFamily: TType.display, fontSize: 28, fontWeight: FontWeight.w600, color: Colors.white))),
                    if (pl.position != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                        child: Text(pl.position!, style: const TextStyle(fontFamily: TType.display, fontSize: 12, fontWeight: FontWeight.w600, color: Tk.bg)),
                      ),
                  ]),
                  if (pl.region != null) IconDetail('pin', [if (v.level != null) v.level!, pl.region!].join(', '), color: Colors.white, size: 12),
                ]),
              ),
            ),
          ]),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Builder(builder: (context) {
            final on = _followingNow ?? pl.following;
            // The button changes colour and word smoothly (component tier).
            return Pressable(
              onTap: _follow,
              semanticLabel: on ? 'Following' : 'Follow',
              child: AnimatedContainer(
                duration: Motion.of(context, Motion.component),
                curve: Motion.change,
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(color: on ? Tk.pill : a.main, borderRadius: BorderRadius.circular(999)),
                child: AnimatedSize(
                  duration: Motion.of(context, Motion.component),
                  curve: Motion.change,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    TIcon(on ? 'check' : 'plus', size: 14, color: on ? Tk.ink : a.on, stroke: 5),
                    const SizedBox(width: 6),
                    Text(on ? 'Following' : 'Follow', style: TType.rowTitle.copyWith(fontSize: 15, color: on ? Tk.ink : a.on)),
                  ]),
                ),
              ),
            );
          }),
        ]),
        Panel(
          child: Column(children: [
            Row(children: [
              fact('Age', pl.ageGroup ?? '–'),
              fact('Foot', v.foot == null ? '–' : '${v.foot![0].toUpperCase()}${v.foot!.substring(1)}'),
              fact('Level', v.level ?? '–'),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              fact('Region', pl.region ?? '–'),
              fact('Positions', v.positions.isEmpty ? '–' : v.positions.join(', ')),
              fact('Style', v.style ?? '–'),
            ]),
          ]),
        ),
        Row(children: [stat('${v.clips}', 'Videos'), stat(k(v.respect), 'Respect'), stat(k(v.followers), 'Followers')]),
        const BLab('Videos'),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 0.75,
          children: [
            for (final (i, post) in v.posts.indexed)
              Pressable(
                onTap: () => openPage<void>(context, FeedScreen(posts: v.posts, startAt: i)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: post.thumbnailUrl != null
                      ? netImage(post.thumbnailUrl!, fit: BoxFit.cover, decodeWidth: 360, errorBuilder: (_, __, ___) => const ColoredBox(color: Tk.card2))
                      : const ColoredBox(color: Tk.card2, child: Center(child: TIcon('play', size: 18, color: Tk.faint))),
                ),
              ),
          ],
        ),
        if (pl.under18) const SafetyNote('Under 18. No messages, and no way to contact them through Tracka.', icon: 'shield'),
      ],
    );
  }
}

/// Search players: only players who chose to be seen show up.
/// Search anything (canvas "6 · Search anything", "6b · Search filters", "7 ·
/// No players found"): players, events, challenges and skills from one box.
/// Filters open as a half-screen sheet. Only players who chose to be seen
/// show up (under 18: their guardian agreed too).
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  ({List<FeedAuthor> players, List<FeedAuthor> nearYou})? r;
  List<Game> games = const [];
  ChallengesState? challenges;
  String q = '';
  Map<String, String> filters = {};

  static const _filterNames = {
    'position': ('Position', {'GK': 'GK', 'CB': 'CB', 'LB': 'LB', 'RB': 'RB', 'CDM': 'DM', 'CM': 'CM', 'CAM': 'AM', 'LW': 'LW', 'RW': 'RW', 'ST': 'ST'}),
    'ageGroup': ('Age group', {'U13': 'U13', 'U15': 'U15', 'U17': 'U17', 'U19': 'U19', 'Adult': 'Adult'}),
    'foot': ('Stronger foot', {'left': 'Left', 'right': 'Right', 'both': 'Both'}),
  };

  @override
  void initState() {
    super.initState();
    final api = context.read<AppState>().api;
    api.games().then((g) {
      if (mounted) setState(() => games = g.games);
    }).catchError((_) {});
    api.challenges().then((c) {
      if (mounted) setState(() => challenges = c);
    }).catchError((_) {});
    _search('');
  }

  Future<void> _search(String text) async {
    q = text;
    final f = {...filters};
    try {
      final v = await context.read<AppState>().api.searchPlayers(text, filters: f);
      if (mounted && q == text) setState(() => r = v);
    } catch (_) {}
  }

  Future<void> _filters() async {
    final region = context.read<AppState>().me?.profile.region;
    final next = {...filters};
    await showEditSheet<void>(
      context,
      title: 'Filters',
      child: StatefulBuilder(
        builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Stage 7b: dropdowns instead of rows of pills. Positions and age
          // groups take several at once (sent comma separated).
          for (final e in _filterNames.entries) ...[
            if (e.key == 'foot')
              DropdownField<String>(
                label: e.value.$1,
                options: {'': 'Any', ...e.value.$2},
                value: next[e.key] ?? '',
                onChanged: (v) => set(() => v.isEmpty ? next.remove(e.key) : (next[e.key] = v)),
              )
            else
              MultiDropdownField<String>(
                label: e.value.$1,
                options: e.value.$2,
                values: {...?next[e.key]?.split(',').where((x) => x.isNotEmpty)},
                onChanged: (v) => set(() => v.isEmpty ? next.remove(e.key) : (next[e.key] = v.join(','))),
              ),
            const SizedBox(height: 10),
          ],
          if (region != null) ...[
            DropdownField<String>(
              label: 'Region',
              options: {'': 'Anywhere', region: region},
              value: next['region'] ?? '',
              onChanged: (v) => set(() => v.isEmpty ? next.remove('region') : (next['region'] = v)),
            ),
            const SizedBox(height: 18),
          ],
          BCta('Show players', onTap: () {
            setState(() => filters = next);
            Navigator.of(ctx).pop();
            _search(q);
          }),
          TextButton(
            onPressed: () => set(() => next.clear()),
            child: const Text('Clear all'),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = r;
    final text = q.trim().toLowerCase();
    final players = text.isEmpty && filters.isEmpty ? (v?.nearYou ?? const <FeedAuthor>[]) : (v?.players ?? const <FeedAuthor>[]);
    final events = text.isEmpty ? games : games.where((g) => '${g.title} ${g.pitch?.name ?? ''} ${g.pitch?.town ?? ''}'.toLowerCase().contains(text)).toList();
    final c = challenges;
    final chal = c == null ? const <WeeklyChallenge>[] : [c.thisWeek].where((w) => text.isEmpty || w.name.toLowerCase().contains(text)).toList();
    final nothing = v != null && players.isEmpty && (text.isNotEmpty || filters.isNotEmpty) && events.isEmpty && chal.isEmpty;
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          Row(children: [
            Expanded(
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(999)),
                child: Row(children: [
                  TIcon('search', size: 18, color: context.accent.main),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      autofocus: true,
                      decoration: const InputDecoration(hintText: 'Players, events, challenges', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, isDense: true),
                      onChanged: _search,
                    ),
                  ),
                ]),
              ),
            ),
            TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Cancel')),
          ]),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              Pressable(
                onTap: _filters,
                semanticLabel: 'Filters',
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: filters.isEmpty ? Tk.field : context.accent.main, borderRadius: BorderRadius.circular(999)),
                  child: Row(children: [
                    TIcon('settings', size: 14, color: filters.isEmpty ? Tk.ink : context.accent.on, solid: filters.isNotEmpty),
                    const SizedBox(width: 6),
                    Text(filters.isEmpty ? 'Filters' : 'Filters ${filters.length}', style: TextStyle(fontFamily: TType.display, fontSize: 13, fontWeight: FontWeight.w600, color: filters.isEmpty ? Tk.ink : context.accent.on)),
                  ]),
                ),
              ),
              for (final e in filters.entries) ...[
                const SizedBox(width: 8),
                Pressable(
                  onTap: () {
                    setState(() => filters.remove(e.key));
                    _search(q);
                  },
                  semanticLabel: 'Remove ${e.value}',
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(999)),
                    child: Row(children: [
                      Text(e.value, style: const TextStyle(fontFamily: TType.display, fontSize: 13, fontWeight: FontWeight.w600, color: Tk.ink)),
                      const SizedBox(width: 6),
                      const TIcon('close', size: 12, color: Tk.muted),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 8),
          if (nothing)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Column(children: [
                const PepFace(PepMood.sorry, size: 64),
                const SizedBox(height: 14),
                const Text('No players found', style: TextStyle(fontFamily: TType.display, fontSize: 20, fontWeight: FontWeight.w600, color: Tk.ink)),
                const SizedBox(height: 6),
                const Text('Check the spelling, or remove a filter. Some players keep their profile private.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, height: 1.45, color: Tk.muted)),
                if (filters.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  SizedBox(
                    width: 180,
                    child: BCta('Clear filters', ghost: true, height: Tk.btnInCard, onTap: () {
                      setState(() => filters = {});
                      _search(q);
                    }),
                  ),
                ],
              ]),
            )
          else ...[
            if (players.isNotEmpty) ...[
              BLab(text.isEmpty && filters.isEmpty ? 'Players your age near you' : 'Players'),
              const SizedBox(height: 10),
              SizedBox(
                height: 168,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: players.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => _PlayerTile(a: players[i]),
                ),
              ),
            ],
            if (events.isNotEmpty) ...[
              const BLab('Events', list: true),
              const SizedBox(height: 10),
              for (final g in events.take(3)) Padding(padding: const EdgeInsets.only(bottom: 8), child: EventRow(game: g)),
            ],
            if (chal.isNotEmpty) ...[
              const BLab('Challenges', list: true),
              const SizedBox(height: 10),
              for (final w in chal)
                ChallengeAura(challenge: w, label: 'Challenge', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChallengeRecordScreen(challenge: w)))),
            ],
            const SizedBox(height: 16),
            const InfoNote('Search players, challenges, events and places. Only players who chose to be seen show up.'),
          ],
        ]),
      ),
    );
  }
}

/// A player in search results (canvas): a tall dark card, initials in a big
/// circle, shirt name, position and region.
class _PlayerTile extends StatelessWidget {
  const _PlayerTile({required this.a});

  final FeedAuthor a;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 120,
        child: Pressable(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlayerScreen(id: a.id))),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Tk.rTile),
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2A1730), Color(0xFF6B2A3A)]),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Spacer(),
                Glass(child: SizedBox(width: 26, height: 26, child: Center(child: TIcon(a.following ? 'check' : 'plus', size: 12, color: Colors.white, stroke: 5)))),
              ]),
              const Spacer(),
              Text(a.shirtName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 14, color: Colors.white)),
              const SizedBox(height: 4),
              Row(children: [
                if (a.position != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                    child: Text(a.position!, style: const TextStyle(fontFamily: TType.display, fontSize: 10.5, fontWeight: FontWeight.w600, color: Tk.bg)),
                  ),
                const SizedBox(width: 6),
                if (a.region != null) Flexible(child: Text(a.region!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Color(0xCCFFFFFF)))),
              ]),
            ]),
          ),
        ),
      );
}

/// Post one of your clips on Pitchside (creating something new: it has a button).
Future<void> showPostSheet(BuildContext context, String videoId) async {
  final s = context.read<AppState>();
  final f = await s.api.feed().then((r) => r.canPost).catchError((_) => false);
  if (!context.mounted) return;
  if (!f) {
    if (s.me?.needsGuardian ?? false) {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuardianScreen()));
    } else {
      await showAskGuardian(context, 'post');
    }
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostScreen(videoId: videoId)));
}

/// Post (canvas "c · Who can see it"): the clip and its caption, then Post.
/// Under 18: a note that their guardian sees what they post.
class PostScreen extends StatefulWidget {
  const PostScreen({super.key, required this.videoId});

  final String videoId;

  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends State<PostScreen> {
  final caption = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    caption.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final s = context.read<AppState>();
    setState(() => busy = true);
    try {
      await s.api.post(widget.videoId, caption: caption.text.trim());
      if (mounted) await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const PostLiveScreen()));
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      showToast(context, "Couldn't post it", detail: '$e', ok: false, aboveTabs: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final v = s.videos.where((x) => x.id == widget.videoId).firstOrNull;
    final age = s.me?.profile.age;
    return BPage(
      title: 'Post',
      gap: 14,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 76,
              height: 96,
              child: v?.thumbnailUrl == null ? const ColoredBox(color: Tk.card2) : netImage(v!.thumbnailUrl!, fit: BoxFit.cover, decodeWidth: 480, errorBuilder: (_, __, ___) => const ColoredBox(color: Tk.card2)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(Tk.rTile)),
              child: TextField(
                controller: caption,
                maxLength: 200,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Caption',
                  labelStyle: TextStyle(color: context.accent.main),
                  hintText: 'Took me weeks.',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              ),
            ),
          ),
        ]),
        const Text('No names or phone numbers.', style: bNote),
        const BLab('Who can see it?', list: true),
        Panel(flat: true, 
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: const Column(children: [
            BRow(icon: 'globe', title: 'Everyone on Pitchside', sub: 'Players see your shirt name, position, age group and region'),
            BRow(icon: 'lock', title: "Pep's notes stay with you", sub: 'Nobody else sees his tips or numbers on this video', divider: false),
          ]),
        ),
        if (age != null && age < 18)
          const SafetyNote('You are under 18, so your guardian sees what you post. No comments, no messages.', icon: 'shield')
        else
          const SafetyNote(SafetyNote.online, icon: 'lock'),
      ],
      bottom: BCta('Post', onTap: busy ? null : _post),
    );
  }
}

/// It's live (canvas "d · It's live").
class PostLiveScreen extends StatelessWidget {
  const PostLiveScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(children: [
            const Spacer(),
            PopIn(
              haptic: true,
              child: Container(
                width: 84,
                height: 84,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: a.main, shape: BoxShape.circle),
                child: TIcon('check', size: 36, color: a.on, stroke: 6),
              ),
            ),
            const SizedBox(height: 18),
            const Text("It's live", style: TextStyle(fontFamily: TType.display, fontSize: 30, fontWeight: FontWeight.w600, color: Tk.ink)),
            const SizedBox(height: 8),
            const Text("Everyone can see it on Pitchside. It's also in your videos on Me.", textAlign: TextAlign.center, style: TextStyle(fontSize: 14.5, height: 1.45, color: Tk.muted)),
            const Spacer(),
            BCta('Back to Pitchside', onTap: () => Navigator.of(context).popUntil((r) => r.isFirst)),
            const SizedBox(height: 8),
            BCta('See it on Me', ghost: true, onTap: () => Navigator.of(context).pop()),
          ]),
        ),
      ),
    );
  }
}
