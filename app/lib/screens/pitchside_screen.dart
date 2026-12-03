import 'dart:ui' show ImageFilter;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import 'feed_screens.dart';
import 'games_screens.dart' show CreateGameScreen, GameScreen, GamesNearYou, PitchGamesScreen;
import 'home_screen.dart' show openUpload;

/// Pitchside: the Feed, weekly challenges, places to play near you, and
/// opportunities (later). Canvas: Pitchside and "Feed button".
///
/// At the top, the Feed is a big picture card. As soon as you scroll, a small
/// Feed button waits bottom-right: a little phone (white frame, a blurred
/// clip, a play button) with a "Feed" tag, which folds into a pill while you
/// scroll and unfolds when you're back at the top ("morph 1b").
/// Pep never appears on other players' clips.
class PitchsideScreen extends StatefulWidget {
  const PitchsideScreen({super.key});

  @override
  State<PitchsideScreen> createState() => _PitchsideScreenState();
}

enum _Section { challenges, near, opportunities }

class _PitchsideScreenState extends State<PitchsideScreen> {
  _Section section = _Section.challenges;
  ChallengesState? challenges;
  List<Pitch>? pitches;
  String? feedThumb;
  int feedCount = 0;
  bool failed = false;
  bool scrolled = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AppState>().api;
    try {
      final r = await Future.wait([api.challenges(), api.pitches()]);
      if (!mounted) return;
      setState(() {
        challenges = r[0] as ChallengesState;
        pitches = r[1] as List<Pitch>;
        failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
    try {
      final f = await api.feed();
      if (mounted) {
        setState(() {
          feedThumb = f.posts.firstOrNull?.thumbnailUrl;
          feedCount = f.posts.length;
        });
      }
    } catch (_) {}
  }

  void _feed() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FeedScreen()));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(children: [
          NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) {
              if (n.depth == 0) {
                final now = n.metrics.pixels > 24;
                if (now != scrolled) setState(() => scrolled = now);
              }
              return false;
            },
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 170), children: [
                Row(children: [
                  Expanded(child: EnterFade(child: Text('Pitchside', style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontSize: 30)))),
                  BRoundButton(icon: 'search', label: 'Search players', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen()))),
                ]),
                const SizedBox(height: 18),
                Semantics(
                  button: true,
                  label: 'Feed: clips from players your age and the ones you follow',
                  excludeSemantics: true,
                  child: Pressable(
                    onTap: _feed,
                    // Canvas "Watch card": same layout as Today on Home, a frosted play.
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(Tk.rCard),
                      child: SizedBox(
                        height: 300,
                        child: Stack(fit: StackFit.expand, children: [
                          // The photo drifts slowly behind the words.
                          DriftingPhoto(
                            child: feedThumb != null
                                ? Image.network(feedThumb!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Image.asset(Modules.photos['wall']!, fit: BoxFit.cover))
                                : Image.asset(Modules.photos['wall']!, fit: BoxFit.cover),
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x33000000), Color(0xDD000000)])),
                          ),
                          Positioned(left: 20, top: 18, child: Text('WATCH', style: TType.eyebrow.copyWith(color: Colors.white))),
                          Positioned(
                            left: 20,
                            right: 20,
                            bottom: 20,
                            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  const Text('Watch others play', style: TextStyle(fontFamily: TType.display, fontSize: 30, height: 1.02, fontWeight: FontWeight.w600, color: Colors.white)),
                                  const SizedBox(height: 8),
                                  const Text('The best clips on Tracka, and from players you follow', style: TextStyle(fontSize: 14, height: 1.4, color: Color(0xCCFFFFFF))),
                                  const SizedBox(height: 12),
                                  IconDetail('clip', feedCount == 1 ? '1 new clip' : '$feedCount new clips', color: Colors.white, size: 13),
                                ]),
                              ),
                              const SizedBox(width: 12),
                              GlassButton(icon: 'play', label: 'Open the feed', size: 58, onTap: _feed),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                SingleChips<_Section>(
                  options: const {
                    _Section.challenges: 'Challenges',
                    _Section.near: 'Near you',
                    _Section.opportunities: 'Opportunities',
                  },
                  value: section,
                  onChanged: (s) => setState(() => section = s),
                ),
                const SizedBox(height: 18),
                if (failed)
                  Panel(
                    child: Column(children: [
                      const Text("Couldn't load Pitchside.", style: TextStyle(color: Tk.inkSoft)),
                      TextButton(onPressed: _load, child: const Text('Try again')),
                    ]),
                  )
                else
                  AnimatedSwitcher(
                    duration: Motion.of(context, Motion.select),
                    child: switch (section) {
                      _Section.challenges => KeyedSubtree(key: const ValueKey('c'), child: _Challenges(state: challenges, reload: _load)),
                      _Section.near => KeyedSubtree(
                          key: const ValueKey('n'),
                          child: _Near(pitches: pitches, onChanged: (p) => setState(() => pitches = p)),
                        ),
                      _Section.opportunities => const KeyedSubtree(key: ValueKey('o'), child: _Opportunities()),
                    },
                  ),
              ]),
            ),
          ),
          // Above the frosted tab bar, which the screen scrolls under.
          Positioned(right: 16, bottom: 16 + MediaQuery.paddingOf(context).bottom, child: _FeedButton(folded: scrolled, thumb: feedThumb, onTap: _feed)),
        ]),
      ),
    );
  }
}

