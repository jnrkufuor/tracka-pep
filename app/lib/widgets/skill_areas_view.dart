import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../theme/theme.dart';
import 'board.dart';
import 'ds.dart';

/// Me › Growth: "What scouts look for", group by group (canvas: Me, and the
/// "Rating system" board). Each measured area shows its band, the measured
/// average, confidence dots and a trend; the rest say why they aren't rated.
/// No overall score anywhere.
class SkillAreasView extends StatefulWidget {
  const SkillAreasView({super.key, required this.areas, this.onOpen});

  final SkillAreas areas;

  /// Open one skill's own page (from "More about it" inside the card).
  final ValueChanged<SkillItem>? onOpen;

  static Trend trendOf(String t) => switch (t) {
        'growing' => Trend.growing,
        'steady' => Trend.steady,
        'dipping' => Trend.dipping,
        _ => Trend.fresh,
      };

  @override
  State<SkillAreasView> createState() => _SkillAreasViewState();
}

class _SkillAreasViewState extends State<SkillAreasView> {
  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final areas = widget.areas;
    // Me › Skills, like a phone's Settings list: each group is one rounded
    // block of rows. A lime dot = matters most for your position, grey = the
    // rest. Each row has an arrow and opens its own page.
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final g in areas.groups)
        if (g.items.any((i) => i.state != 'cant_see' && i.state != 'coming_later')) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Row(children: [
              TIcon(_groupIcon(g.name), size: 14, color: Tk.muted),
              const SizedBox(width: 8),
              Text(g.name.toUpperCase(), style: TType.eyebrow),
            ]),
          ),
          // Round 5: a list, so no panel (option D).
          Panel(
            flat: true,
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final (k, it) in g.items.where((i) => i.state != 'cant_see' && i.state != 'coming_later').indexed) ...[
                if (k > 0) const Padding(padding: EdgeInsets.only(left: 38), child: Divider(height: 1)),
                _SkillRow(item: it, onTap: widget.onOpen == null ? null : () => widget.onOpen!(it)),
              ],
            ]),
          ),
        ],
      const SizedBox(height: 12),
      Row(children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: a.main, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        const Expanded(child: Text('Matters most for your position', style: TextStyle(fontSize: 13, color: Tk.muted))),
      ]),
    ]);
  }
}

class _SkillRow extends StatelessWidget {
  const _SkillRow({required this.item, this.onTap});

  final SkillItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final it = item;
    // Your own measurement, never a band or a comparison (UX spec v1.1, D3).
    final value = it.measured ? it.average : null;
    return Pressable(
      onTap: onTap,
      semanticLabel: '${it.name}${it.key ? ', matters most' : ''}, ${value ?? it.stateLabel}',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
        child: Row(children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: it.key ? a.main : const Color(0xFF4A4A4A), shape: BoxShape.circle),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(it.name, style: TType.rowTitle.copyWith(fontSize: 15.5, color: it.measured ? Tk.ink : Tk.inkSoft))),
          const SizedBox(width: 8),
          if (it.measured && it.trend == 'growing') Padding(padding: const EdgeInsets.only(right: 6), child: TIcon('up', size: 14, color: a.main, stroke: 5)),
          // A fixed, narrow column of short values so every row lines up
          // (Stage 7b): the number and unit, or a dash when not seen yet.
          SizedBox(
            width: 64,
            child: Text(it.short,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: value != null ? Tk.inkSoft : Tk.faint)),
          ),
          const SizedBox(width: 10),
          const TIcon('chevron', size: 12, color: Tk.muted),
        ]),
      ),
    );
  }
}

String _groupIcon(String group) => switch (group.toLowerCase()) {
      'skills' => 'ball',
      'reading the game' => 'vision',
      'body' => 'pace',
      'attitude' => 'heart',
      _ => 'target',
    };

/// One skill (canvas "2 · One skill"): how it's going, what it is, why it
/// matters, what Pep measured and how sure Pep is. Everything but the
/// measurement shows even before Pep has seen it, so the page always explains
/// itself. No score out of 100.
class SkillScreen extends StatelessWidget {
  const SkillScreen({super.key, required this.item, required this.group, required this.comparedWith});

