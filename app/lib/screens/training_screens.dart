import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/swipe_tabs.dart';
import '../widgets/ds.dart';
import '../widgets/home_parts.dart' show scheduleColour;
import '../widgets/pep.dart';
import 'card_screens.dart' show CardLook, WarmMesh;
import 'home_screen.dart' show showCountdownSheet;
import 'pitchside_screen.dart' show ChallengeRecordScreen;
import 'upload_screen.dart';

/// Training screens (canvas: Pep › Schedule, Sessions, In a session, Training
/// done, Health, Move or skip, Edit your football).
///
/// The week comes from the server already planned (GET /v1/week): the app
/// only shows it and sends the player's choices back. See pep/players/training.py
/// for the rules (no Pep session on a match day or the day before, rest when hurt).

const _monthShort = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _dayLabel(DateTime d) => '${d.day} ${_monthShort[d.month - 1]}';

/// Colour and icon for each kind of item, by job: you (main colour) for Pep's
/// sessions and tests, stone for your own football, gold for rest.
String _itemLine(WeekItem i) {
  final parts = <String>[
    if (i.time != null) i.time!,
    if ((i.durationMin ?? 0) > 0) '${i.durationMin} min',
    if (i.mode == 'light') 'light',
    if (i.moved) 'moved',
    if (i.repeats) 'every week',
  ];
  return parts.join(' · ');
}

// ───────────────────────────── today (Home and the Pep tab)

/// "Today" / "Next up": the next Pep session with a Start button, and a
/// gentle line when Pep has made things lighter because something hurts.
class TodayCard extends StatelessWidget {
  const TodayCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final w = s.week;
    if (w == null) return const SizedBox.shrink();
    final next = w.nextSession;
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text((next == null ? 'This week' : (next.$1.isToday ? 'Today' : 'Next up · ${next.$1.weekday}')).toUpperCase(), style: TType.eyebrow),
          const Spacer(),
          Pressable(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeekScreen())),
            child: const Text('Your week', style: TextStyle(fontFamily: TType.display, fontSize: 14, color: Tk.muted, fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 8),
        if (next == null)
          const Text("You've done this week's sessions. Rest well.", style: TextStyle(fontSize: 15, color: Tk.ink))
        else ...[
          Text(next.$2.title, style: Theme.of(context).textTheme.titleLarge),
          if (_itemLine(next.$2).isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(_itemLine(next.$2), style: const TextStyle(fontSize: 13, color: Tk.muted)),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionScreen(sessionKey: next.$2.id))),
              child: Text(next.$2.kind == 'rest' ? 'See what to do' : 'Start training'),
            ),
          ),
        ],
        if (w.health != 'fine') ...[
          const SizedBox(height: 12),
          Pressable(
            onTap: () => showHealthSheet(context),
            child: SafetyNote(w.health == 'sore'
                ? 'Pep has made your sessions lighter. Tap to update how your body feels.'
                : 'Pep has paused your training. Tap to update how your body feels.'),
          ),
        ],
      ]),
    );
  }
}

// ───────────────────────────── the week

class WeekScreen extends StatefulWidget {
  const WeekScreen({super.key});

  @override
  State<WeekScreen> createState() => _WeekScreenState();
}

class _WeekScreenState extends State<WeekScreen> {
  DateTime? _start; // null = this week
  Week? _other; // a week other than this one, when browsing
  bool _loading = false;
  String? _error;
  bool _month = false; // Stage 7b: the month at a glance
  int? _seen; // AppState.scheduleVersion this page last loaded for

  /// This week's challenge (round 10): its last day shows on the schedule,
  /// the same as on Home's week strip, so the two always agree.
  WeeklyChallenge? _challenge;

  @override
  void initState() {
    super.initState();
    context.read<AppState>().api.challenges().then((c) {
      if (mounted) setState(() => _challenge = c.thisWeek);
    }).catchError((_) {});
  }

  Future<void> _load(DateTime? start) async {
    final s = context.read<AppState>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (start == null) {
        await s.loadWeek();
        _other = null;
      } else {
        _other = await s.api.week(start: start);
      }
      _start = start;
    } catch (e) {
      _error = '$e';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    // Something was added or changed: a week other than this one is
    // fetched again quietly (this week is AppState's own, already fresh).
    _seen ??= s.scheduleVersion;
    if (_seen != s.scheduleVersion) {
      _seen = s.scheduleVersion;
      final start = _start;
      if (start != null) {
        s.api.week(start: start).then((w) {
          if (mounted && _start == start) setState(() => _other = w);
        }).catchError((_) {});
      }
    }
    final w = _other ?? s.week;
    final a = context.accent;
    if (w == null) {
      return BPage(eyebrow: 'Pep', title: 'Your schedule', children: [
        if (_error != null) StateView.error(onRetry: () => _load(_start)) else const Skeleton(height: 320),
      ]);
    }
    Widget legend(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Tk.muted)),
        ]);
    Future<void> add(String kind) async {
      await showEventSheet(context, initialKind: kind);
      if (mounted) await _load(_start);
    }

    return BPage(
      eyebrow: 'Pep',
      title: 'Your schedule',
      sub: 'Your training, matches and tests in one place. Tap a day to change it.',
      topNote: '${w.start.day} – ${_dayLabel(w.start.add(const Duration(days: 6)))}',
      children: [
        // Stage 7g: swipe between Week and Month (widgets/swipe_tabs.dart).
        SwipeTabs<bool>(
          tabs: const {false: 'Week', true: 'Month'},
          value: _month,
          onChanged: (v) => _month = v,
          page: (context, month) => month
              ? MonthView(
                  around: w.start,
                  challenge: _challenge,
                  onPick: (day) {
                    setState(() => _month = false);
                    final monday = DateTime(day.year, day.month, day.day - (day.weekday - 1));
                    final thisMonday = DateTime(w.today.year, w.today.month, w.today.day - (w.today.weekday - 1));
                    _load(DateUtils.isSameDay(monday, thisMonday) ? null : monday);
                  },
                )
              : SwipeTabs.stack([
                  Wrap(spacing: 14, runSpacing: 8, children: [
                    // The one table of kinds (theme/tokens.dart, Kinds).
                    legend(Kinds.pep, 'Pep'),
                    legend(Kinds.team, 'Team'),
                    legend(Kinds.school, 'School'),
                    legend(Kinds.match, 'Match'),
                    legend(Kinds.game, 'Game'),
                    legend(Kinds.trial, 'Trial'),
                    if (_challenge != null) legend(Tk.orange, 'Challenge'),
                  ]),
                  Row(children: [
                    BRoundButton(icon: 'back', label: 'Week before', onTap: () => _loading ? null : _load(w.start.subtract(const Duration(days: 7)))),
                    Expanded(
                      child: Text(_start == null ? 'This week' : '${_dayLabel(w.start)} – ${_dayLabel(w.start.add(const Duration(days: 6)))}',
                          textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Tk.lab)),
                    ),
                    BRoundButton(icon: 'chevron', label: 'Week after', onTap: () => _loading ? null : _load(w.start.add(const Duration(days: 7)))),
                  ]),
                  for (final (i, d) in w.days.indexed)
                    _DayBlock(day: d, past: d.date.isBefore(w.today) && !d.isToday, last: i == w.days.length - 1, challenge: _challenge != null && DateUtils.isSameDay(_challenge!.endsOn, d.date) ? _challenge : null, onChanged: () => _load(_start), onAdd: () => add('team')),
                ]),
        ),
        // Stage 7f: one button; the sheet asks what it is (the four chips
        // all opened the same sheet).
        const SizedBox(height: 4),
        BCta('Add to your schedule', ghost: true, onTap: () => add('team')),
      ],
    );
  }
}