/// The floating Feed button (canvas "Feed button", morph 1b). At rest: a
/// little phone, 62 × 110, with a "Feed" tag. While you scroll: the phone
/// shrinks to 20 × 30 and sits inside an 82 × 44 pill with the word.
class _FeedButton extends StatelessWidget {
  const _FeedButton({required this.folded, required this.thumb, required this.onTap});

  final bool folded;
  final String? thumb;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = Motion.of(context, Motion.morph);
    const curve = Cubic(.45, 0, .2, 1);
    return Semantics(
      button: true,
      label: 'Open the feed',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        // The tap area shrinks with the button: once folded, the space above
        // it no longer opens the feed.
        child: AnimatedContainer(
          duration: d,
          curve: curve,
          width: folded ? 82 : 90,
          height: folded ? 44 : 130,
          child: Stack(clipBehavior: Clip.none, children: [
            AnimatedPositioned(
              duration: d,
              curve: curve,
              right: 0,
              bottom: folded ? 0 : 16,
              width: folded ? 82 : 62,
              height: folded ? 44 : 110,
              child: AnimatedContainer(
                duration: d,
                curve: curve,
                decoration: BoxDecoration(
                  color: Tk.card2,
                  borderRadius: BorderRadius.circular(folded ? 22 : 14),
                  border: Border.all(color: const Color(0x29FFFFFF)),
                  boxShadow: const [BoxShadow(color: Color(0xA6000000), blurRadius: 34, offset: Offset(0, 14))],
                ),
              ),
            ),
            AnimatedPositioned(
              duration: d,
              curve: curve,
              right: folded ? 52 : 0,
              bottom: folded ? 7 : 16,
              width: folded ? 20 : 62,
              height: folded ? 30 : 110,
              child: AnimatedContainer(
                duration: d,
                curve: curve,
                padding: EdgeInsets.all(folded ? 1.5 : 3),
                // A dark phone frame with a thin light edge (feedback: no solid white behind it).
                decoration: BoxDecoration(
                  color: const Color(0xFF1E1E1E),
                  borderRadius: BorderRadius.circular(folded ? 6 : 14),
                  border: Border.all(color: const Color(0x59FFFFFF), width: 1),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(folded ? 4.5 : 11),
                  child: Stack(fit: StackFit.expand, children: [
                    if (thumb != null)
                      ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                        child: Image.network(thumb!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const _FeedFill()),
                      )
                    else
                      const _FeedFill(),
                    Center(
                      child: FractionallySizedBox(
                        widthFactor: .44,
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: Container(
                            alignment: Alignment.center,
                            // Frosted white on the photo, never lime.
                            decoration: const BoxDecoration(color: Color(0x59FFFFFF), shape: BoxShape.circle),
                            child: const FittedBox(child: Padding(padding: EdgeInsets.all(6), child: TIcon('play', size: 12, color: Colors.white))),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
            AnimatedPositioned(
              duration: d,
              curve: curve,
              right: folded ? 8 : 6,
              bottom: folded ? 10 : 2,
              child: AnimatedContainer(
                duration: d,
                curve: curve,
                height: 24,
                padding: EdgeInsets.symmetric(horizontal: folded ? 4 : 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: folded ? const Color(0x00121212) : Tk.card2,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: folded ? const Color(0x00FFFFFF) : const Color(0x33FFFFFF)),
                ),
                child: const Text('Feed', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Tk.ink)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _FeedFill extends StatelessWidget {
  const _FeedFill();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2B3A1E), Color(0xFF101810)]),
        ),
      );
}

// ---------------------------------------------------------------- challenges

class _Challenges extends StatelessWidget {
  const _Challenges({required this.state, required this.reload});

  final ChallengesState? state;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final c = state;
    if (c == null) return const Column(children: [Skeleton(height: 150), SizedBox(height: 12), Skeleton(height: 110)]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BLab('Challenges', link: 'See all', onLink: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AllChallengesScreen())).then((_) => reload())),
      const SizedBox(height: 10),
      ChallengeList(state: c, reload: reload),
      if (c.past.isNotEmpty) ...[
        const SizedBox(height: 20),
        BLab('Your challenges', link: 'See all', onLink: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AllChallengesScreen()))),
        const SizedBox(height: 10),
        PastChallenges(past: c.past),
      ],
      const SizedBox(height: 20),
      const BLab('Events near you'),
      const SizedBox(height: 10),
      const EventsNearYou(),
    ]);
  }
}

/// This week's challenge (big, with what to do and a frosted camera), then the
/// ones just for fun (compact). Shared by Pitchside and All challenges.
class ChallengeList extends StatelessWidget {
  const ChallengeList({super.key, required this.state, required this.reload, this.funTitle, this.list = false});

  /// The Challenges page shows the fun ones as a list; Pitchside as a swipe row.
  final bool list;

  final ChallengesState state;
  final Future<void> Function() reload;
  final String? funTitle;

  @override
  Widget build(BuildContext context) {
    final c = state;
    final w = c.thisWeek;
    String count(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ChallengeAura(
        challenge: w,
        big: true,
        wide: list,
        label: 'This week',
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChallengeRecordScreen(challenge: w))).then((_) => reload()),
      ),
      if (funTitle != null && c.fun.isNotEmpty) ...[const SizedBox(height: 18), BLab(funTitle!), const SizedBox(height: 2)],
      // The other challenges side by side: the next card peeks in and fades
      // at the right edge, so it's clear you can swipe.
      if (list)
        for (final (n, f) in c.fun.indexed) ...[
          const SizedBox(height: 10),
          AuraCard(
            aura: Modules.challengeAt(n + 1),
            icon: 'trophy',
            image: Modules.photoFor(f.name),
            label: 'Just for fun',
            title: f.name,
            details: [('users', count(f.playersIn)), ('clock', 'Any time')],
            onTap: () => openUpload(context, challenge: f.id, title: f.name).then((_) => reload()),
          ),
        ]
      else if (c.fun.isNotEmpty) ...[
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, box) {
          final cardW = box.maxWidth * .8;
          return ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => const LinearGradient(
                colors: [Colors.white, Colors.white, Color(0x33FFFFFF)],
                stops: [0, .82, 1],
              ).createShader(r),
              // A scrolling row, not a ListView, so the cards set the height
              // (taller with large text, never cut off).
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (i, f) in c.fun.indexed) Padding(
                  padding: EdgeInsets.only(right: i == c.fun.length - 1 ? 0 : 10),
                  child: SizedBox(
                    width: cardW,
                    child: AuraCard(
                      aura: Modules.challengeAt(i + 1),
                      icon: 'trophy',
                      image: Modules.photoFor(f.name),
                      label: 'Just for fun',
                      title: f.name,
                      details: [('users', count(f.playersIn)), ('clock', 'Any time')],
                      onTap: () => openUpload(context, challenge: f.id, title: f.name).then((_) => reload()),
                    ),
                  ),
                ),
                ]),
              ),
          );
        }),
      ],
    ]);
  }
}

