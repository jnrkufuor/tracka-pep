import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../theme/theme.dart';
import 'board.dart';
import 'ds.dart';
import 'pep.dart';

/// Tracka's three card types (visual-regression pass, Phase 1).
///
///   1. Immersive feature card   a photo across the whole card, big title,
///                               frosted action. The one or two things that
///                               are an EXPERIENCE: today's session, your next
///                               game, the challenge of the week, Watch.
///                               (TodayHero, _NextGameHero, ChallengeAura big,
///                               the Pitchside Watch hero.)
///   2. Compact visual activity  the same language, smaller: a photo card
///      card                     ([PhotoActivityCard]) for a supporting
///                               activity, or a [VisualTile] whose picture is
///                               drawn from the player's own data (their week,
///                               their focus skill, their video, their results).
///   3. Functional navigation    an icon, a name, one line, a chevron (BRow in a
///      row                      Panel). For utility places: health, settings,
///                               adding a date.
///
/// Concept: A VISUAL HIERARCHY THAT MATCHES THE CONTENT HIERARCHY. The UX
/// refactor decided WHAT appears and in which order (state/relevance.dart).
/// This file only decides how loud each thing looks. A picture earns its
/// place by saying something true: a photo for an activity you will do, or a
/// graphic made from real data. Nothing here invents a number, and an empty
/// state stays empty (no sample charts, no placeholder thumbnails pretending
/// to be your video). Handbook chapter 09, exercise 34.

/// A compact photo card for a supporting activity: the immersive card's
/// photo, gradient and frosted button, at about half the height.
class PhotoActivityCard extends StatelessWidget {
  const PhotoActivityCard({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.onTap,
    this.photo,
    this.url,
    this.details = const [],
    this.icon = 'chevron',
    this.actionLabel = 'Open',
    this.height = 156,
  });

  /// A bundled photo (assets/photos), used when there's no [url] or it fails.
  final String? photo;

  /// A network picture (a video's own thumbnail).
  final String? url;
  final String eyebrow;
  final String title;

