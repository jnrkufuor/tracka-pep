import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../theme/theme.dart';
import 'board.dart';
import 'ds.dart';
import 'pep.dart';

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
  final Set<String> _open = {};

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final areas = widget.areas;
    // Me › Skills: each skill is its own small card with an arrow, so it
    // reads as something to tap. Tap opens it in place (an ACCORDION) with
    // what Pep saw, or what to film so he can see it.
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final g in areas.groups)
        if (g.items.any((i) => i.state != 'cant_see' && i.state != 'coming_later')) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 10),
            child: Row(children: [
              TIcon(_groupIcon(g.name), size: 14, color: Tk.muted),
              const SizedBox(width: 8),
              Text(g.name.toUpperCase(), style: TType.eyebrow),
            ]),
          ),
          for (final it in g.items.where((i) => i.state != 'cant_see' && i.state != 'coming_later'))
            _SkillCard(
              item: it,
              comparedWith: areas.comparedWith,
              open: _open.contains(it.id),
              onToggle: () => setState(() => _open.contains(it.id) ? _open.remove(it.id) : _open.add(it.id)),
              onMore: widget.onOpen == null ? null : () => widget.onOpen!(it),
            ),
        ],
      const SizedBox(height: 8),
      Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: a.main.withValues(alpha: .6))),
          child: Text('Key', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: a.main)),
        ),
        const SizedBox(width: 8),
        const Expanded(child: Text('Matters most for your position', style: TextStyle(fontSize: 13, color: Tk.muted))),
      ]),
    ]);
  }
}

class _SkillCard extends StatelessWidget {
  const _SkillCard({required this.item, required this.comparedWith, required this.open, required this.onToggle, this.onMore});

  final SkillItem item;
  final String comparedWith;
  final bool open;
  final VoidCallback onToggle;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final it = item;
    final band = it.measured ? Band.fromName(it.band) : null;
    final d = Motion.of(context, Motion.select);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: onToggle,
        semanticLabel: '${it.name}, ${band?.word ?? it.stateLabel}. ${open ? 'Close' : 'Open'}',
        child: AnimatedContainer(
          duration: d,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: BoxDecoration(
            color: open ? Tk.card2 : Tk.field,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(it.name, style: TType.rowTitle.copyWith(fontSize: 15.5, color: it.measured ? Tk.ink : Tk.inkSoft)),
                  if (it.key)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: a.main.withValues(alpha: .6))),
                      child: Text('Key', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: a.main)),
                    ),
                ]),
              ),
              const SizedBox(width: 8),
              if (it.measured && it.trend == 'growing') Padding(padding: const EdgeInsets.only(right: 6), child: TIcon('up', size: 14, color: a.main, stroke: 5)),
              if (band != null) BandPill(band) else Text(it.stateLabel, style: const TextStyle(fontSize: 12.5, color: Tk.faint)),
              const SizedBox(width: 8),
              AnimatedRotation(
                turns: open ? .25 : 0,
                duration: d,
                curve: Curves.easeOutCubic,
                child: const TIcon('chevron', size: 12, color: Tk.muted),
              ),
            ]),
            // The accordion: slides open, never jumps.
            AnimatedSize(
              duration: d,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: !open
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          it.measured
                              ? '${it.average ?? 'Measured'}. Compared with $comparedWith.'
                              : it.howToMeasure ?? 'Film a clip or do a test and Pep fills this in.',
                          style: const TextStyle(fontSize: 13.5, height: 1.45, color: Tk.muted),
                        ),
                        if (onMore != null) ...[
                          const SizedBox(height: 8),
                          SeeAll('More about it', onTap: onMore!),
                        ],
                      ]),
                    ),
            ),
          ]),
        ),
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

/// One skill area (canvas: Me › One skill area): its band, how sure Pep is,
/// which way it's going, and what Pep measures. No score out of 100.
class SkillScreen extends StatelessWidget {
  const SkillScreen({super.key, required this.item, required this.group, required this.comparedWith});

  final SkillItem item;
  final String group;
  final String comparedWith;

  @override
  Widget build(BuildContext context) {
    final band = item.measured ? Band.fromName(item.band) : null;
    return BPage(
      topNote: group,
      title: item.name,
      children: [
        if (band != null)
          Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            BandPill(band),
            ConfidenceDots(Confidence.fromName(item.confidence)),
            TrendTag(SkillAreasView.trendOf(item.trend)),
          ]),
        Text(
          item.measured
              ? 'Compared with $comparedWith.${item.average == null ? '' : ' Your average: ${item.average}.'}'
              : '${item.stateLabel}. It fills in as Pep sees your tests and clips.',
          style: bNote.copyWith(fontSize: 13),
        ),
        BPepNote(
          mood: PepMood.reading,
          title: 'How Pep measures this',
          text: item.measurements > 0
              ? 'From ${item.measurements} measurement${item.measurements == 1 ? '' : 's'} in your clips and tests. More clips make it more certain.'
              : item.state == 'coming_later' || item.state == 'cant_see'
                  ? "Pep can't measure this from video yet. It's coming later."
                  : 'Film a match or do a test and Pep will start measuring it.',
        ),
        const InfoNote(InfoNote.measured),
      ],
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
        sub: 'Scouts look at these. Pep fills them in from your clips and tests.',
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
