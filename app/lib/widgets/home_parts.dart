// The building blocks of Home's sections (Round 7):
//
//   (top card, no heading)   the one thing that matters most right now
//   Your week                 a strip of the week; under it, what's on today
//   Your game                 small tiles (and the portfolio card)
//   On Pitchside              the Reels row
//   Play                      a carousel of compact challenge and game cards
//
// Concept: a FIXED STRUCTURE. Every section has a fixed place and shape, so
// Home looks the same every day and only what's inside changes; the goal only
// decides what leads and which section sits higher (handbook chapter 09,
// exercise 49).

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../theme/theme.dart';
import 'ds.dart';

/// What a day item is, as a colour and a word. One meaning per colour,
/// everywhere: green Pep, red team, blue games, orange tests and challenges.
/// One colour per kind of thing, everywhere the schedule shows (Stage 7f:
/// Home's week strip, the week list and the month all match the legend):
/// Pep purple, team your colour, matches and games gold, school stone.
/// Stage 7g round 3: every kind's colour comes from [Kinds] ([team] is
/// kept so callers needn't change). Null for rest: nothing to show.
Color? scheduleColour(String kind, {required Color team, String? mode}) =>
    Kinds.of(kind, mode: mode) == 'rest' ? null : Kinds.colour(kind, mode: mode);

/// A thing on the week, as (colour, words), for the week strip. Null for
/// rest days (nothing to show).
(Color, String)? weekKind(WeekItem i, {Color team = Tk.stone}) {
  final c = scheduleColour(i.kind, team: team, mode: i.mode);
  if (c == null) return null;
  return (
    c,
    switch (i.kind) {
      'pep' => 'Pep session',
      'test' => 'Test',
      'team' => 'Team',
      'school' => 'School',
      'match' => 'Match',
      'game' => 'Game',
      _ => i.title,
    },
  );
}

/// The week as seven small days. Each day shows a dot per thing on it; under
/// the strip, the words for today (or the day you tapped). Tapping the day
/// again opens My plan.
class WeekStrip extends StatefulWidget {
  const WeekStrip({super.key, required this.week, required this.onOpen, this.challengeEnds});

  final Week week;
  final VoidCallback onOpen;

  /// This week's challenge closes this day (an orange dot).
  final DateTime? challengeEnds;

  @override
  State<WeekStrip> createState() => _WeekStripState();
}

class _WeekStripState extends State<WeekStrip> {
  int? _picked;

  bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  List<(Color, String)> _on(WeekDay d) {
    // Stage 7e: the countdown day first, in gold (as on the calendar).
    final out = <(Color, String)>[if (d.countdown != null) (Tk.gold, d.countdown!)];
    for (final i in d.items) {
      final k = weekKind(i, team: context.accent.main);
      if (k != null && !out.any((o) => o.$2 == k.$2)) out.add(k);
    }
    final ends = widget.challengeEnds;
    if (ends != null && _same(ends, d.date)) out.add((Tk.orange, 'Challenge ends'));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.week.days;
    final today = days.indexWhere((d) => d.isToday);
    final at = _picked ?? (today < 0 ? 0 : today);
    final day = days[at];
    final on = _on(day);
    final a = context.accent;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (final (i, d) in days.indexed) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: Semantics(
              button: true,
              selected: i == at,
              label: '${DateFormat('EEEE d MMMM').format(d.date)}: ${_on(d).map((x) => x.$2).join(', ').ifEmpty('nothing on')}',
              excludeSemantics: true,
              child: Pressable(
                onTap: () => i == at ? widget.onOpen() : setState(() => _picked = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.fromLTRB(0, 9, 0, 8),
                  decoration: BoxDecoration(color: i == at ? a.main : Tk.card, borderRadius: BorderRadius.circular(16)),
                  child: Column(children: [
                    Text(DateFormat('E').format(d.date).substring(0, 1),
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: (i == at ? a.on : Tk.ink).withValues(alpha: .7))),
                    const SizedBox(height: 3),
                    Text('${d.date.day}', style: TType.rowTitle.copyWith(fontSize: 16, color: i == at ? a.on : Tk.ink)),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 6,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        for (final (j, k) in _on(d).take(3).indexed) ...[
                          if (j > 0) const SizedBox(width: 3),
                          Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: i == at ? a.on : k.$1)),
                        ],
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ],
      ]),
      const SizedBox(height: 10),
      // What's on the day: just the words, each with its colour.
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Wrap(spacing: 16, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(at == today ? 'TODAY' : DateFormat('EEE d').format(day.date).toUpperCase(),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: .8, color: Tk.muted)),
          if (on.isEmpty) const Text('Nothing on', style: TextStyle(fontSize: 13, color: Tk.muted)),
          for (final k in on)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: k.$1)),
              const SizedBox(width: 6),
              Text(k.$2, style: TType.rowTitle.copyWith(fontSize: 13.5, color: Tk.ink)),
            ]),
        ]),
      ),
    ]);
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// A small tile for Your game: a glass icon, a coloured label, one short
/// value ("2 skills", "1 video", "0.5 s faster"). Something new gets the
/// neon dot on the corner; never a word.
class MiniTile extends StatelessWidget {
  const MiniTile({super.key, required this.icon, required this.colour, required this.label, required this.value, required this.onTap, this.fresh = false});