class _DayBlock extends StatelessWidget {
  const _DayBlock({required this.day, required this.past, required this.last, required this.onChanged, required this.onAdd, this.challenge});

  final WeekDay day;

  /// This week's challenge, when this is its last day.
  final WeeklyChallenge? challenge;
  final bool past;
  final bool last;
  final VoidCallback onChanged;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    // Canvas "Your schedule": the day as a small heading (a lime Today pill on
    // today), then each thing that day as its own row with a coloured edge.
    final a = context.accent;
    final label = '${day.weekday.length >= 3 ? day.weekday.substring(0, 3) : day.weekday} ${day.date.day}';
    // Drag a Pep session here (press and hold it, then drop on another day).
    // Pep moves it, and makes it lighter if it lands the day before a match.
    return DragTarget<(WeekItem, WeekDay)>(
      onWillAcceptWithDetails: (d) => !past && d.data.$2.date != day.date,
      onAcceptWithDetails: (d) async {
        final s = context.read<AppState>();
        try {
          if (!await okToMoveOnto(context, day)) return;
          s.setWeek(await s.api.moveSession(d.data.$1.id, day.date));
          if (context.mounted) showToast(context, 'Moved to ${day.weekday}');
        } catch (e) {
          if (context.mounted) showToast(context, "Couldn't move it", detail: '$e', ok: false, aboveTabs: false);
        }
        onChanged();
      },
      builder: (context, hovering, _) => AnimatedContainer(
        duration: Motion.of(context, Motion.select),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: hovering.isNotEmpty ? a.main : Colors.transparent, width: 2),
        ),
        child: _column(context, a, label),
      ),
    );
  }

  Widget _column(BuildContext context, Accent a, String label) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Row(children: [
          Text(label, style: TType.rowTitle.copyWith(fontSize: 14, color: past ? Tk.off : Tk.ink)),
          if (day.isToday) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: a.main, borderRadius: BorderRadius.circular(999)),
              child: Text('Today', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: a.on)),
            ),
          ],
        ]),
      ),
      // Stage 7e: the countdown day (trials, a big match) in gold, as on
      // Home's countdown card. Tap to change or remove it.
      if (day.countdown != null) ...[
        BBlock(
          title: day.countdown!,
          sub: 'Your trial day',
          edge: Kinds.trial,
          fill: Tk.field,
          faded: past,
          onTap: () async {
            await showCountdownSheet(context);
            onChanged();
          },
        ),
        if (day.items.isNotEmpty) const SizedBox(height: 6),
      ],
      if (challenge != null) ...[
        BBlock(
          title: challenge!.name,
          sub: "Last day for this week's challenge",
          edge: Tk.orange,
          fill: Tk.field,
          faded: past,
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChallengeRecordScreen(challenge: challenge!))),
        ),
        if (day.items.isNotEmpty) const SizedBox(height: 6),
      ],
      if (day.items.isEmpty && day.countdown == null && challenge == null)
        Pressable(
          onTap: past ? null : onAdd,
          semanticLabel: 'Nothing planned on $label. Add something',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              const Expanded(child: Text('Nothing planned', style: TextStyle(fontSize: 13.5, color: Tk.muted))),
              if (!past) Text('+ Add', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: a.main)),
            ]),
          ),
        )
      else
        for (final (k, i) in day.items.indexed) ...[
          if (k > 0) const SizedBox(height: 6),
          _ItemRow(item: i, day: day, past: past, onChanged: onChanged),
        ],
    ]);
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.day, required this.past, required this.onChanged});

  final WeekItem item;
  final WeekDay day;
  final bool past;
  final VoidCallback onChanged;

  Future<void> _tap(BuildContext context) async {
    if (item.isPep) {
      if (item.status == 'planned' && !past) {
        await showSessionActions(context, item, day);
      } else {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionScreen(sessionKey: item.id)));
      }
    } else if (item.kind == 'test') {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => UploadScreen(drill: item.drill)));
    } else {
      await showEventSheet(context, eventId: item.id);
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    // Stage 7f: the same colours as the legend, the month and Home.
    final edge = scheduleColour(item.kind, team: a.main, mode: item.mode) ?? Tk.faint;
    const fill = Tk.field;
    final line = [_itemLine(item), if (item.isPep && item.mode != 'rest') 'Pep', if (item.status == 'skipped') 'skipped'].where((x) => x.isNotEmpty).join(' · ');
    final block = BBlock(
      title: item.title,
      sub: line,
      edge: edge,
      fill: fill,
      done: item.status == 'done',
      faded: item.status == 'skipped' || (past && item.status != 'done'),
      onTap: () => _tap(context),
    );
    // Pep's planned sessions can be picked up and dropped on another day.
    if (!item.isPep || item.mode == 'rest' || item.status != 'planned' || past) return block;
    return LayoutBuilder(
      builder: (context, box) => LongPressDraggable<(WeekItem, WeekDay)>(
        data: (item, day),
        feedback: Material(color: Colors.transparent, child: SizedBox(width: box.maxWidth, child: Opacity(opacity: .9, child: block))),
        childWhenDragging: Opacity(opacity: .3, child: block),
        child: block,
      ),
    );
  }
}