  /// (icon, text) pairs, white on the photo.
  final List<(String, String)> details;
  final String icon;
  final String actionLabel;
  final VoidCallback onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    const dark = ColoredBox(color: Color(0xFF1A1D16));
    final fallback = photo == null ? dark : Image.asset(photo!, fit: BoxFit.cover);
    return Semantics(
      button: true,
      label: '$eyebrow: $title',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Tk.rCard),
          child: SizedBox(
            height: height,
            child: Stack(fit: StackFit.expand, children: [
              if (url != null) Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback) else fallback,
              // Darker on the left, where the words are; the photo shows on the right.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [Color(0xE6000000), Color(0x8C000000), Color(0x26000000)]),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [.5, 1], colors: [Color(0x00000000), Color(0x99000000)]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 76, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(eyebrow.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.eyebrow.copyWith(color: Colors.white)),
                  // Title and details sit at the bottom and give way (ellipsis)
                  // rather than overflow when a short card meets long words.
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Flexible(
                        child: Text(title,
                            maxLines: height < 140 ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontFamily: TType.display, fontSize: 21, height: 1.08, fontWeight: FontWeight.w600, color: Colors.white)),
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text.rich(
                          TextSpan(children: [
                            for (final (i, d) in details.indexed) ...[
                              if (i > 0) const TextSpan(text: '    '),
                              WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.only(right: 5), child: TIcon(d.$1, size: 13, color: Colors.white))),
                              TextSpan(text: d.$2),
                            ],
                          ]),
                          maxLines: height < 170 ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, height: 1.4, color: Colors.white),
                        ),
                      ],
                    ]),
                  ),
                ]),
              ),
              Positioned(right: 14, bottom: 14, child: GlassButton(icon: icon, label: actionLabel, size: 46, onTap: onTap)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A compact card with a small picture made from the player's own data on
/// top (or on the left when [wide]), then a name and one line of status.
///
/// [aura] paints the card in a colour (Pep's violet for video feedback);
/// otherwise it's the usual dark card. [fresh] puts the lime "something new"
/// dot in the corner, like the old shortcut pills.
class VisualTile extends StatelessWidget {
  const VisualTile({
    super.key,
    required this.title,
    required this.sub,
    this.art,
    this.icon,
    this.iconColour,
    this.aura,
    this.fresh = false,
    this.wide = false,
    this.artWidth = 112,
    this.onTap,
  });

  final String title;
  final String sub;

  /// The picture. Null: the icon alone (nothing real to draw yet).
  final Widget? art;
  final String? icon;
  final Color? iconColour;
  final Aura? aura;
  final bool fresh;
  final bool wide;

  /// How wide the picture is in the [wide] layout.
  final double artWidth;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final onColour = aura != null;
    final titleStyle = TType.rowTitle.copyWith(fontSize: 15.5, color: onColour ? Colors.white : Tk.ink);
    final subStyle = bNote.copyWith(fontSize: 12.5, color: onColour ? aura!.detail : Tk.muted);
    // "Something new": a dot on the card's corner edge, like the bell's
    // badge, with a ring the colour of the page so it reads as sitting on top.
    final badge = Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(color: context.accent.main, shape: BoxShape.circle, border: Border.all(color: Tk.bg, width: 3)),
    );
    // Icon and "new" dot on top, the picture, then the name on its own line
    // (so "Video feedback" never gets cut short in a half-width tile).
    final head = Row(children: [
      if (icon != null) IconTile(icon: icon!, size: 32, color: iconColour, background: onColour ? const Color(0x33FFFFFF) : null),
    ]);
    final Widget body = wide
        ? Row(children: [
            if (art != null) SizedBox(width: artWidth, height: 72, child: art) else if (icon != null) IconTile(icon: icon!, size: 44, color: iconColour, background: onColour ? const Color(0x33FFFFFF) : null),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle),
                const SizedBox(height: 2),
                Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: subStyle),
              ]),
            ),
            const SizedBox(width: 6),
            TIcon('chevron', size: 12, color: onColour ? aura!.detail : Tk.muted),
          ])
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[head, const SizedBox(height: 12)],
            if (art != null) ...[SizedBox(height: 64, child: art), const SizedBox(height: 12)],
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle),
            const SizedBox(height: 2),
            Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: subStyle),
          ]);
    return Semantics(
      button: onTap != null,
      label: fresh ? '$title, something new. $sub' : '$title. $sub',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Stack(clipBehavior: Clip.none, fit: StackFit.passthrough, children: [
          Container(
          constraints: BoxConstraints(minHeight: wide ? 0 : (art == null ? 112 : 160)),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: onColour ? null : Tk.card,
            gradient: aura?.gradient,
            borderRadius: BorderRadius.circular(Tk.rCard),
          ),
          child: body,
        ),
          if (fresh) Positioned(top: 2, right: 2, child: badge),
        ]),
      ),
    );
  }
}

/// Lay out tiles two to a row; a tile on its own goes full width, wide.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.tiles, this.gap = 10});

  /// Each tile built for its slot: `wide` when it's alone on its row.
  final List<Widget Function(bool wide)> tiles;
  final double gap;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var r = 0; r < tiles.length; r += 2)
          Padding(
            padding: EdgeInsets.only(top: r == 0 ? 0 : gap),
            child: r + 1 < tiles.length
                ? IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(child: tiles[r](false)),
                      SizedBox(width: gap),
                      Expanded(child: tiles[r + 1](false)),
                    ]),
                  )
                : tiles[r](true),
          ),
      ]);
}

// ───────────────────────────── Pictures made from real data

/// The seven days of the player's week: a bar per day. Pep sessions in green
/// (filled when done), the team's training and matches in blue, today ringed
/// in the main colour. Days with nothing are a faint line.
class WeekStripArt extends StatelessWidget {
  const WeekStripArt({super.key, required this.week});