/// Your past challenges (canvas "Your challenges"): best result and its band.
class PastChallenges extends StatelessWidget {
  const PastChallenges({super.key, required this.past});

  final List<({String id, String name, String group, String? best, String? band})> past;

  @override
  Widget build(BuildContext context) {
    Band? band(String? label) => Band.values.where((b) => b.label == label).firstOrNull;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Column(children: [
        for (final (i, p) in past.indexed)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: i == past.length - 1 ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.line))),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                  const SizedBox(height: 4),
                  IconDetail(p.group == 'Body' ? 'burst' : 'target', 'Counts towards ${p.group}', size: 12.5),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (p.best != null) Text(p.best!, style: TType.stat.copyWith(fontSize: 18, color: Tk.ink)),
                if (band(p.band) != null) ...[const SizedBox(height: 6), BandPill(band(p.band)!)],
              ]),
            ]),
          ),
      ]),
    );
  }
}

/// Events near you (canvas Pitchside): a date block, the game and where.
class EventsNearYou extends StatefulWidget {
  const EventsNearYou({super.key});

  @override
  State<EventsNearYou> createState() => _EventsNearYouState();
}

class _EventsNearYouState extends State<EventsNearYou> {
  List<Game>? games;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final g = await context.read<AppState>().api.games();
      if (mounted) setState(() => games = g.games);
    } catch (_) {
      if (mounted) setState(() => games = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = games;
    if (g == null) return const Skeleton(height: 80);
    if (g.isEmpty) {
      return Panel(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreateGameScreen())).then((_) => _load()),
        child: const Row(children: [
          IconTile(icon: 'calendar', size: 44),
          SizedBox(width: 12),
          Expanded(child: Text('No games near you yet. Plan one and players nearby can join.', style: TextStyle(fontSize: 13.5, height: 1.4, color: Tk.muted))),
        ]),
      );
    }
    return Column(children: [for (final x in g) Padding(padding: const EdgeInsets.only(bottom: 8), child: EventRow(game: x, onBack: _load))]);
  }
}