/// Moving a Pep session onto a day with the player's team training or a match:
/// ask first (Pep keeps those days clear), but let them decide. On the server
/// a session moved onto a team day becomes light.
Future<bool> okToMoveOnto(BuildContext context, WeekDay day) async {
  final team = day.items.where((i) => i.kind == 'team' || i.kind == 'match').firstOrNull;
  if (team == null) return true;
  final match = team.kind == 'match';
  return confirmSheet(
    context,
    title: match ? "That's match day" : "That's a team training day",
    text: match
        ? "${day.weekday} is your match. Pep keeps match days clear so you're fresh for the game. Move it there anyway?"
        : "${day.weekday} already has ${team.title.toLowerCase()}. Pep keeps team days clear so you don't do too much in one day. If you move it there, Pep makes it a light session.",
    action: 'Move it anyway',
    keep: 'Pick another day',
  );
}

/// Tap a planned Pep session: start it, move it to another day, or skip it.
/// Pep keeps the rest of the week as it is; moving to the day before a match
/// makes it a light session (the server decides, the app just shows it).
Future<void> showSessionActions(BuildContext context, WeekItem item, WeekDay day) {
  final s = context.read<AppState>();
  final week = s.week;
  return showEditSheet<void>(
    context,
    title: item.title,
    child: Builder(builder: (ctx) {
      final today = week?.today ?? DateTime.now();
      final options = List.generate(7, (i) => (week?.start ?? today).add(Duration(days: i)))
          .where((d) => !d.isBefore(today) && d != day.date)
          .toList();
      Future<void> run(Future<Week> Function() call, String done) async {
        try {
          s.setWeek(await call());
          if (ctx.mounted) Navigator.of(ctx).pop();
          if (context.mounted) showToast(context, done);
        } catch (e) {
          if (ctx.mounted) showToast(ctx, "Couldn't change it", detail: '$e', ok: false, aboveTabs: false);
        }
      }

      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${day.weekday} · ${_itemLine(item)}', style: const TextStyle(fontSize: 14, color: Tk.muted)),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionScreen(sessionKey: item.id)));
          },
          // A later day: look at it now, start it on the day (Stage 7f).
          child: Text(_later(day.date) ? 'See the session' : 'Start training'),
        ),
        const SizedBox(height: 22),
        if (options.isNotEmpty) ...[
          const BLab('Move it to', list: true),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in options)
              OutlinedButton(
                onPressed: () async {
                  final target = week?.days.where((x) => DateUtils.isSameDay(x.date, d)).firstOrNull;
                  if (target != null && !await okToMoveOnto(ctx, target)) return;
                  await run(() => s.api.moveSession(item.id, d), 'Moved to ${_weekdayName(d)}');
                },
                child: Text(_weekdayName(d)),
              ),
          ]),
          const SizedBox(height: 18),
        ],
        TextButton(
          onPressed: () => run(() => s.api.skipSession(item.id), 'Skipped. The rest of your week stays the same.'),
          child: const Text('Skip this one'),
        ),
        if (item.moved)
          TextButton(
            onPressed: () => run(() => s.api.restoreSession(item.id), 'Back on its first day'),
            child: const Text('Put it back'),
          ),
      ]);
    }),
  );
}

String _weekdayName(DateTime d) => const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][d.weekday - 1];

// ───────────────────────────── one session

