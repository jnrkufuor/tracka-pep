import 'dart:math' as math;

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../theme/theme.dart';
import 'board.dart' show BPepNote, bNote;
import 'ds.dart';
import 'pep.dart';

/// Stage 7g: the pieces the four Pep pages share (My focus, My plan, Video
/// feedback, Progress), so they read as one product: Pep's one-line note, the
/// results chart with real axes, a compact result card, the week calendar,
/// and one card per kind of day. Built from the existing design system
/// (Pressable, JobCircle, BChip, PepFace, Tk tokens); nothing here is a new
/// visual language. See docs/DESIGN.md › Pep pages.

/// Pep speaks (Stage 7g round 2, owner: "follow our design guide"): this
/// is now just the app's Pep note (BPepNote), his violet card, with the
/// link as the card's own button. One look for Pep everywhere.
class PepLine extends StatelessWidget {
  const PepLine(this.text, {super.key, this.link, this.onLink, this.mood = PepMood.calm, this.dark = false});

  final String text;
  final String? link;
  final VoidCallback? onLink;
  final PepMood mood;

  /// On the dark card instead of Pep's violet ([BPepNote.dark]).
  final bool dark;

  @override
  Widget build(BuildContext context) => BPepNote(mood: mood, text: text, chip: onLink == null ? null : link, onTap: onLink, dark: dark);
}

// ───────────────────────────── results

/// Words for a change between two results, by what the measurement means:
/// "0.18 s quicker" for a time, "+4 more" for a count. Never "better" or
/// "improving": a number going up isn't always a player getting better, and
/// match clips vary (Stage 7g brief). Null with one result.
String? changeWords(NumberSeries n) {
  if (n.results.length < 2) return null;
  final d = n.latest - n.first;
  if (d.abs() < 1e-9) return 'Same as your first';
  if (n.unit == 's') return '${d.abs().toStringAsFixed(2)} s ${d < 0 ? 'quicker' : 'slower'} than your first';
  final v = n.show(d.abs());
  return '${d > 0 ? '+' : '−'}$v${n.unit.isEmpty || n.unit == '%' ? n.unit : ' ${n.unit}'} since your first';
}

/// Every result of one measurement as a line chart with real axes: the
/// values on the left (with the unit), the dates along the bottom, a dashed
/// line at your first result and your best marked. Concept: a chart is only
/// honest with its scale, so the axes are always drawn. Only results from
/// the same conditions are ever in one series (pep/players/progress.py).
class ResultsChart extends StatelessWidget {
  const ResultsChart({super.key, required this.n, this.height = 170, this.since});

  final NumberSeries n;
  final double height;

  /// Only results on or after this date (the range picker).
  final DateTime? since;

