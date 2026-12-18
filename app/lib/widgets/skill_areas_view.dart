import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../theme/theme.dart';
import 'board.dart';
import 'swipe_tabs.dart';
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
              for (final it in g.items.where((i) => i.state != 'cant_see' && i.state != 'coming_later')) ...[
                // Round 6: no lines between skills; space does the work.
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

/// One skill (Stage 7f, round 9: option C4 "level steps", with colour).
///
/// Top to bottom: the group in grey with a small KEY tag, the skill's name;
/// then one card: your number big with what it counts under it (sentence
/// case) and a small floating line that only shows the way it's going; your
/// level as Pep's five bands lit up to where you are; one line on how to go
/// up; how sure Pep is and how many videos it's from. Then tabs: What it is,
/// Why, How Pep checks (no line under them; each tab as wide as its word).
///
/// Colour: the card glows in a colour that walks along the colour wheel
/// towards your main colour as your level rises ([levelColour]): far from it
/// at Low, your own colour at Standout. Every number on the page is Pep's
/// measurement; the little line is a direction only (growing, steady or
/// dipping), drawn when there are at least two measurements.
class SkillScreen extends StatefulWidget {
  const SkillScreen({super.key, required this.item, required this.group, required this.comparedWith, this.onFilm});

  final SkillItem item;
  final String group;
  final String comparedWith;

  /// Film it (when Pep hasn't measured this yet): opens the upload.
  final VoidCallback? onFilm;

  /// The five levels, lowest first: Pep's bands (theme/tokens.dart, [Band]).
  static const levels = [Band.below, Band.average, Band.above, Band.strong, Band.standout];

  /// The corner glow as a gradient: [glow] strength at the corner, easing
  /// out to the plain card (smoothstep, squared, so the edge has no visible
  /// boundary). Opaque at every step.
  static RadialGradient glowGradient(Color colour, int level) {
    final peak = glow(level) * 1.15;
    const n = 9;
    final stops = [for (var i = 0; i < n; i++) i / (n - 1)];
    double ease(double t) {
      final s = t * t * (3 - 2 * t); // smoothstep
      return (1 - s) * (1 - s);
    }

    return RadialGradient(
      center: const Alignment(1.05, -1.05),
      radius: 1.45,
      colors: [for (final t in stops) Color.lerp(Tk.card, colour, peak * ease(t))!],
      stops: stops,
    );
  }

  /// How strong the corner glow is at each level (Low … Standout): one
  /// colour family, brighter as you go up.
  static double glow(int level) => const [.16, .24, .32, .40, .48][level.clamp(0, 4)];

  /// Neighbouring hues leading to your main colour (owner, round 9: "do
  /// neighbouring hues but to our main colour"). Each level below the top is
  /// 26° further round the colour wheel and a little deeper, so climbing a
  /// level visibly walks the colour home.
  ///
  /// Concept: HSL (hue, saturation, lightness) describes a colour the way
  /// people see it, so "the next colour along" is just hue + a few degrees
  /// (handbook ch. 9, workbook 65).
  static Color levelColour(Color main, int level) {
    final hsl = HSLColor.fromColor(main);
    final away = levels.length - 1 - level.clamp(0, levels.length - 1);
    return hsl
        .withHue((hsl.hue + away * 26) % 360)
        .withSaturation((hsl.saturation - away * .04).clamp(.35, 1.0))
        .withLightness((hsl.lightness - away * .04).clamp(.35, .75))
        .toColor();
  }

  /// "4.2 head checks a minute" → ("4.2", "Head checks a minute");
  /// "10 m in 1.92 s" → ("1.92 s", "Time for 10 m"); "set for 60% of shots"
  /// → ("60%", "Set for 60% of shots"). The number is the server's, as sent.
  /// Words on their own always start with a capital (owner, round 9).
  static (String, String) bigAndLine(String average) {
    String cap(String x) => x.isEmpty ? x : x[0].toUpperCase() + x.substring(1);
    final per30 = RegExp(r'^([\d.]+) (.*) in 30 s$').firstMatch(average);
    if (per30 != null) return (per30[1]!, '${cap(per30[2]!)} in 30 s');
    final time = RegExp(r'^(.*) in ([\d.]+) s$').firstMatch(average);
    if (time != null) return ('${time[2]} s', 'Time for ${time[1]}');
    final count = RegExp(r'^([\d.]+) ([a-zA-Z].*)$').firstMatch(average);
    if (count != null) {
      final rest = count[2]!;
      if (rest == 'm a minute') return ('${count[1]} m', 'Metres a minute');
      if (!RegExp(r'^(m|m/s|m/s²|km/h)\b').hasMatch(rest)) return (count[1]!, cap(rest));
    }
    final unit = RegExp(r'([\d.]+)\s?(m/s²|m/s|km/h|m|°|%)').firstMatch(average);
    if (unit != null) return ('${unit[1]}${unit[2] == '%' || unit[2] == '°' ? '' : ' '}${unit[2]}', cap(average));
    final n = RegExp(r'[\d.]+').firstMatch(average)?[0];
    return (n ?? average, cap(average));
  }

  @override
  State<SkillScreen> createState() => _SkillScreenState();
}

class _SkillScreenState extends State<SkillScreen> {
  late String tab = widget.item.measured ? 'what' : 'how';

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final item = widget.item;
    final band = Band.fromName(item.band);
    // Round 11 (owner): a measured skill always has a level. If Pep has a
    // number but no level for it yet, it starts on the first step, Low.
    final level = band == null ? (item.measured ? 0 : -1) : SkillScreen.levels.indexOf(band);
    final colour = level < 0 ? a.main : SkillScreen.levelColour(a.main, level);
    final tabs = {
      if (item.what != null) 'what': 'What it is',
      if (item.why != null) 'why': 'Why',
      'how': 'How Pep checks',
    };
    final open = tabs.containsKey(tab) ? tab : tabs.keys.first;
    String body(String open) => switch (open) {
      'what' => item.what!,
      'why' => item.why!,
      _ => item.state == 'coming_later' || item.state == 'cant_see'
          ? "Pep can't measure this from video yet. Until then, ask your coach how you're doing."
          : item.howToMeasure ?? 'Film a match or do a test and Pep will start measuring it.',
    };

    return BPage(
      gap: 16,
      children: [
        // The group in grey, then a small KEY tag (owner, round 9).
        Row(children: [
          if (widget.group.isNotEmpty) Text(widget.group.toUpperCase(), style: TType.eyebrow.copyWith(color: Tk.muted, fontSize: 11)),
          if (item.key) ...[
            if (widget.group.isNotEmpty) const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: a.main, borderRadius: BorderRadius.circular(999)),
              child: Text('KEY', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: .5, color: a.on)),
            ),
          ],
        ]),
        Text(item.name, style: Theme.of(context).textTheme.headlineLarge),
        if (item.measured) _ResultCard(item: item, colour: colour, level: level) else _NotYetCard(item: item, onFilm: widget.onFilm),
        // Stage 7g: swipeable tabs (widgets/swipe_tabs.dart).
        SwipeTabs<String>(
          tabs: tabs,
          initial: open,
          onChanged: (v) => tab = v,
          scroll: true,
          line: false,
          gap: 16,
          page: (context, t) => SwipeTabs.stack([
            Text(body(t), style: const TextStyle(fontSize: 15, height: 1.55, color: Tk.inkSoft)),
            if (t == 'how') const InfoNote(InfoNote.measured),
          ], gap: 16),
        ),
      ],
    );
  }
}