class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key, required this.sessionKey});

  final String sessionKey;

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  late Future<SessionPlan> _plan = context.read<AppState>().api.session(widget.sessionKey);

  /// Which step you're on, how long is left on it, and whether the clock runs
  /// (canvas: In a session). The clock is a guide; you move on when ready.
  int _at = 0;
  int? _left;
  bool _running = false;
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _toggle(SessionPlan p) {
    setState(() {
      _left ??= p.steps[_at].minutes * 60;
      _running = !_running;
    });
    _tick?.cancel();
    if (_running) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          _left = (_left ?? 0) - 1;
          if (_left! <= 0) {
            _left = 0;
            _running = false;
            _tick?.cancel();
          }
        });
      });
    }
  }

  void _next(SessionPlan p) {
    _tick?.cancel();
    setState(() {
      _running = false;
      if (_at < p.steps.length - 1) {
        _at++;
        _left = p.steps[_at].minutes * 60;
      } else {
        _at = p.steps.length;
      }
    });
    if (_at >= p.steps.length) _finish(p);
  }

  /// Stage 7f: go back a drill (a tap on "Next" by mistake), or jump to any
  /// drill by tapping it in the list. The clock starts fresh for that drill.
  void _goTo(SessionPlan p, int i) {
    if (i < 0 || i >= p.steps.length || i == _at) return;
    _tick?.cancel();
    Haptic.tick();
    setState(() {
      _running = false;
      _at = i;
      _left = null;
    });
  }

  Future<void> _finish(SessionPlan p) async {
    final ok = await showDoneSheet(context, p.key, title: p.title, minutes: p.minutes);
    if (ok && mounted) Navigator.of(context).pop();
  }

  String _clock(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    return FutureBuilder<SessionPlan>(
      future: _plan,
      builder: (context, snap) {
        if (snap.hasError || !snap.hasData) {
          return BPage(children: [
            if (snap.hasError)
              StateView.error(onRetry: () => setState(() => _plan = context.read<AppState>().api.session(widget.sessionKey)))
            else ...[const Skeleton(height: 220), const Skeleton(height: 260)],
          ]);
        }
        final p = snap.data!;
        final live = p.status == 'planned' && p.mode != 'rest' && !p.date.isAfter(DateTime.now()) && p.steps.isNotEmpty;
        final at = _at.clamp(0, p.steps.length - 1);
        final step = p.steps.isEmpty ? null : p.steps[at];
        final left = _left ?? (step?.minutes ?? 0) * 60;
        final film = p.steps.where((x) => x.film != null).firstOrNull;
        return Scaffold(
          body: SafeArea(
            child: EnterFade(
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
                // The inner-page template (Round 3): back, then the date as the
                // eyebrow, the title big, the length as one line.
                Row(children: [
                  BRoundButton(icon: 'back', label: 'Back', onTap: () => Navigator.of(context).maybePop()),
                  const Spacer(),
                  PepFace(_running ? PepMood.counting : PepMood.focused, size: 30),
                ]),
                const SizedBox(height: 14),
                Text(
                  (DateUtils.isSameDay(p.date, DateTime.now()) ? 'Today, ${DateFormat('EEEE d MMMM').format(p.date)}' : DateFormat('EEEE d MMMM').format(p.date)).toUpperCase(),
                  style: TType.eyebrow.copyWith(color: a.main),
                ),
                const SizedBox(height: 6),
                Text(p.title, style: Theme.of(context).textTheme.headlineLarge),
                if (p.minutes > 0) ...[
                  const SizedBox(height: 6),
                  Text('${p.minutes} min · ${p.steps.length} ${p.steps.length == 1 ? 'drill' : 'drills'}', style: bNote.copyWith(fontSize: 13.5)),
                ],
                const SizedBox(height: 18),
                if (step != null && live)
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Tk.rCard),
                      gradient: LinearGradient(
                        begin: const Alignment(-.6, -1),
                        end: const Alignment(.6, 1),
                        stops: const [0, .7],
                        colors: [Color.alphaBlend(a.main.withValues(alpha: .08), Tk.card), Tk.card],
                      ),
                    ),
                    child: Column(children: [
                      Wrap(spacing: 6, alignment: WrapAlignment.center, children: [
                        BChip('Now', color: a.on, background: a.main, caps: true),
                        if (p.focus.isNotEmpty) BChip(p.focus.first, color: Tk.ink, background: const Color(0xFF1C1C1C), caps: true),
                      ]),
                      const SizedBox(height: 10),
                      Text(step.name, textAlign: TextAlign.center, style: TType.cardTitle.copyWith(fontSize: 22, color: Tk.ink)),
                      const SizedBox(height: 10),
                      Text(_clock(left),
                          style: TextStyle(fontFamily: TType.display, fontSize: 60, height: 1, fontWeight: FontWeight.w600, color: a.main, fontFeatures: const [FontFeature.tabularFigures()])),
                      const SizedBox(height: 10),
                      Text(step.how, textAlign: TextAlign.center, style: bNote.copyWith(fontSize: 13)),
                      const SizedBox(height: 14),
                      Row(children: [
                        if (at > 0) ...[
                          BRoundButton(icon: 'back', label: 'Previous drill', onTap: () => _goTo(p, at - 1)),
                          const SizedBox(width: 10),
                        ],
                        Expanded(child: BCta(_running ? 'Pause' : (_left == null ? 'Start' : 'Go on'), ghost: true, height: Tk.btnInCard, onTap: () => _toggle(p))),
                        const SizedBox(width: 10),
                        Expanded(child: BCta(at < p.steps.length - 1 ? 'Next drill' : 'Finish', height: Tk.btnInCard, onTap: () => _next(p))),
                      ]),
                    ]),
                  ),
                if (step != null && live) const SizedBox(height: 18),
                Panel(
                  flat: true,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  child: Column(children: [
                    for (final (i, x) in p.steps.indexed)
                      Pressable(
                        // Stage 7f: tap a drill to go to it.
                        onTap: live && i != at ? () => _goTo(p, i) : null,
                        semanticLabel: live && i != at ? 'Go to ${x.name}' : null,
                        child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.line))),
                        child: Row(children: [
                          _StepMark(n: i + 1, done: p.status == 'done' || (live && i < at), now: live && i == at),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              // Step names in the header font (Stage 7c), like every title.
                              Text(x.name, style: TType.rowTitle.copyWith(fontSize: 16, color: live && i < at ? Tk.faint : Tk.ink)),
                              const SizedBox(height: 2),
                              Text(x.how, maxLines: live && i == at ? 1 : 3, overflow: TextOverflow.ellipsis, style: bNote),
                            ]),
                          ),
                          const SizedBox(width: 8),
                          Text('${x.minutes} min', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Tk.muted)),
                        ]),
                      ),
                      ),
                  ]),
                ),
                // Filming moved to the coloured button at the bottom (Stage 7c).
                if (film != null && !live)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text('Film the test and Pep counts it for you from the video.', textAlign: TextAlign.center, style: bNote),
                  ),
                const SizedBox(height: 18),
                SafetyNote(p.safety),
                const SizedBox(height: 18),
                if (live) ...[
                  BCta('Finish training', ghost: true, onTap: () => _finish(p)),
                  Center(
                    child: TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Stop for today', style: TextStyle(color: Tk.faint))),
                  ),
                ],
                if (p.status == 'done') const Text('Done. Nice work.', textAlign: TextAlign.center, style: TextStyle(color: Tk.muted)),
                if (p.mode == 'rest') BCta('Update how your body feels', ghost: true, onTap: () => showHealthSheet(context)),
              ]),
            ),
          ),
          // The inner-page template: the main action, coloured, at the bottom.
          bottomNavigationBar: !live && p.status == 'planned' && p.mode != 'rest' && (film != null || p.steps.isNotEmpty)
              ? SafeArea(
                  minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: film != null
                      ? BCta('Film: ${film.name}', icon: 'camera',
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => UploadScreen(drill: film.film))))
                      // Stage 7f: a session on a later day can be read but
                      // not started yet; say when, instead of a dead button.
                      : _later(p.date)
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Text('On ${DateFormat('EEEE d MMM').format(p.date)}. You can start it on the day.',
                                  textAlign: TextAlign.center, style: bNote),
                            )
                          : BCta('Start', onTap: () => _toggle(p)),
                )
              : null,
        );
      },
    );
  }
}

class _StepMark extends StatelessWidget {
  const _StepMark({required this.n, required this.done, required this.now});