  @override
  Widget build(BuildContext context) {
    final rs = [for (final r in n.results) if (since == null || !r.date.isBefore(since!)) r];
    final shown = rs.isEmpty ? n.results : rs;
    final fmt = DateFormat('d MMM');
    final unit = n.unit.isEmpty ? '' : n.unit;
    return Semantics(
      label: '${n.label}: ${shown.length} results from ${fmt.format(shown.first.date)} to ${fmt.format(shown.last.date)}. '
          'First ${n.show(n.first)} $unit, latest ${n.show(n.latest)} $unit, best ${n.show(n.best)} $unit.',
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: CustomPaint(
          size: Size.infinite,
          painter: _ChartPainter(
            values: [for (final r in shown) r.value],
            dates: [for (final r in shown) fmt.format(r.date)],
            first: n.first,
            best: n.best,
            unit: unit,
            show: n.show,
            colour: context.accent.main,
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({required this.values, required this.dates, required this.first, required this.best, required this.unit, required this.show, required this.colour});

  final List<double> values;
  final List<String> dates;
  final double first;
  final double best;
  final String unit;
  final String Function(double) show;
  final Color colour;

  /// "Nice" axis ticks: 3 to 5 round steps covering the values.
  static List<double> ticks(double lo, double hi) {
    if (hi - lo < 1e-9) {
      lo -= 1;
      hi += 1;
    }
    final raw = (hi - lo) / 3;
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final step = [1, 2, 2.5, 5, 10].map((m) => m * mag).firstWhere((s) => s >= raw);
    final start = (lo / step).floor() * step;
    return [for (var v = start; v <= hi + step * .999; v += step) v];
  }

  TextPainter _label(String t, {double size = 10.5, Color colour = Tk.muted}) =>
      TextPainter(text: TextSpan(text: t, style: TextStyle(fontFamily: TType.text, fontSize: size, color: colour)), textDirection: TextDirection.ltr)..layout();

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final all = [...values, first];
    final ts = ticks(all.reduce(math.min), all.reduce(math.max));
    final lo = ts.first, hi = ts.last;
    final yLabels = [for (final t in ts) _label(show(t))];
    final left = yLabels.map((l) => l.width).reduce(math.max) + 8;
    const top = 16.0, bottom = 22.0, right = 8.0;
    final w = size.width - left - right, h = size.height - top - bottom;
    double x(int i) => left + (values.length == 1 ? w / 2 : i * w / (values.length - 1));
    double y(double v) => top + (1 - (v - lo) / (hi - lo)) * h;

    final grid = Paint()
      ..color = const Color(0xFF1E1E1E)
      ..strokeWidth = 1;
    for (final (i, t) in ts.indexed) {
      canvas.drawLine(Offset(left, y(t)), Offset(size.width - right, y(t)), grid);
      yLabels[i].paint(canvas, Offset(left - 8 - yLabels[i].width, y(t) - yLabels[i].height / 2));
    }
    if (unit.isNotEmpty) _label(unit).paint(canvas, Offset(left, 0));

    // Your first result, dashed: the line everything is compared with.
    final dash = Paint()
      ..color = Tk.muted
      ..strokeWidth = 1;
    for (var dx = left; dx < size.width - right; dx += 7) {
      canvas.drawLine(Offset(dx, y(first)), Offset(math.min(dx + 3, size.width - right), y(first)), dash);
    }
    final f = _label('first');
    f.paint(canvas, Offset(size.width - right - f.width, y(first) - f.height - 2));

    // Area, line, points.
    final path = Path()..moveTo(x(0), y(values[0]));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i]));
    }
    final area = Path.from(path)
      ..lineTo(x(values.length - 1), top + h)
      ..lineTo(x(0), top + h)
      ..close();
    canvas.drawPath(area, Paint()..color = colour.withValues(alpha: .10));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..color = colour,
    );
    for (var i = 0; i < values.length; i++) {
      final last = i == values.length - 1;
      final p = Offset(x(i), y(values[i]));
      canvas.drawCircle(p, last ? 4.5 : 3.5, Paint()..color = last ? colour : Tk.card);
      if (!last) {
        canvas.drawCircle(
          p,
          3.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = colour,
        );
      }
    }

    // Dates: first, middle and last, so they never collide.
    final idx = {0, if (values.length > 2) (values.length - 1) ~/ 2, values.length - 1};
    for (final i in idx) {
      final l = _label(dates[i]);
      final dx = (x(i) - l.width / 2).clamp(left - 4, size.width - l.width);
      l.paint(canvas, Offset(dx, size.height - l.height));
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) => old.values != values || old.colour != colour;
}

/// A small line of a series' results, no axes (inside a result card).
class MiniSpark extends StatelessWidget {
  const MiniSpark(this.values, {super.key, this.colour, this.height = 26});

  final List<double> values;
  final Color? colour;
  final double height;