/// One event as a row: a date block (day and weekday), title, place and time.
class EventRow extends StatelessWidget {
  const EventRow({super.key, required this.game, this.onBack});

  final Game game;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final g = game;
    return Panel(
      radius: Tk.rTile,
      padding: const EdgeInsets.all(14),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GameScreen(game: g))).then((_) => onBack?.call()),
      child: Row(children: [
        Container(
          width: 46,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: Tk.bg, borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            Text('${g.startsAt.day}', style: TType.stat.copyWith(fontSize: 20, color: Tk.blue)),
            Text(DateFormat('EEE').format(g.startsAt).toUpperCase(), style: TType.eyebrow.copyWith(fontSize: 9.5)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(g.title, style: TType.rowTitle.copyWith(fontSize: 15.5, color: Tk.ink)),
            const SizedBox(height: 4),
            Wrap(spacing: 12, runSpacing: 2, children: [
              if (g.pitch != null) IconDetail('pin', g.pitch!.name, size: 12.5),
              IconDetail('clock', DateFormat('h:mm a').format(g.startsAt).toLowerCase(), size: 12.5),
              IconDetail('users', '${g.interested} interested', size: 12.5),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// All challenges (canvas "8 · All challenges"): this week's, the fun ones,
/// and your past challenges with your best and its band.
class AllChallengesScreen extends StatefulWidget {
  const AllChallengesScreen({super.key});

  @override
  State<AllChallengesScreen> createState() => _AllChallengesScreenState();
}

class _AllChallengesScreenState extends State<AllChallengesScreen> {
  ChallengesState? c;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final x = await context.read<AppState>().api.challenges();
      if (mounted) setState(() => c = x);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final x = c;
    return BPage(
      eyebrow: 'Pitchside',
      title: 'Challenges',
      children: [
        if (x == null)
          const Skeleton(height: 200)
        else ...[
          ChallengeList(state: x, reload: _load, funTitle: 'Just for fun', list: true),
          const BLab('Your past challenges'),
          if (x.past.isEmpty) const EmptyNote('None yet.') else PastChallenges(past: x.past),
          InfoNote('Compared with ${x.comparedWith.isEmpty ? 'players your age' : x.comparedWith} who tried it. Your attempts stay private unless you post them.'),
        ],
      ],
    );
  }
}

/// Before you try (canvas "8 · Before you try"): the challenge card, what to
/// do in numbered steps, a safety note, then Start. Pep counts your try from
/// the video; it stays private unless you post it.
class ChallengeRecordScreen extends StatelessWidget {
  const ChallengeRecordScreen({super.key, required this.challenge});

  final WeeklyChallenge challenge;

  @override
  Widget build(BuildContext context) => BPage(
        children: [
          ChallengeAura(challenge: challenge, big: true, label: 'Challenge of the week'),
          if (challenge.best != null || challenge.tries > 0)
            Panel(
              child: Row(children: [
                Expanded(child: _Num(challenge.best ?? '–', 'Your best', 'trophy')),
                Expanded(child: _Num('${challenge.tries}', 'Your tries', 'camera')),
                Expanded(child: _Num('${challenge.playersIn}', 'Players', 'users')),
              ]),
            ),
          const BLab('What to do'),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              for (final (i, s) in challenge.steps.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Tk.bg),
                      child: Text('${i + 1}', style: TType.rowTitle.copyWith(fontSize: 13, color: context.accent.main)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Padding(padding: const EdgeInsets.only(top: 5), child: Text(s, style: const TextStyle(fontSize: 14.5, height: 1.4, color: Tk.ink)))),
                  ]),
                ),
            ]),
          ),
          const SafetyNote(SafetyNote.drill),
          const InfoNote('Pep counts your try from your video. It stays private unless you post it.'),
        ],
        bottom: BCta('Start', onTap: () => openUpload(context, drill: challenge.drill, challenge: challenge.id, title: challenge.name)),
      );
}