/// The result card: number and line on top with the trend line, then the
/// level steps, how to go up, and how sure Pep is.
class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.item, required this.colour, required this.level});

  final SkillItem item;
  final Color colour;
  final int level;

  @override
  Widget build(BuildContext context) {
    final (big, line) = SkillScreen.bigAndLine(item.average ?? '');
    final conf = switch (Confidence.fromName(item.confidence)) {
      Confidence.high => 'Sure',
      Confidence.medium => 'Fairly sure',
      // Round 10: a score always shows how sure Pep is; with nothing sent,
      // that's Low (fromName treats a missing value as low).
      Confidence.low => 'Low',
    };
    final levels = SkillScreen.levels;
    final next = level >= 0 && level < levels.length - 1 ? levels[level + 1].word : null;
    final showTrend = item.measurements >= 2 && item.trend != 'new';
    Widget stat(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(), style: TType.eyebrow.copyWith(color: Tk.muted, fontSize: 10.5)),
          const SizedBox(height: 3),
          Text(value, style: TType.rowTitle.copyWith(fontSize: 16, color: Tk.ink)),
        ]);
    return Semantics(
      container: true,
      label: '$line: $big. Level ${level >= 0 ? levels[level].word : 'not set'}. $conf, from ${item.measurements} videos.',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
        // Round 11 (owner's pick, board "One colour, stronger each level"):
        // a soft glow in the level's colour from the top-right corner, a
        // little stronger at each level, fading into the card. No edge line.
        // Stage 7g (gradient refinement): the glow fades along an eased
        // curve over nine steps instead of three hard stops, and every step
        // is an OPAQUE mix of the card and the colour. A see-through colour
        // fading to the card passes through grey (the two are blended before
        // the transparency is applied), which made the muddy ring.
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: SkillScreen.glowGradient(colour, level),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(big, style: TType.stat.copyWith(fontSize: 60, height: .95, color: Tk.ink)),
                ),
                const SizedBox(height: 6),
                Text(line, style: TType.rowTitle.copyWith(fontSize: 16, color: Tk.inkSoft)),
              ]),
            ),
            if (showTrend) ...[const SizedBox(width: 12), _TrendLine(trend: item.trend, colour: colour)],
          ]),
          const SizedBox(height: 18),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text('YOUR LEVEL', style: TType.eyebrow.copyWith(color: Tk.muted, fontSize: 10.5)),
            const SizedBox(width: 10),
            Text(level >= 0 ? levels[level].word : '–', style: TType.rowTitle.copyWith(fontSize: 18, color: colour)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            for (var i = 0; i < levels.length; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: i <= level ? SkillScreen.levelColour(context.accent.main, i) : const Color(0xFF262626),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Round 10: Low and Standout always; a middle level only
                  // when it's yours.
                  Text(i == 0 || i == levels.length - 1 || i == level ? levels[i].word : '',
                      maxLines: 1,
                      overflow: TextOverflow.visible,
                      softWrap: false,
                      textAlign: i == levels.length - 1 ? TextAlign.right : TextAlign.left,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: i == level ? Tk.ink : Tk.off)),
                ]),
              ),
            ],
          ]),
          if (next != null) ...[
            const SizedBox(height: 12),
            Text('Keep working on it to reach $next.', style: bNote),
          ],
          const SizedBox(height: 16),
          Row(children: [
            stat('Confidence', conf),
            const SizedBox(width: 28),
            stat('Assessed from', '${item.measurements} ${item.measurements == 1 ? 'video' : 'videos'}'),
          ]),
        ]),
      ),
    );
  }
}