  final Week week;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    String letter(DateTime d) => const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][d.weekday - 1];
    return Semantics(
      label: 'Your week',
      excludeSemantics: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (i, d) in week.days.indexed) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Builder(builder: (_) {
              final pep = d.items.where((x) => x.isPep && x.mode != 'rest' && x.status != 'skipped').toList();
              final done = pep.isNotEmpty && pep.every((x) => x.status == 'done');
              final team = d.matchDay || d.items.any((x) => x.kind == 'team' || x.kind == 'match');
              final test = d.items.any((x) => x.kind == 'test');
              final Color fill = pep.isNotEmpty ? (done ? Tk.green : const Color(0x403FD58A)) : (team ? const Color(0x665AA8E8) : (test ? const Color(0x665AA8E8) : Tk.lineStrong));
              final h = pep.isNotEmpty || team || test ? 34.0 : 10.0;
              return Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  height: h,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(6),
                    border: pep.isNotEmpty && !done ? Border.all(color: Tk.green, width: 1.5) : null,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: d.isToday ? BoxDecoration(shape: BoxShape.circle, color: a.main) : null,
                  child: Text(letter(d.date), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: d.isToday ? Tk.bg : Tk.muted)),
                ),
              ]);
            }),
          ),
        ],
      ]),
    );
  }
}

/// The skill being worked on: its area's icon inside rings in the skill's own
/// colour, and the player's own trend (TrendPill-style bars, never a band
/// compared with anyone).
class SkillArt extends StatelessWidget {
  const SkillArt({super.key, required this.item, this.size = 60, this.showGroup = false});

  final AreaLine item;
  final double size;

  /// The area's name above the trend: only where there's room (Home's big
  /// focus card). In tiles the icon in the rings already says the area.
  final bool showGroup;

  static String areaIcon(String group) => switch (group.toLowerCase()) {
        'reading the game' => 'vision',
        'body' => 'pace',
        'attitude' => 'heart',
        _ => 'ball',
      };

  @override
  Widget build(BuildContext context) {
    final aura = Modules.skill(item.name);
    return Semantics(
      label: '${item.group}: ${item.trendWords}',
      excludeSemantics: true,
      child: Row(children: [
        SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _RingsPainter(aura.bright),
            child: Center(child: TIcon(areaIcon(item.group), size: size * .36, color: aura.bright)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (showGroup) ...[
              Text(item.group.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.eyebrow.copyWith(color: aura.bright, fontSize: 10)),
              const SizedBox(height: 6),
            ],
            TrendBars(item: item),
          ]),
        ),
      ]),
    );
  }
}

/// How the player's own trend is going: three little bars and a word.
class TrendBars extends StatelessWidget {
  const TrendBars({super.key, required this.item});

  final AreaLine item;

  @override
  Widget build(BuildContext context) {
    final c = context.accent;
    final bars = switch (item.trend) { 'growing' => 3, 'steady' => 2, _ => 1 };
    final growing = item.trend == 'growing';
    final fg = growing ? c.main : (item.trend == 'dipping' ? Tk.gold : Tk.stone);
    return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final (i, h) in [6.0, 9.0, 12.0].indexed) ...[
        if (i > 0) const SizedBox(width: 2),
        Container(width: 4, height: h, decoration: BoxDecoration(color: i < bars ? fg : Tk.lineStrong, borderRadius: BorderRadius.circular(3))),
      ],
      const SizedBox(width: 6),
      Flexible(child: Text(item.trendWords, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg))),
    ]);
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.colour);

  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = colour.withValues(alpha: .10));
    for (final (f, a) in [(1.0, .35), (.72, .22)]) {
      canvas.drawCircle(
        c,
        r * f - 1,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = colour.withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.colour != colour;
}

/// A video's own thumbnail with Pep's status on it in frosted glass ("Review
/// ready", "Pep is watching"). No thumbnail: a dark frame with a play mark,
/// never a stock photo standing in for the player's video.
class ThumbArt extends StatelessWidget {
  const ThumbArt({super.key, this.url, this.status, this.mood = PepMood.justHere, this.radius = 14});

  final String? url;
  final String? status;
  final PepMood mood;
  final double radius;

  @override
  Widget build(BuildContext context) => BThumb(url: url, height: double.infinity, radius: radius, children: [
        if (url == null) const Center(child: TIcon('play', size: 20, color: Color(0x99FFFFFF))),
        if (status != null)
          Positioned(
            left: 6,
            bottom: 6,
            child: Glass(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                PepFace(mood, size: 11, color: Colors.white, breathe: false),
                const SizedBox(width: 4),
                Text(status!, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Colors.white)),
              ]),
            ),
          ),
      ]);
}