/// One number with its icon and label (Your best, Your tries, Players).
class _Num extends StatelessWidget {
  const _Num(this.value, this.label, this.icon);

  final String value;
  final String label;
  final String icon;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: TType.stat.copyWith(fontSize: 26, color: Tk.ink)),
        const SizedBox(height: 4),
        IconDetail(icon, label, size: 12),
      ]);
}

/// A challenge as an aura card, coloured from the one source ([Modules]),
/// so it looks the same on Home, Pitchside and its own page.
class ChallengeAura extends StatelessWidget {
  const ChallengeAura({super.key, required this.challenge, required this.label, this.big = false, this.onTap, this.body, this.wide = false});

  /// A full-width frosted "Film your go" button at the bottom (the Challenges page).
  final bool wide;

  /// A short line under the card's top (what to do), for the big card on Pitchside.
  final String? body;

  final WeeklyChallenge challenge;
  final String label;
  final bool big;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final w = challenge;
    final days = w.endsOn.difference(DateTime.now()).inDays + 1;
    String count(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';
    return AuraCard(
      aura: Modules.challengeAt(0), // this week's is always orange
      icon: 'trophy',
      image: w.image ?? Modules.photoFor(w.name),
      big: big,
      label: label,
      title: w.name,
      details: [
        if (w.best != null) ('trophy', 'Your best ${w.best}'),
        ('users', count(w.playersIn)),
        ('clock', days <= 1 ? 'Ends today' : 'Ends in $days days'),
      ],
      body: wide && onTap != null
          ? Pressable(
              onTap: onTap,
              semanticLabel: 'Film your go',
              child: Container(
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(999)),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  TIcon('camera', size: 18, color: Colors.white),
                  SizedBox(width: 8),
                  Text('Film your go', style: TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
                ]),
              ),
            )
          : body == null
              ? null
              : Text(body!, style: const TextStyle(fontSize: 14, height: 1.45)),
      trailing: onTap == null || wide ? null : GlassButton(icon: 'camera', label: 'Film your go', size: 48, onTap: onTap),
      onTap: onTap,
    );
  }
}

// ---------------------------------------------------------------- near you

class _Near extends StatelessWidget {
  const _Near({required this.pitches, required this.onChanged});

  final List<Pitch>? pitches;
  final ValueChanged<List<Pitch>> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = pitches;
    final s = context.read<AppState>();
    if (p == null) return const Skeleton(height: 200);
    final region = s.me?.profile.region;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const GamesNearYou(),
      SectionLabel(region == null ? 'Places to play' : 'Places to play · $region'),
      if (p.isEmpty)
        const Panel(child: Text('No pitches added near you yet. Add the one you play on.', style: TextStyle(color: Tk.inkSoft))),
      for (final x in p)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            radius: Tk.rTile,
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PitchGamesScreen(pitchId: x.id))),
            child: Row(children: [
              const IconTile(icon: 'pin', size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(x.name, style: TType.rowTitle.copyWith(fontSize: 15.5, color: Tk.ink)),
                  const SizedBox(height: 4),
                  // Details as icon and text, never pills.
                  Wrap(spacing: 14, runSpacing: 4, children: [
                    IconDetail('ball', '${x.surface[0].toUpperCase()}${x.surface.substring(1)}'),
                    IconDetail('users', x.size),
                    IconDetail('pin', x.town),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    x.confirmed ? 'Confirmed by ${x.confirmations} players' : 'Needs ${x.needs} more player${x.needs == 1 ? '' : 's'} to confirm',
                    style: TextStyle(fontSize: 12, color: x.confirmed ? Tk.faint : Tk.gold),
                  ),
                ]),
              ),
              if (!x.addedByMe && !x.confirmedByMe)
                TextButton(
                  onPressed: () async {
                    try {
                      onChanged(await s.api.confirmPitch(x.id));
                    } catch (e) {
                      if (context.mounted) showToast(context, "Couldn't confirm it", detail: '$e', ok: false);
                    }
                  },
                  child: const Text('Confirm'),
                ),
            ]),
          ),
        ),
      const SizedBox(height: 6),
      const Text('Pitches players add show here once 2 other players confirm them.', style: TextStyle(fontSize: 12, color: Tk.faint)),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: () async {
          final p = await showAddPitchSheet(context);
          if (p != null) onChanged(p);
        },
        child: const Text('Add a pitch'),
      ),
    ]);
  }

}