  final String icon;
  final Color colour;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool fresh;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$label. $value${fresh ? '. Something new' : ''}',
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: Stack(clipBehavior: Clip.none, children: [
            Container(
              // At least 68 tall; it grows with large text instead of overflowing.
              constraints: const BoxConstraints(minHeight: CardSize.tile),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                Container(width: 36, height: 36, alignment: Alignment.center, decoration: JobCircle.of(colour), child: TIcon(icon, size: 16, color: JobCircle.on(colour), solid: true)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1, color: colour)),
                    const SizedBox(height: 2),
                    Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 14.5, color: Tk.ink)),
                  ]),
                ),
              ]),
            ),
            if (fresh)
              Positioned(
                top: -3,
                right: -3,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.accent.main,
                    border: Border.all(color: Colors.black, width: 3),
                    boxShadow: [BoxShadow(color: context.accent.main.withValues(alpha: .6), blurRadius: 10)],
                  ),
                ),
              ),
          ]),
        ),
      );
}

/// Tiles two to a row.
class MiniGrid extends StatelessWidget {
  const MiniGrid({super.key, required this.tiles});

  final List<Widget> tiles;

  // Stage 7f: fluid. Tiles go two to a row, the same height; an odd one
  // out at the end takes the whole row instead of leaving a gap.
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < tiles.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 8),
          if (i + 1 < tiles.length)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: tiles[i]),
                const SizedBox(width: 8),
                Expanded(child: tiles[i + 1]),
              ]),
            )
          else
            tiles[i],
        ],
      ]);
}

/// The portfolio as a card: the videos on your player card as thumbnails,
/// with empty "+" slots up to six.
class PortfolioCard extends StatelessWidget {
  const PortfolioCard({super.key, required this.clips, required this.onTap, this.max = 6});

  final List<Video> clips;
  final VoidCallback onTap;
  final int max;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final shown = clips.take(4).toList();
    return Semantics(
      button: true,
      label: 'Portfolio. ${clips.length} of $max videos on your card',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(26)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(width: 38, height: 38, alignment: Alignment.center, decoration: JobCircle.of(a.main), child: TIcon('portfolio', size: 17, color: JobCircle.on(a.main), solid: true)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('PORTFOLIO', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, letterSpacing: 1, color: a.main)),
                  Text(clips.isEmpty ? 'Pick your best videos' : '${clips.length} ${clips.length == 1 ? 'video' : 'videos'} on your card',
                      style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                ]),
              ),
              const TIcon('chevron', size: 14, color: Tk.muted),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 3 / 4,
                    child: i < shown.length
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Stack(fit: StackFit.expand, children: [
                              const ColoredBox(color: Tk.field),
                              if (shown[i].thumbnailUrl != null)
                                Image.network(shown[i].thumbnailUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                              const Positioned(left: 6, bottom: 6, child: TIcon('play', size: 11, color: Colors.white)),
                            ]),
                          )
                        : DecoratedBox(
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF2A2A2A), width: 1.5)),
                            child: const Center(child: TIcon('plus', size: 16, color: Tk.muted)),
                          ),
                  ),
                ),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}

/// A compact game card for the Play carousel: the game's photo, its name and
/// when, and the round play button.
class CompactGameCard extends StatelessWidget {
  const CompactGameCard({super.key, required this.game, required this.onTap, this.label = 'GAME NEAR YOU'});

  final Game game;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$label. ${game.title}. ${DateFormat('EEE d MMM, h:mm a').format(game.startsAt)}',
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: CardSize.compact),
              child: Stack(children: [
                Positioned.fill(child: Image.asset(Modules.photos['pitch']!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Tk.card))),
                const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xCC000000), Color(0x59000000)])))),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1, color: Colors.white)),
                        const SizedBox(height: 4),
                        Text(game.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 15.5, color: Colors.white)),
                        const SizedBox(height: 4),
                        Row(children: [
                          const TIcon('calendar', size: 11, color: Colors.white),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(DateFormat('EEE d MMM · h:mm a').format(game.startsAt),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Colors.white)),
                          ),
                        ]),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    const GlassButton(icon: 'play', label: 'Open the game', size: 40),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Play's carousel: compact cards side by side, 80% wide so the next one
/// peeks in, fading at the right edge so it's clear you can swipe.
class PlayCarousel extends StatelessWidget {
  const PlayCarousel({super.key, required this.cards});

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    if (cards.length == 1) return cards.first;
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth * .8;
      // A row in a sideways scroll takes the height of its tallest card.
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, c) in cards.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              SizedBox(width: w, child: c),
            ],
          ]),
        ),
      );
    });
  }
}