/// Pep himself in a soft violet circle: the picture for "send Pep a video"
/// when there's no video yet (an invitation, not a fake result).
class PepArt extends StatelessWidget {
  const PepArt({super.key, this.mood = PepMood.asking});

  final PepMood mood;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: 60,
          height: 60,
          alignment: Alignment.center,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x33FFFFFF)),
          child: PepFace(mood, size: 36, color: Colors.white),
        ),
      );
}

/// A measurement over time: the player's real results as a line with dots,
/// the latest value beside it. Only drawn with two or more results taken the
/// same way (comparable); see [comparable].
class SparkArt extends StatelessWidget {
  const SparkArt({super.key, required this.series, this.showValue = true});

  final NumberSeries series;
  final bool showValue;

  /// The first series with at least two results: a line means something.
  /// One result is a baseline (a starting point), not a trend.
  static NumberSeries? comparable(List<NumberSeries> all) => all.where((n) => n.results.length >= 2).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final n = series;
    final colour = n.better ? Tk.green : context.accent.main;
    return Semantics(
      label: '${n.label}: ${n.show(n.latest)} ${n.unit}, ${n.change}',
      excludeSemantics: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(child: CustomPaint(painter: SparkPainter([for (final r in n.results) r.value], colour: colour, invert: n.lower), child: const SizedBox.expand())),
        if (showValue) ...[
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: n.show(n.latest), style: TType.stat.copyWith(fontSize: 22, color: Tk.ink)),
              if (n.unit.isNotEmpty) TextSpan(text: ' ${n.unit}', style: const TextStyle(fontSize: 11, color: Tk.muted)),
            ])),
            Text(n.change, maxLines: 1, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: n.better ? Tk.green : Tk.muted)),
          ]),
        ],
      ]),
    );
  }
}

/// A line through values, with a soft fill under it and a dot on each
/// result. Times are drawn upside down ([invert]) so "up" always means better.
class SparkPainter extends CustomPainter {
  SparkPainter(this.values, {required this.colour, this.invert = false});

  final List<double> values;
  final Color colour;
  final bool invert;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    final span = hi - lo == 0 ? 1.0 : hi - lo;
    const pad = 5.0;
    Offset at(int i) {
      final x = pad + (size.width - pad * 2) * i / (values.length - 1);
      var t = (values[i] - lo) / span;
      if (invert) t = 1 - t;
      return Offset(x, size.height - pad - (size.height - pad * 2) * t);
    }

    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final fill = Path.from(line)
      ..lineTo(at(values.length - 1).dx, size.height)
      ..lineTo(at(0).dx, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [colour.withValues(alpha: .28), colour.withValues(alpha: 0)]).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = colour,
    );
    for (var i = 0; i < values.length; i++) {
      final last = i == values.length - 1;
      canvas.drawCircle(at(i), last ? 4.5 : 2.5, Paint()..color = last ? colour : colour.withValues(alpha: .7));
      if (last) canvas.drawCircle(at(i), 2, Paint()..color = Tk.bg);
    }
  }

  @override
  bool shouldRepaint(SparkPainter old) => old.values != values || old.colour != colour || old.invert != invert;
}

/// Days to a date the player set, as a number and the run of days (train,
/// go easy, the day). Read from the countdown the server sends.
class CountdownArt extends StatelessWidget {
  const CountdownArt({super.key, required this.daysLeft, required this.plan});

  final int daysLeft;

  /// One entry per day from today: 'train', 'easy' or 'day'.
  final List<String> plan;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    return Semantics(
      label: '$daysLeft days to go',
      excludeSemantics: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Text('$daysLeft', style: TType.stat.copyWith(fontSize: 40, color: Tk.ink)),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(spacing: 3, runSpacing: 3, children: [
            for (final p in plan.take(21))
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: switch (p) { 'day' => Tk.gold, 'easy' => Tk.stone, _ => a.main },
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}