/// Add a pitch (Near you, and the pitch picker when you plan a game). Returns
/// the pitches near you afterwards, or null if you closed the sheet.
Future<List<Pitch>?> showAddPitchSheet(BuildContext context) async {
    List<Pitch>? out;
    final s = context.read<AppState>();
    var name = '', town = '', surface = 'grass', size = '5-a-side';
    await showEditSheet<void>(
      context,
      title: 'Add a pitch',
      child: StatefulBuilder(
        builder: (ctx, setSheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(decoration: const InputDecoration(labelText: 'Name', hintText: 'Bantama community field'), onChanged: (v) => setSheet(() => name = v)),
          const SizedBox(height: 10),
          TextField(decoration: const InputDecoration(labelText: 'Town', hintText: 'Kumasi'), onChanged: (v) => setSheet(() => town = v)),
          const SizedBox(height: 14),
          SingleChips<String>(
            options: const {'grass': 'Grass', 'astro': 'Astro', 'dirt': 'Dirt', 'sand': 'Sand', 'indoor': 'Indoor'},
            value: surface,
            onChanged: (v) => setSheet(() => surface = v),
          ),
          const SizedBox(height: 10),
          SingleChips<String>(
            options: const {'5-a-side': '5-a-side', '7-a-side': '7-a-side', 'full size': 'Full size'},
            value: size,
            onChanged: (v) => setSheet(() => size = v),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: name.trim().length < 3 || town.trim().length < 2
                ? null
                : () async {
                    try {
                      out = await s.api.addPitch(name: name.trim(), surface: surface, size: size, town: town.trim());
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } catch (e) {
                      if (ctx.mounted) showToast(ctx, "Couldn't add it", detail: '$e', ok: false, aboveTabs: false);
                    }
                  },
            child: const Text('Add pitch'),
          ),
        ]),
      ),
    );
    return out;
}

// ---------------------------------------------------------------- opportunities

class _Opportunities extends StatelessWidget {
  const _Opportunities();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Trials, academy open days and school trials', style: TType.rowTitle.copyWith(color: Tk.ink)),
        const SizedBox(height: 6),
        const Text("Coming later. They'll show here when they're near you. Only real, checked opportunities.",
            style: TextStyle(fontSize: 13.5, height: 1.45, color: Tk.muted)),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text("Tell me when there's one near me"),
          value: s.settings.notifyOpportunities,
          onChanged: (v) => s.saveSettings({'notifyOpportunities': v}),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------- one try

/// Pep counted it (canvas: "10 · Pep counted it"): the challenge card with
/// what Pep measured under the name ("19 Counted · New best"), a frosted
/// "Watch your try", then how it compares: this try, your last best and the
/// challenge average, with the challenge best in a small note. Then Try again.
/// While Pep is still watching the clip, he says so (watching mood).
class ChallengeResultScreen extends StatefulWidget {
  const ChallengeResultScreen({super.key, required this.videoId});

  final String videoId;