  final int n;
  final bool done;
  final bool now;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? a.main : null,
        // Stage 7c: the glass circle, like every other icon circle.
        gradient: done ? null : GlassCircle.decoration.gradient,
        border: done ? null : (now ? Border.all(color: a.main, width: 1.5) : GlassCircle.decoration.border),
        boxShadow: now ? [BoxShadow(color: a.main.withValues(alpha: .14), spreadRadius: 5)] : null,
      ),
      child: done
          ? TIcon('check', size: 13, color: a.on, stroke: 6)
          : Text('$n', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: now ? a.main : Tk.faint)),
    );
  }
}

// ───────────────────────────── training done

/// "Training done!" (canvas: Training done): how it felt, whether anything
/// hurt, send the clip. Something hurt → Pep makes the next session easier
/// and points to an adult, doctor or physio. Returns true when logged.
Future<bool> showDoneSheet(BuildContext context, String key, {String? title, int? minutes}) async =>
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => SessionDoneScreen(sessionKey: key, title: title, minutes: minutes))) ?? false;

class SessionDoneScreen extends StatefulWidget {
  const SessionDoneScreen({super.key, required this.sessionKey, this.title, this.minutes});

  final String sessionKey;
  final String? title;
  final int? minutes;

  @override
  State<SessionDoneScreen> createState() => _SessionDoneScreenState();
}

class _SessionDoneScreenState extends State<SessionDoneScreen> {
  String effort = 'right';
  bool hurt = false;
  bool saving = false;

  Future<void> _done() async {
    final s = context.read<AppState>();
    setState(() => saving = true);
    try {
      // Stage 7f: never stuck on "Saving…": give up after 20 s and say so,
      // and don't wait for the week to reload before leaving.
      final next = await s.api.finishSession(widget.sessionKey, effort: effort, hurt: hurt).timeout(const Duration(seconds: 20));
      unawaited(s.loadWeek());
      if (!mounted) return;
      Navigator.of(context).pop(true);
      showToast(context, 'Training logged', detail: next);
      // Stage 7f: Pep gives one small hop (not when something hurts).
      if (!hurt) {
        PepFace.cheer();
      } else {
        Haptic.confirm();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      showToast(context, "Couldn't save it", detail: e is TimeoutException ? 'The connection is slow. Try Done again.' : '$e', ok: false, aboveTabs: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final line = [if (widget.title != null) widget.title!, if ((widget.minutes ?? 0) > 0) '${widget.minutes} min'].join(' · ');
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: EnterFade(
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 32, 20, 16), children: [
                Center(child: PepFace(hurt ? PepMood.concerned : PepMood.celebrating, size: 76)),
                const SizedBox(height: 10),
                Text('Training done!', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineLarge),
                const SizedBox(height: 6),
                Text('${line.isEmpty ? '' : '$line. '}It\'s saved in your schedule.', textAlign: TextAlign.center, style: bNote.copyWith(fontSize: 14)),
                const SizedBox(height: 20),
                Panel(
                  flat: true,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 14, bottom: 10),
                      child: Text('How did it feel?', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Tk.lab)),
                    ),
                    BSeg<String>(options: const {'easy': 'Easy', 'right': 'Just right', 'hard': 'Hard'}, value: effort, onChanged: (v) => setState(() => effort = v)),
                    const SizedBox(height: 14),
                    const Divider(height: 1),
                    const Padding(
                      padding: EdgeInsets.only(top: 14, bottom: 10),
                      child: Text('Did anything hurt?', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Tk.lab)),
                    ),
                    BSeg<bool>(options: const {false: 'No', true: 'Yes'}, value: hurt, onChanged: (v) => setState(() => hurt = v)),
                    const SizedBox(height: 14),
                  ]),
                ),
                if (hurt) ...[
                  const SizedBox(height: 14),
                  Pressable(
                    onTap: () => showHealthSheet(context),
                    child: const SafetyNote("Rest, and tell a parent or coach. If it still hurts, see a doctor or physio. I'll make your next session easier."),
                  ),
                ] else if (effort == 'hard') ...[
                  const SizedBox(height: 14),
                  const BPepNote(mood: PepMood.listening, text: "Thanks for telling me. I'll make the next one a bit easier."),
                ],
                const SizedBox(height: 14),
                Panel(flat: true, 
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  child: BRow(
                    icon: 'camera',
                    iconColor: Tk.pep,
                    tile: 40,
                    title: 'Filmed it?',
                    sub: "Send it and I'll review it with you.",
                    divider: false,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const UploadScreen())),
                  ),
                ),
              ]),
            ),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), child: BCta(saving ? 'Saving…' : 'Done', onTap: saving ? null : _done)),
        ]),
      ),
    );
  }
}

// ───────────────────────────── how your body feels

/// Health: guide and refer. Pep never diagnoses or gives food plans; it
/// changes the plan (lighter, or rest) and points to the right people.
/// How's your body: opens Pep › Health (canvas: Health: guide and refer).
Future<void> showHealthSheet(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HealthScreen()));