  final SkillItem item;
  final String group;
  final String comparedWith;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    Widget block(String title, String text) => Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
            const SizedBox(height: 6),
            Text(text, style: const TextStyle(fontSize: 14, height: 1.5, color: Tk.inkSoft)),
          ]),
        );
    return BPage(
      eyebrow: group.isEmpty ? null : group,
      title: item.name,
      gap: 14,
      children: [
        // Stage 7c: "Key skill" first; no "New" (it said nothing useful).
        Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (item.key) BChip('Key skill', color: a.on, background: a.main),
          BChip(item.measured ? 'Measured' : item.stateLabel, color: Tk.inkSoft, background: Tk.field),
          if (item.measured && item.trend != 'new') TrendTag(SkillAreasView.trendOf(item.trend)),
        ]),
        if (item.what != null) block('What this is', item.what!),
        if (item.why != null) block('Why it matters', item.why!),
        const BLab('What Pep measured'),
        if (item.measured)
          Panel(
            // Stage 7c: the result as one clear line (number right, words
            // under), then how sure Pep is. No "Your average" label.
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: Text('Your result', style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink))),
                Text(item.short, style: TType.stat.copyWith(fontSize: 28, color: a.main)),
              ]),
              if (item.average != null && item.average != item.short) ...[
                const SizedBox(height: 2),
                Text(item.average!, style: bNote),
              ],
              const SizedBox(height: 14),
              const Divider(height: 1, color: Tk.line),
              const SizedBox(height: 14),
              SureMeter(confidence: Confidence.fromName(item.confidence), measurements: item.measurements),
            ]),
          )
        else
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.stateLabel, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
              const SizedBox(height: 6),
              Text(
                item.state == 'coming_later' || item.state == 'cant_see'
                    ? "Pep can't measure this from video yet. Until then, ask your coach how you're doing."
                    : item.howToMeasure ?? 'Film a match or do a test and Pep will start measuring it.',
                style: const TextStyle(fontSize: 14, height: 1.5, color: Tk.inkSoft),
              ),
            ]),
          ),
        const InfoNote(InfoNote.measured),
      ],
    );
  }
}

/// How sure Pep is, as three bars that fill up (canvas "How sure Pep is"):
/// Not sure yet → Fairly sure → Sure, with what it means and how to firm it up.
class SureMeter extends StatelessWidget {
  const SureMeter({super.key, required this.confidence, required this.measurements});

  final Confidence confidence;
  final int measurements;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final (word, means) = switch (confidence) {
      Confidence.high => ('Sure', 'Recent and steady.'),
      Confidence.medium => ('Fairly sure', 'One more video or test makes it firm.'),
      Confidence.low => ('Not sure yet', 'A retest helps.'),
    };
    return Semantics(
      label: 'How sure Pep is: $word',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('How sure Pep is', style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
          const Spacer(),
          Text(word, style: TType.rowTitle.copyWith(fontSize: 14, color: Tk.ink)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: i < confidence.dots ? 1 : 0),
                duration: Duration(milliseconds: 400 + i * 120),
                curve: Curves.easeOutCubic,
                builder: (_, t, __) => Container(
                  height: 8,
                  decoration: BoxDecoration(color: const Color(0xFF26281F), borderRadius: BorderRadius.circular(99)),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: t,
                    child: Container(decoration: BoxDecoration(color: a.main, borderRadius: BorderRadius.circular(99))),
                  ),
                ),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 8),
        Text('From $measurements ${measurements == 1 ? 'video or test' : 'videos and tests'}. $means', style: bNote),
      ]),
    );
  }
}

/// The four skill areas (canvas "2b · The four skill areas"): what each one is
/// about and what's in it. Scouts look at all four, for every position.
class AreasScreen extends StatelessWidget {
  const AreasScreen({super.key});