  @override
  State<ChallengeResultScreen> createState() => _ChallengeResultScreenState();
}

class _ChallengeResultScreenState extends State<ChallengeResultScreen> {
  TryResult? r;
  ChallengesState? ch;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AppState>().api;
    try {
      final x = await api.challengeTry(widget.videoId);
      ChallengesState? c;
      try {
        c = await api.challenges();
      } catch (_) {}
      if (mounted) {
        setState(() {
          r = x;
          ch = c;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = r;
    if (failed) return BPage(children: [StateView.error(onRetry: _load)]);
    if (x == null) return const BPage(children: [Skeleton(height: 170), Skeleton(height: 200)]);
    final aura = Modules.challenge(x.name);
    final week = ch?.thisWeek;
    final isThisWeek = week != null && week.id == x.challengeId;
    // Bars are scaled so the best number is the longest (for a time, the shortest time).
    final values = [x.thisTry, x.lastBest, x.average].whereType<double>().toList();
    double frac(double? v) {
      if (v == null || values.isEmpty) return 0;
      final top = values.reduce((a, b) => a > b ? a : b);
      final low = values.reduce((a, b) => a < b ? a : b);
      if (!x.lower) return top == 0 ? 0 : v / top;
      return v == 0 ? 0 : (low / v).clamp(0, 1);
    }

    Widget bar(String label, double? v, {bool mine = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, style: TextStyle(fontSize: 13.5, color: mine ? Tk.ink : Tk.muted))),
              Text(x.show(v), style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
            ]),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                height: 10,
                child: Stack(children: [
                  const Positioned.fill(child: ColoredBox(color: Color(0xFF1E1E1E))),
                  FractionallySizedBox(widthFactor: frac(v).toDouble(), heightFactor: 1, child: ColoredBox(color: mine ? context.accent.main : const Color(0xFF4A4A4A))),
                ]),
              ),
            ),
          ]),
        );

    final head = Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(gradient: aura.gradient, borderRadius: BorderRadius.circular(Tk.rCard)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ClipOval(
            child: SizedBox(
              width: 64,
              height: 64,
              child: isThisWeek && week.image != null ? Image.network(week.image!, fit: BoxFit.cover) : Image.asset(Modules.photoFor(x.name), fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('YOUR TRY', style: TType.eyebrow.copyWith(color: aura.label)),
              const SizedBox(height: 4),
              Text(x.name, style: TType.cardTitle.copyWith(color: Colors.white)),
              const SizedBox(height: 6),
              if (x.counting)
                Row(children: [
                  const PepFace(PepMood.counting, size: 18, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(x.timed ? 'Pep is timing it…' : 'Pep is counting…', style: TextStyle(fontSize: 14, color: aura.detail)),
                ])
              else
                Text.rich(
                  TextSpan(children: [
                    TextSpan(
                      text: x.show(x.thisTry),
                      style: const TextStyle(fontFamily: TType.display, fontSize: 22, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                    TextSpan(text: x.timed ? '  Timed' : '  Counted', style: TextStyle(fontSize: 14, color: aura.detail)),
                    if (x.newBest) ...[
                      const TextSpan(text: '   '),
                      const WidgetSpan(alignment: PlaceholderAlignment.middle, child: TIcon('trophy', size: 14, color: Colors.white)),
                      const TextSpan(text: ' New best', style: TextStyle(fontSize: 14, color: Colors.white)),
                    ],
                  ]),
                ),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Pressable(
          onTap: () => Navigator.of(context).maybePop(),
          semanticLabel: 'Watch your try',
          child: const Glass(
            strong: true,
            child: SizedBox(
              height: 50,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                TIcon('play', size: 14, color: Colors.white),
                SizedBox(width: 8),
                Text('Watch your try', style: TextStyle(fontFamily: TType.display, fontSize: 15.5, fontWeight: FontWeight.w600, color: Colors.white)),
              ]),
            ),
          ),
        ),
      ]),
    );
    return BPage(
      children: [
        head,
        if (x.counting)
          const BPepNote(mood: PepMood.watching, text: "I'm watching your clip. Your number and how it compares show here in a few minutes.")
        else ...[
          const BLab('How it compares'),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              bar('This try', x.thisTry, mine: true),
              bar('Your last best', x.lastBest),
              bar('Challenge average', x.average),
              if (x.best != null) ...[
                const SizedBox(height: 6),
                IconDetail('trophy', 'Challenge best: ${x.show(x.best)} · ${x.players} player${x.players == 1 ? '' : 's'} this week', size: 12.5),
              ],
            ]),
          ),
          BPepNote(
            mood: x.newBest ? PepMood.happy : PepMood.reading,
            text: x.newBest
                ? 'A new best. Same set-up next time, so the numbers compare fairly.'
                : 'Not your best this time. Film from the same spot next time, so the numbers compare fairly.',
          ),
          const InfoNote('Pep measured this from your video. Video can be off if the camera is far away or shaky.'),
        ],
      ],
      bottom: isThisWeek ? BCta('Try again', onTap: () => openUpload(context, drill: week.drill, challenge: week.id, title: week.name)) : null,
    );
  }
}