/// Pep › Health (canvas: "Health: guide and refer"). Pep is an AI football guide,
/// not a doctor: he says what to do and who can help, and changes the plan
/// (keep it, make it easier, pause it). No food plans, no diagnosis.
class HealthScreen extends StatelessWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final status = s.health?.status ?? s.week?.health ?? 'fine';
    final plan = switch (status) { 'sore' => 'easier', 'pain' || 'injured' => 'pause', _ => 'keep' };
    Future<void> set(String p) async {
      try {
        await s.setHealth(switch (p) { 'easier' => 'sore', 'pause' => 'injured', _ => 'fine' });
      } catch (e) {
        if (context.mounted) showToast(context, "Couldn't save it", detail: '$e', ok: false, aboveTabs: false);
      }
    }

    // Stage 7g round 2 (owner): one tangerine card on the moving mesh, no
    // lines between the steps; the plan below is the app's list.
    Widget step(int n, String t, String d) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle),
              child: Text('$n', style: const TextStyle(fontFamily: TType.display, fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: const TextStyle(fontFamily: TType.display, fontSize: 15.5, fontWeight: FontWeight.w600, color: Colors.white)),
                const SizedBox(height: 2),
                Text(d, style: const TextStyle(fontSize: 13, height: 1.4, color: Color(0xE6FFFFFF))),
              ]),
            ),
          ]),
        );
    const plans = {
      'keep': ('Keep my plan', "Change this any time. When you're back, I start you slowly.", 'check'),
      'easier': ('Make it easier', 'Shorter sessions, no sprints, no tests. Follow what your doctor or physio says first.', 'heart'),
      'pause': ('Pause it', "Nothing new until you say you're ready. Your progress is safe.", 'clock'),
    };
    return BPage(
      eyebrow: 'Pep',
      title: 'Health',
      sub: 'What to do if something hurts, and who can help. Pep is a guide, not a doctor.',
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Tk.rCard),
          child: Stack(children: [
            const Positioned.fill(child: WarmMesh(colours: CardLook.tangerine)),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  TIcon('shield', size: 20, color: Colors.white),
                  SizedBox(width: 10),
                  Flexible(child: Text('If something hurts', style: TextStyle(fontFamily: TType.display, fontSize: 20, fontWeight: FontWeight.w600, color: Colors.white))),
                ]),
                const SizedBox(height: 8),
                step(1, 'Stop and rest', "Don't play through pain."),
                step(2, 'Tell an adult', 'A parent, guardian or your coach.'),
                step(3, 'See a doctor or physio', "If it's swollen, you can't put weight on it, or it still hurts after a few days."),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0x2E000000), borderRadius: BorderRadius.circular(Tk.rTile)),
                  child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    TIcon('info', size: 16, color: Colors.white),
                    SizedBox(width: 10),
                    Expanded(child: Text("If it's serious, like a head injury or a lot of pain, get help straight away.", style: TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600, color: Colors.white))),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
        const BLab('Your plan while you recover', list: true),
        Panel(
          flat: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(children: [
            for (final e in plans.entries)
              Semantics(
                selected: e.key == plan,
                child: BRow(
                  icon: e.value.$3,
                  iconColor: e.key == plan ? context.accent.main : Tk.grey,
                  title: e.value.$1,
                  sub: e.value.$2,
                  onTap: e.key == plan ? null : () => set(e.key),
                ),
              ),
          ]),
        ),
        const BLab('Food and water', list: true),
        const Panel(flat: true, 
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(children: [
            BRow(icon: 'streak', title: 'Drink water through the day', sub: 'More on hot days and match days', iconColor: Tk.blue),
            BRow(icon: 'spot', title: 'Eat a proper meal before you play', sub: 'A few hours before, not right before', iconColor: Tk.green),
            BRow(icon: 'you', title: 'Want a food plan?', sub: "Ask a doctor or nutritionist. I don't make food plans.", iconColor: Tk.gold, divider: false),
          ]),
        ),
      ],
    );
  }
}

/// Pep › Sessions (canvas: Sessions): today's training, what's coming up,
/// what you've done lately.
class SessionsScreen extends StatelessWidget {
  const SessionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final w = s.week;
    final a = context.accent;
    final next = w?.nextSession;
    final coming = <(WeekDay, WeekItem)>[
      for (final d in w?.days ?? const <WeekDay>[])
        if (!d.date.isBefore(w!.today))
          for (final i in d.items)
            if ((i.isPep && i.mode != 'rest' || i.kind == 'test') && i.status == 'planned' && i.id != next?.$2.id) (d, i),
    ];
    final done = <(WeekDay, WeekItem)>[
      for (final d in (w?.days ?? const <WeekDay>[]).reversed)
        for (final i in d.items)
          if (i.status == 'done' && (i.isPep || i.kind == 'test')) (d, i),
    ];
    void open(WeekItem i) => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => i.kind == 'test' ? UploadScreen(drill: i.drill) : SessionScreen(sessionKey: i.id)));
    return BPage(
      eyebrow: 'Pep',
      title: 'Sessions',
      sub: 'Short sessions Pep fits around your week, aimed at what you are working on.',
      children: [
        // Round 11: the next session looks the same here as on My plan (one
        // component for one thing), under the same label.
        BLab('Next session', sub: next == null ? null : 'Picked from your goal and your latest videos'),
        const TrainingCard(),
        if (coming.isNotEmpty) ...[
          const BLab('Coming up', list: true),
          Panel(flat: true, 
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(children: [
              for (final (k, (d, i)) in coming.indexed)
                BRow(
                  // Pep's sessions and tests: his eye, his colour (Kinds).
                  icon: Kinds.icon(i.kind),
                  iconColor: Kinds.pep,
                  title: i.title,
                  sub: [d.weekday, if ((i.durationMin ?? 0) > 0) '${i.durationMin} min', if (i.mode == 'light') 'easy before the match', if (i.kind == 'test') "I'll time you"].join(' · '),
                  divider: k < coming.length - 1,
                  onTap: () => open(i),
                ),
            ]),
          ),
        ],
        if (done.isNotEmpty) ...[
          const BLab('Done lately', list: true),
          Panel(flat: true, 
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(children: [
              for (final (k, (d, i)) in done.indexed)
                Opacity(
                  opacity: .75,
                  child: BRow(
                    icon: 'check',
                    leading: TIcon('check', size: 16, color: a.on, stroke: 6),
                    round: true,
                    tileColor: a.main,
                    title: i.title,
                    sub: '${d.weekday} · done',
                    divider: k < done.length - 1,
                    onTap: () => open(i),
                  ),
                ),
            ]),
          ),
        ],
        // Links to other pages sit in a list at the end, like My focus.
        const BLab('More', list: true),
        BGroup([
          BRow(icon: 'calendar', title: 'Schedule', sub: 'Your week: your football and Pep\'s sessions', chevron: true, divider: false, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeekScreen()))),
        ]),
      ],
    );
  }
}