/// A small floating line: which way it's going, nothing else (no axis, no
/// numbers). Up for growing, level for steady, down a little for dipping.
class _TrendLine extends StatelessWidget {
  const _TrendLine({required this.trend, required this.colour});

  final String trend;
  final Color colour;

  @override
  Widget build(BuildContext context) => Semantics(
        label: switch (trend) { 'growing' => 'Growing', 'dipping' => 'Dipping a little', _ => 'Steady' },
        child: CustomPaint(size: const Size(110, 52), painter: _TrendPainter(trend, colour)),
      );
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.trend, this.colour);

  final String trend;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final (y0, y1, y2) = switch (trend) {
      'growing' => (h * .85, h * .62, h * .15),
      'dipping' => (h * .25, h * .4, h * .7),
      _ => (h * .55, h * .48, h * .5),
    };
    final path = Path()
      ..moveTo(4, y0)
      ..cubicTo(w * .3, y0, w * .38, y1, w * .55, y1)
      ..cubicTo(w * .75, y1, w * .82, y2, w - 6, y2);
    final fill = Path.from(path)
      ..lineTo(w - 6, h)
      ..lineTo(4, h)
      ..close();
    canvas.drawPath(fill, Paint()..color = colour.withValues(alpha: .14));
    canvas.drawPath(path, Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round);
    canvas.drawCircle(Offset(w - 6, y2), 4.5, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(_TrendPainter old) => old.trend != trend || old.colour != colour;
}

/// Before Pep has measured it: say so, and one clear next step.
class _NotYetCard extends StatelessWidget {
  const _NotYetCard({required this.item, this.onFilm});

  final SkillItem item;
  final VoidCallback? onFilm;

  @override
  Widget build(BuildContext context) {
    final canFilm = item.state != 'coming_later' && item.state != 'cant_see';
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      decoration: BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(28), border: Border.all(color: const Color(0xFF242424))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconTile(icon: canFilm ? 'camera' : 'info', color: canFilm ? context.accent.main : Tk.grey, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(canFilm ? 'Not measured yet' : item.stateLabel, style: TType.cardTitle.copyWith(fontSize: 21, color: Tk.ink)),
              const SizedBox(height: 3),
              Text(canFilm ? 'One video and your result shows here.' : 'Ask your coach how you are doing for now.', style: bNote),
            ]),
          ),
        ]),
        if (canFilm && onFilm != null) ...[const SizedBox(height: 16), BCta('Film it', icon: 'camera', onTap: onFilm)],
      ]),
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
                curve: Motion.arrive,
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
            flat: true,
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