  static const areas = [
    ('Skills', 'ball', 'What you do with the ball.', ['Controlling it cleanly when it arrives', 'Passing, especially forward', 'Using both feet']),
    ('Reading the game', 'vision', 'What you see and decide before the ball comes.', ['Looking around before you get it', 'Finding space', 'Knowing where the next pass goes']),
    ('Body', 'pace', 'Speed, strength and running all game.', ['Speed over short distances', 'Up and down the pitch', 'Strength in duels']),
    ('Attitude', 'heart', 'How you play when it matters.', ['Always wants the ball', 'Winning it back', 'Bouncing back after a mistake']),
  ];

  @override
  Widget build(BuildContext context) => BPage(
        eyebrow: 'Your skill profile',
        title: 'The four areas',
        sub: 'Scouts look at these. Pep fills them in from your videos and tests.',
        children: [
          for (final (name, icon, what, items) in areas)
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  IconTile(icon: icon, color: context.accent.main, size: 40),
                  const SizedBox(width: 12),
                  Expanded(child: Text(name, style: TType.rowTitle.copyWith(fontSize: 17, color: Tk.ink))),
                ]),
                const SizedBox(height: 10),
                Text(what, style: const TextStyle(fontSize: 14, height: 1.45, color: Tk.muted)),
                const SizedBox(height: 8),
                for (final x in items)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(width: 5, height: 5, margin: const EdgeInsets.only(top: 7, right: 8), decoration: const BoxDecoration(color: Tk.lab, shape: BoxShape.circle)),
                      Expanded(child: Text(x, style: const TextStyle(fontSize: 13.5, height: 1.45, color: Tk.lab))),
                    ]),
                  ),
              ]),
            ),
          BRow(
            icon: 'users',
            title: 'What scouts look for, by position',
            divider: false,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PositionsScreen())),
          ),
        ],
      );
}

/// What scouts look for, by position (canvas: a Position dropdown with every
/// position, then what matters most for it in each area).
class PositionsScreen extends StatefulWidget {
  const PositionsScreen({super.key});

  @override
  State<PositionsScreen> createState() => _PositionsScreenState();
}

class _PositionsScreenState extends State<PositionsScreen> {
  String pos = 'CM';
  bool open = false;

  static const groups = [
    ('Goalkeeper', [('GK', 'Goalkeeper', 4)]),
    ('Defence', [('CB', 'Centre back', 2), ('RB', 'Right back', 5), ('LB', 'Left back', 5), ('RWB', 'Right wing back', 5), ('LWB', 'Left wing back', 5)]),
    ('Midfield', [('CDM', 'Defensive midfield', 7), ('CM', 'Central midfield', 0), ('CAM', 'Attacking midfield', 6), ('RM', 'Right midfield', 1), ('LM', 'Left midfield', 1)]),
    ('Attack', [('RW', 'Right winger', 1), ('LW', 'Left winger', 1), ('CF', 'Centre forward', 3), ('ST', 'Striker', 3)]),
  ];