  @override
  Widget build(BuildContext context) => values.length < 2
      ? SizedBox(height: height)
      : ExcludeSemantics(child: SizedBox(height: height, width: double.infinity, child: CustomPaint(painter: _SparkPainter(values, colour ?? context.accent.main))));
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.colour);
  final List<double> values;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    final r = (hi - lo).abs() < 1e-9 ? 1.0 : hi - lo;
    Offset p(int i) => Offset(4 + i * (size.width * .7 - 8) / (values.length - 1), 4 + (1 - (values[i] - lo) / r) * (size.height - 8));
    final path = Path()..moveTo(p(0).dx, p(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(p(i).dx, p(i).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = colour,
    );
    canvas.drawCircle(p(values.length - 1), 3, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.values != values;
}

/// One measurement as a compact card: where it comes from, its name, the
/// latest number big, the change in words and a small line. Tap for every
/// result (NumberScreen).
class ResultCard extends StatelessWidget {
  const ResultCard({super.key, required this.n, required this.onTap});

  final NumberSeries n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final change = changeWords(n) ?? 'Starting point · ${DateFormat('d MMM').format(n.results.first.date)}';
    // Match clips vary, so their line is Pep's violet, never the "you" colour.
    final colour = n.isTest ? context.accent.main : Tk.pep;
    return Semantics(
      button: true,
      label: '${n.label}, ${n.conditionsLabel}: ${n.show(n.latest)} ${n.unit}. $change',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(Tk.rTile)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(n.conditionsLabel.toUpperCase(), style: TType.eyebrow.copyWith(color: Tk.muted, fontSize: 10)),
            const SizedBox(height: 4),
            Text(n.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 14.5, color: Tk.ink)),
            const SizedBox(height: 6),
            Text.rich(TextSpan(children: [
              TextSpan(text: n.show(n.latest), style: TType.stat.copyWith(fontSize: 26, color: Tk.ink)),
              if (n.unit.isNotEmpty) TextSpan(text: ' ${n.unit}', style: const TextStyle(fontSize: 12, color: Tk.muted)),
            ])),
            const SizedBox(height: 2),
            Text(change, maxLines: 2, style: const TextStyle(fontSize: 12, height: 1.3, color: Tk.inkSoft)),
            const SizedBox(height: 6),
            MiniSpark([for (final r in n.results) r.value], colour: colour),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────────── the week

/// One colour per kind of day, the same in the calendar dots and the cards:
/// Pep sessions green, your team blue, matches gold, rest grey.
Color kindColour(String kind) => Kinds.colour(kind);

/// The week as a compact calendar you can tap (My plan). Each day shows its
/// date and a dot per kind of thing on it; the picked day is in the main
/// colour. The same week data as Home and the schedule (GET /v1/week).
class PlanCalendar extends StatelessWidget {
  const PlanCalendar({super.key, required this.week, required this.picked, required this.onPick, this.planOn = true});

  final Week week;
  final DateTime picked;
  final ValueChanged<DateTime> onPick;

  /// Plan off: only the player's own football shows.
  final bool planOn;

  static List<String> kindsOn(WeekDay d, {bool planOn = true}) {
    // Your trial or countdown day is football too: it always shows.
    final out = <String>[if (d.countdown != null) 'trial'];
    for (final i in d.items) {
      if (i.status == 'skipped') continue;
      final k = i.kind == 'rest' || i.mode == 'rest' ? 'rest' : i.kind;
      if (!planOn && (k == 'pep' || k == 'rest' || k == 'test')) continue;
      final dot = Kinds.of(k);
      if (!out.contains(dot)) out.add(dot);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final month = DateFormat('MMMM').format(week.days[3].date);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
      decoration: BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(Tk.rCard)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 10),
          child: Text(month, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
        ),
        Row(children: [
          for (final d in week.days)
            Expanded(
              child: Builder(builder: (context) {
                final on = DateUtils.isSameDay(d.date, picked);
                final past = d.date.isBefore(week.today) && !d.isToday;
                final kinds = kindsOn(d, planOn: planOn);
                return Semantics(
                  button: true,
                  selected: on,
                  label: '${DateFormat('EEEE d MMMM').format(d.date)}${kinds.isEmpty ? ', nothing on' : ', ${kinds.join(', ')}'}',
                  excludeSemantics: true,
                  child: Pressable(
                    onTap: () => onPick(d.date),
                    child: Column(children: [
                      Text(DateFormat('E').format(d.date).substring(0, 1), style: const TextStyle(fontSize: 11, color: Tk.muted)),
                      const SizedBox(height: 6),
                      AnimatedContainer(
                        duration: Motion.of(context, Motion.component),
                        curve: Motion.change,
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: on ? a.main : (d.isToday ? const Color(0xFF1F1F1F) : null),
                        ),
                        child: Text('${d.date.day}', style: TextStyle(fontFamily: TType.display, fontSize: 15, fontWeight: FontWeight.w600, color: on ? a.on : (past ? Tk.muted : Tk.ink))),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 6,
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          for (final k in kinds) ...[
                            Container(width: 6, height: 6, decoration: BoxDecoration(color: kindColour(k), shape: BoxShape.circle)),
                            if (k != kinds.last) const SizedBox(width: 3),
                          ],
                        ]),
                      ),
                    ]),
                  ),
                );
              }),
            ),
        ]),
      ]),
    );
  }
}

/// One thing on a day (Stage 7g, owner: "the cards should all be the
/// same"). EVERY kind uses the same small card: a round icon in the kind's
/// colour, when, what, one line and a chevron. Only the icon and its colour
/// say what it is, from the one table [Kinds] (Pep violet with his eye, a
/// match gold with a goal, a game grass green, team blue, school teal...). A schedule is for seeing what's on a day, so no photo
/// cards and no special sizes here.
class DayItemCard extends StatelessWidget {
  const DayItemCard({super.key, required this.day, required this.item, required this.onOpen});