/// Today's training (canvas: Pep tab and Sessions): cone tile, what it is,
/// a big play button, what it trains, how long.
class TrainingCard extends StatelessWidget {
  const TrainingCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final next = s.week?.nextSession;
    void go(Widget p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => p));
    final open = next == null ? () => go(const WeekScreen()) : () => go(SessionScreen(sessionKey: next.$2.id));
    // Sessions are green (colour jobs): the same aura card as challenges and tests.
    // Round 10: with no session left, the same card greyed out, so it's
    // plainly "nothing to do now" rather than a bright card to tap.
    final card = AuraCard(
      aura: Aura.green,
      icon: 'cone',
      image: Modules.photos['training'],
      label: next == null ? 'This week' : (next.$1.isToday ? "Today's training" : 'Next · ${next.$1.weekday}'),
      title: next?.$2.title ?? 'No session left this week',
      details: [
        if (next != null && (next.$2.durationMin ?? 0) > 0) ('clock', '${next.$2.durationMin} min'),
        if (next != null && next.$2.mode == 'light') ('info', 'Easy, before your match'),
      ],
      // Stage 7f: Pep's line sits under the title, never as a loose
      // paragraph at the bottom of the card; why he picked it goes in the
      // section's subtext, outside the card.
      sub: next == null ? "You've done this week's sessions. Rest well." : null,
      trailing: next == null ? null : GlassButton(icon: 'play', label: 'Start training', size: 48, onTap: open),
      onTap: open,
    );
    if (next != null) return card;
    return Opacity(
      opacity: .5,
      child: ColorFiltered(
        // Greyscale: the luminance weights of red, green and blue.
        colorFilter: const ColorFilter.matrix([
          .2126, .7152, .0722, 0, 0, //
          .2126, .7152, .0722, 0, 0, //
          .2126, .7152, .0722, 0, 0, //
          0, 0, 0, 1, 0,
        ]),
        child: card,
      ),
    );
  }
}

// ───────────────────────────── your own football

/// Add or change your own football: team training, matches, school, games.
/// Pep fits its sessions around these. Adding has its own button; changing an
/// existing one saves as you go (the edit-sheet rule), with Remove at the end.
Future<void> showEventSheet(BuildContext context, {String? eventId, String? initialKind, DateTime? date}) async {
  final String? kindArg = initialKind;
  final s = context.read<AppState>();
  FootballEvent? found;
  if (eventId != null) {
    try {
      found = (await s.api.events()).where((e) => e.id == eventId).firstOrNull;
    } catch (_) {}
  }
  if (!context.mounted) return;
  final existing = found;
  var kind = existing?.kind ?? kindArg ?? 'team';
  final days = {...?existing?.weekdays};
  final time = TextEditingController(text: existing?.time ?? '16:00');
  var saving = false;
  const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  // Stage 7f: every week (on some days) or just once (on one date).
  // Planning a free day (My plan): just that day, once.
  var once = existing?.onDate != null || date != null;
  var onDate = existing?.onDate ?? (date == null ? DateUtils.dateOnly(DateTime.now()) : DateUtils.dateOnly(date));

  bool ready() => once || days.isNotEmpty;

  Map<String, dynamic> body() {
    final t = time.text.trim();
    return {
      if (once) 'onDate': DateFormat('yyyy-MM-dd').format(onDate) else 'weekdays': days.toList()..sort(),
      if (RegExp(r'^\d\d:\d\d$').hasMatch(t)) 'time': t,
    };
  }

  Future<void> saveExisting() async {
    if (existing == null || !ready()) return;
    try {
      await s.api.updateEvent(existing.id, body());
      await s.scheduleEdited();
    } catch (e) {
      if (context.mounted) showToast(context, "Couldn't save that", detail: '$e', ok: false, aboveTabs: false);
    }
  }

  await showEditSheet<void>(
    context,
    title: existing == null ? 'Add your football' : existing.title,
    child: StatefulBuilder(
      builder: (ctx, setState) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (existing == null) ...[
          const BLab('What is it?', list: true),
          const SizedBox(height: 8),
          SingleChips<String>(
            // Stage 7g round 3: a trial lives here too, so there's one place
            // to add anything. It opens the trial's own sheet (one date).
            options: {'team': 'Team training', 'match': 'Match', 'school': 'School training', 'game': 'Game with friends', if (existing == null) 'trial': 'Trial', 'other': 'Another event'},
            value: kind,
            onChanged: (v) {
              if (v == 'trial') {
                Navigator.of(ctx).pop();
                showCountdownSheet(context, kind: 'trial', date: once ? onDate : null);
                return;
              }
              setState(() => kind = v);
            },
            scroll: false,
          ),
          const SizedBox(height: 20),
        ],
        const BLab('How often?', list: true),
        const SizedBox(height: 8),
        SingleChips<bool>(
          options: const {false: 'Every week', true: 'Just once'},
          value: once,
          onChanged: (v) {
            setState(() => once = v);
            saveExisting();
          },
          scroll: false,
        ),
        const SizedBox(height: 20),
        if (once) ...[
          const BLab('Which day?', list: true),
          const SizedBox(height: 8),
          Pressable(
            onTap: () async {
              final d = await showDatePicker(
                context: ctx,
                initialDate: onDate,
                firstDate: DateUtils.dateOnly(DateTime.now()).subtract(const Duration(days: 30)),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (d == null) return;
              setState(() => onDate = d);
              saveExisting();
            },
            semanticLabel: 'Pick the day',
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(Tk.rTile)),
              child: Row(children: [
                const TIcon('calendar', size: 18, color: Tk.muted),
                const SizedBox(width: 12),
                Expanded(child: Text(DateFormat('EEEE d MMMM').format(onDate), style: const TextStyle(fontSize: 16, color: Tk.ink))),
                const Text('Change', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Tk.inkSoft)),
              ]),
            ),
          ),
        ] else ...[
          const BLab('Which days?', list: true),
          const SizedBox(height: 8),
          MultiChips<int>(
            options: {for (var i = 0; i < 7; i++) i: names[i]},
            values: days,
            onChanged: (v) {
              setState(() {
                days
                  ..clear()
                  ..addAll(v);
              });
              saveExisting();
            },
          ),
        ],
        const SizedBox(height: 20),
        TextField(
          controller: time,
          keyboardType: TextInputType.datetime,
          decoration: const InputDecoration(labelText: 'Time (24 hour)', hintText: '16:00'),
          onSubmitted: (_) => saveExisting(),
        ),
        const SizedBox(height: 24),
        if (existing == null)
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: saving || !ready()
                  ? null
                  : () async {
                      setState(() => saving = true);
                      try {
                        await s.api.addEvent({'kind': kind, ...body()});
                        await s.scheduleEdited();
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (context.mounted) showToast(context, 'Added', detail: 'Pep has fitted your week around it.');
                      } catch (e) {
                        setState(() => saving = false);
                        if (context.mounted) showToast(context, "Couldn't add it", detail: '$e', ok: false, aboveTabs: false);
                      }
                    },
              child: const Text('Add it'),
            ),
          )
        else
          Center(
            child: TextButton(
              onPressed: () async {
                final sure = await confirmSheet(ctx,
                    title: 'Remove ${existing.title}?',
                    text: existing.onDate != null ? 'It comes off your schedule. Pep fits your week again.' : 'It comes off your schedule every week. Pep fits your week again.',
                    action: 'Remove it');
                if (!sure) return;
                try {
                  await s.api.deleteEvent(existing.id);
                  await s.scheduleEdited();
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (context.mounted) showToast(context, 'Removed', detail: 'Pep has fitted your week again.');
                } catch (e) {
                  if (context.mounted) showToast(context, "Couldn't remove it", detail: '$e', ok: false, aboveTabs: false);
                }
              },
              child: const Text('Remove'),
            ),
          ),
      ]),
    ),
  );
  // Leaving the sheet with a new time typed but not submitted still saves it.
  await saveExisting();
}