  /// (skill, matters most) per family, in the four areas' order (3, 2, 2, 2).
  static const families = <int, List<(String, bool)>>{
    0: [('Passing forward', true), ('Weaker foot', false), ('Receiving on the half-turn', true), ('Looking around before the ball comes', true), ('Finding space', false), ('Speed over short distances', false), ('Up and down the pitch', true), ('Always wants the ball', true), ('Winning it back', false)],
    1: [('Beating a player 1 v 1', true), ('Crossing', true), ('Weaker foot', false), ('Timing runs in behind', true), ('Knowing when to go inside', false), ('Speed over short distances', true), ('Repeat sprints', true), ('Brave on the ball', true), ('Tracking back', false)],
    2: [('Clean tackles', true), ('Headers', true), ('Passing out from the back', false), ('Reading danger early', true), ('Holding the line', false), ('Strength in duels', true), ('Recovery speed', false), ('Talks and organises', false), ('Wins it back', true)],
    3: [('Finishing with both feet', true), ('First touch in the box', true), ('Hold-up play', false), ('Movement in the box', true), ('Pressing from the front', false), ('Speed over short distances', true), ('Strength in duels', false), ('Wants the ball in big moments', true), ('Bounces back after a miss', false)],
    4: [('Handling crosses', true), ('Shot stopping', true), ('Passing with both feet', false), ('Starting position', true), ('Coming off the line', false), ('Reactions', true), ('Spring', false), ('Commands the box', true), ('Bounces back after a goal', false)],
    5: [('Crossing from wide', true), ('Clean tackles', true), ('Passing down the line', false), ('Tracking the runner', true), ('Knowing when to overlap', true), ('Up and down the flank', true), ('Recovery speed', false), ('Wins it back', true), ('Talks to the winger', false)],
    6: [('Passing into the striker', true), ('Turning in tight spaces', true), ('Shooting from outside the box', false), ('Finding pockets between the lines', true), ('Spotting the run', true), ('Quick feet over short distances', false), ('Balance under pressure', true), ('Always wants the ball', true), ('Pressing from the front', false)],
    7: [('Passing forward', true), ('Clean tackles', true), ('Receiving on the half-turn', false), ('Screening the back four', true), ('Reading danger early', true), ('Strength in duels', true), ('Up and down the pitch', false), ('Wins it back', true), ('Talks and organises', false)],
  };

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final all = [for (final g in groups) ...g.$2];
    final cur = all.firstWhere((x) => x.$1 == pos);
    final skills = families[cur.$3]!;
    const areaNames = ['Skills', 'Reading the game', 'Body', 'Attitude'];
    const counts = [3, 2, 2, 2];
    return BPage(
      eyebrow: 'Skill profile',
      title: 'What scouts look for',
      sub: 'Same four areas for every position. What matters most changes.',
      gap: 12,
      children: [
        Pressable(
          onTap: () => setState(() => open = !open),
          semanticLabel: 'Position: ${cur.$2}',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(999)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Position', style: TextStyle(fontSize: 12, color: Tk.muted)),
                  Text.rich(TextSpan(children: [
                    TextSpan(text: cur.$2, style: TType.rowTitle.copyWith(color: Tk.ink)),
                    TextSpan(text: ' · ${cur.$1}', style: TType.rowTitle.copyWith(color: Tk.muted)),
                  ])),
                ]),
              ),
              RotatedBox(quarterTurns: open ? 3 : 1, child: const TIcon('chevron', size: 16, color: Tk.ink)),
            ]),
          ),
        ),
        if (open)
          Panel(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final g in groups) ...[
                Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 4), child: Text(g.$1.toUpperCase(), style: TType.eyebrow)),
                for (final x in g.$2)
                  Pressable(
                    onTap: () => setState(() {
                      pos = x.$1;
                      open = false;
                    }),
                    semanticLabel: x.$2,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                      child: Row(children: [
                        SizedBox(width: 44, child: Text(x.$1, style: TType.rowTitle.copyWith(fontSize: 13, color: Tk.muted))),
                        Expanded(child: Text(x.$2, style: const TextStyle(fontSize: 15, color: Tk.ink))),
                        if (x.$1 == pos) TIcon('check', size: 16, color: a.main, stroke: 6),
                      ]),
                    ),
                  ),
              ],
            ]),
          ),
        Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: a.main, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          const Text('Matters most for this position', style: TextStyle(fontSize: 13, color: Tk.muted)),
        ]),
        for (var g = 0; g < 4; g++) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Row(children: [
              TIcon(_groupIcon(areaNames[g]), size: 14, color: Tk.muted),
              const SizedBox(width: 8),
              Text(areaNames[g].toUpperCase(), style: TType.eyebrow),
            ]),
          ),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              for (var i = 0; i < counts[g]; i++)
                Builder(builder: (_) {
                  final (name, most) = skills[counts.take(g).fold<int>(0, (x, y) => x + y) + i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: most ? a.main : const Color(0xFF2E2E2E), shape: BoxShape.circle)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(name, style: TType.rowTitle.copyWith(fontSize: 14.5, color: most ? Tk.ink : Tk.muted))),
                    ]),
                  );
                }),
            ]),
          ),
        ],
      ],
    );
  }
}