  final WeekDay day;
  final WeekItem item;
  final VoidCallback onOpen;

  String get _when => day.isToday ? 'Today' : DateFormat('EEE d MMM').format(day.date);

  @override
  Widget build(BuildContext context) {
    final kind = item.kind == 'rest' || item.mode == 'rest' ? 'rest' : item.kind;
    final time = [if (item.time != null) item.time!, if (item.durationMin != null && item.durationMin! > 0) '${item.durationMin} min'].join(' · ');
    final done = item.status == 'done';
    final label = switch (Kinds.of(kind)) {
      'pep' => kind == 'test' ? 'Pep test' : 'Pep session',
      'match' => 'Match',
      'game' => 'Game',
      'team' => 'Team training',
      'school' => 'School training',
      'rest' => 'Rest',
      _ => 'Event',
    };
    // One short line at most: the time (and what a session trains, when
    // the server says so). No extra explanations (owner, round 3).
    final sub = switch (kind) {
      'pep' => [time, if (item.focus.isNotEmpty) 'Trains ${item.focus.first.name.toLowerCase()}' else if (item.mode == 'light') 'Light'].where((x) => x.isNotEmpty).join(' · '),
      'rest' => '',
      _ => time,
    };
    final icon = Kinds.icon(kind);
    return DayCard(
      icon: done ? 'check' : icon,
      colour: Kinds.colour(kind),
      // "Match" titled "Match" says it once, not twice.
      eyebrow: item.title.toLowerCase() == label.toLowerCase() ? _when : '$_when · $label',
      title: kind == 'rest' ? 'Rest day' : item.title,
      sub: sub.isEmpty ? null : sub,
      onTap: kind == 'rest' ? null : onOpen,
    );
  }
}

/// A day with nothing on it: still a card, never a gap (owner, Stage 7g).
/// With [onTap] it offers to plan something: a + at the end.
class FreeDayCard extends StatelessWidget {
  const FreeDayCard({super.key, required this.day, this.onTap});

  final WeekDay day;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => DayCard(
        icon: 'calendar',
        colour: Kinds.event,
        eyebrow: day.isToday ? 'Today' : DateFormat('EEE d MMM').format(day.date),
        title: 'Free day',
        sub: onTap == null ? null : 'Tap to plan an event',
        trailing: onTap == null ? null : 'plus',
        onTap: onTap,
      );
}

/// Your trial or countdown day (Stage 7g round 3): the same small card, in
/// the trial's colour and icon, on its day and in what's coming up.
class CountdownDayCard extends StatelessWidget {
  const CountdownDayCard({super.key, required this.date, required this.title, this.onTap});

  final DateTime date;
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.isSameDay(date, DateTime.now());
    final days = DateUtils.dateOnly(date).difference(DateUtils.dateOnly(DateTime.now())).inDays;
    return DayCard(
      icon: Kinds.icon('trial'),
      colour: Kinds.trial,
      eyebrow: '${today ? 'Today' : DateFormat('EEE d MMM').format(date)} · Trial',
      title: title,
      sub: today ? "It's today" : (days == 1 ? 'Tomorrow' : 'In $days days'),
      onTap: onTap,
    );
  }
}

/// The one small schedule card (DayItemCard, FreeDayCard): BRow's layout
/// (round icon tile, title, line) on the plain card, so a day reads like
/// every other list in the app.
class DayCard extends StatelessWidget {
  const DayCard({super.key, required this.icon, required this.colour, required this.eyebrow, required this.title, this.sub, this.onTap, this.trailing});

  /// The icon at the end instead of the chevron ('plus' on a free day).
  final String? trailing;

  final String icon;
  final Color colour;
  final String eyebrow;
  final String title;
  final String? sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
      decoration: BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(Tk.rTile)),
      child: Row(children: [
        IconTile(icon: icon, color: colour, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(eyebrow.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.eyebrow.copyWith(color: Tk.muted, fontSize: 10)),
            const SizedBox(height: 2),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
            if (sub != null) Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: bNote),
          ]),
        ),
        if (onTap != null) ...[const SizedBox(width: 8), TIcon(trailing ?? 'chevron', size: trailing == null ? 12 : 16, color: trailing == null ? Tk.faint : Tk.ink)],
      ]),
    );
    return Semantics(
      button: onTap != null,
      label: '$eyebrow: $title${sub == null ? '' : '. $sub'}',
      excludeSemantics: true,
      child: onTap == null ? card : Pressable(onTap: onTap, child: card),
    );
  }
}