/// The month at a glance (Stage 7b): a calendar grid with a coloured dot for
/// each kind of thing on a day (Pep, team, match or event, school). Tap a day
/// to open its week. Built from the same weeks the week view shows, one
/// request per week, so it never disagrees with them.
class MonthView extends StatefulWidget {
  const MonthView({super.key, required this.around, required this.onPick, this.challenge});

  /// Any day in the month to show first.
  final DateTime around;

  /// This week's challenge: an orange dot on its last day.
  final WeeklyChallenge? challenge;
  final ValueChanged<DateTime> onPick;

  @override
  State<MonthView> createState() => _MonthViewState();
}

class _MonthViewState extends State<MonthView> {
  late DateTime _first = DateTime(widget.around.year, widget.around.month);
  final Map<DateTime, WeekDay> _days = {};
  bool _loading = false;
  int? _seen;

  @override
  void initState() {
    super.initState();
    _load();
  }

  DateTime get _gridStart => DateTime(_first.year, _first.month, 1 - (_first.weekday - 1));

  Future<void> _load() async {
    final s = context.read<AppState>();
    setState(() => _loading = true);
    try {
      // Stage 7f: step by calendar days, not by 7 x 24 hours: across the
      // clocks changing, adding hours lands on the wrong day (November
      // showed the same week twice).
      for (var m = _gridStart; m.isBefore(DateTime(_first.year, _first.month + 1)); m = DateTime(m.year, m.month, m.day + 7)) {
        final week = await s.api.week(start: m);
        for (final d in week.days) {
          _days[DateUtils.dateOnly(d.date)] = d;
        }
        if (!mounted) return;
        setState(() {});
      }
    } catch (_) {
      // Days that couldn't load simply show no dots.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _shift(int months) {
    setState(() => _first = DateTime(_first.year, _first.month + months));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    // Same rule as the schedule: a change refreshes the month in place.
    final version = context.watch<AppState>().scheduleVersion;
    _seen ??= version;
    if (_seen != version) {
      _seen = version;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    final a = context.accent;
    final today = DateUtils.dateOnly(DateTime.now());
    Color? colour(String kind) => scheduleColour(kind, team: a.main);
    // Whole weeks from the Monday on or before the 1st to the Sunday on or
    // after the month's last day.
    final weeks = ((_first.weekday - 1) + DateUtils.getDaysInMonth(_first.year, _first.month) + 6) ~/ 7;
    final cells = [for (var i = 0; i < weeks * 7; i++) DateUtils.dateOnly(DateTime(_gridStart.year, _gridStart.month, _gridStart.day + i))];
    return Panel(
      child: Column(children: [
        Row(children: [
          BRoundButton(icon: 'back', label: 'Month before', onTap: () => _shift(-1)),
          Expanded(
            child: Text(DateFormat('MMMM y').format(_first), textAlign: TextAlign.center, style: TType.rowTitle.copyWith(fontSize: 16, color: Tk.ink)),
          ),
          BRoundButton(icon: 'chevron', label: 'Month after', onTap: () => _shift(1)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
            Expanded(child: Text(d, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Tk.muted))),
        ]),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: .9,
          children: [
            for (final d in cells)
              Builder(builder: (_) {
                final inMonth = d.month == _first.month;
                // Stage 7f: past days show only what you actually did (no
                // plan drawn back over weeks before you had one).
                final past = d.isBefore(today);
                final kinds = {
                  if (_days[d]?.countdown != null) Kinds.trial,
                  if (widget.challenge != null && DateUtils.isSameDay(widget.challenge!.endsOn, d)) Tk.orange,
                  for (final i in _days[d]?.items ?? const <WeekItem>[])
                    if (i.mode != 'rest' && (!past || i.status == 'done')) colour(i.kind),
                }.whereType<Color>().toList();
                final isToday = d == today;
                return Pressable(
                  onTap: inMonth ? () => widget.onPick(d) : null,
                  semanticLabel: DateFormat('EEEE d MMMM').format(d),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: isToday ? BoxDecoration(color: a.main, shape: BoxShape.circle) : null,
                      child: Text('${d.day}',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: isToday ? a.on : (inMonth ? (past ? Tk.muted : Tk.ink) : Tk.off))),
                    ),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 6,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        for (final c in kinds.take(3))
                          Container(width: 5, height: 5, margin: const EdgeInsets.symmetric(horizontal: 1.5), decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                      ]),
                    ),
                  ]),
                );
              }),
          ],
        ),
        if (_loading) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator(minHeight: 2)),
      ]),
    );
  }
}

/// A day after today (sessions on it can be read, not started).
bool _later(DateTime d) {
  final now = DateTime.now();
  return DateTime(d.year, d.month, d.day).isAfter(DateTime(now.year, now.month, now.day));
}
