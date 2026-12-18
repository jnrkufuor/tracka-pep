import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../state/goal_config.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/pep_parts.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import '../widgets/tracka_switch.dart';
import '../widgets/visual_cards.dart';
import 'home_screen.dart' show showCountdownSheet;
import 'pep_screen.dart' show TestScreen;
import 'training_screens.dart';

/// Pep's four destinations (UX spec v1.1 §7): My plan, My focus, Video
/// feedback, Progress. Each is an entry point to screens that already work,
/// never a copy of them:
///
///   My plan         this screen → Schedule (WeekScreen), Sessions (SessionsScreen)
///   My focus        FocusScreen (pep_screen.dart)
///   Video feedback  ReviewsScreen (review_screens.dart) → Tips
///   Progress        NumbersScreen → NumberScreen (pep_screen.dart)
///
/// Concept: CONSOLIDATED ENTRY POINTS. The data and the working screens stay
/// where they are; Pep gives them four clear doors, so nothing is shown twice
/// and no route breaks (handbook chapter 09, exercise 26).

/// Is a training plan on for this player? Planning goals: yes by default.
/// Casual: only if they asked (the server sends sessionsPerWeek 0 otherwise,
/// see store.plan_sessions). Explore: never.
bool planIsOn(AppState s) {
  final c = s.goalCfg;
  if (c == null) return false;
  return switch (c.plan) {
    // Improve my game plans by default and can be turned off (0 sessions).
    PlanActivation.byDefault => c.id != 'improve' || (s.week?.sessionsPerWeek ?? 1) > 0,
    PlanActivation.optIn => (s.week?.sessionsPerWeek ?? 0) > 0,
    PlanActivation.off => false,
  };
}

/// Casual: turn the plan on (one short session a week) or off again. The
/// server remembers the choice (settings.planOptIn) and the number.
Future<void> setPlan(BuildContext context, {required bool on}) async {
  final s = context.read<AppState>();
  // Improve my game plans by default: off is 0 sessions, on is the default 3.
  final improve = s.goalCfg?.id == 'improve';
  try {
    await s.saveSettings(improve ? {'sessionsPerWeek': on ? 3 : 0} : {'planOptIn': on, if (on) 'sessionsPerWeek': 1});
    await s.scheduleEdited();
    if (context.mounted) {
      showToast(context, on ? (improve ? 'Plan on: three short sessions a week' : 'Plan on: one short session a week') : 'Plan off. Your results are kept.', aboveTabs: false);
    }
  } catch (e) {
    if (context.mounted) showToast(context, "Couldn't change that", detail: '$e', ok: false, aboveTabs: false);
  }
}

/// The team's training and matches this week, from today (commitments).
List<(WeekDay, WeekItem)> teamThisWeek(Week? w) => [
      for (final d in w?.days ?? const <WeekDay>[])
        if (!d.date.isBefore(w!.today))
          for (final i in d.items)
            if ((i.kind == 'team' || i.kind == 'match') && i.status != 'skipped') (d, i),
    ];

/// My plan (Stage 7g, board "Pep v2 · My plan"): what to actually do, and
/// when. A week you can tap; under it the picked day in the look of each
/// kind (the next Pep session as a photo card that says which skill it
/// trains, a match with its photo, your team with a blue edge, recovery
/// quiet); then what's coming up. Managing the schedule and your training
/// preferences are small chips at the end. The same week data as Home's
/// priority and the schedule (GET /v1/week), so all three agree.
class MyPlanScreen extends StatefulWidget {
  const MyPlanScreen({super.key});

  @override
  State<MyPlanScreen> createState() => _MyPlanScreenState();
}

class _MyPlanScreenState extends State<MyPlanScreen> {
  DateTime? _picked;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cfg = s.goalCfg;
    final on = planIsOn(s);
    final w = s.week;
    final hurt = const ['pain', 'injured'].contains(s.health?.status ?? w?.health);
    void go(Widget p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => p));
    if (w == null) {
      return const BPage(eyebrow: 'Pep', title: 'My plan', children: [Skeleton(height: 120), Skeleton(height: 210)]);
    }
    final picked = _picked ?? w.today;
    final day = w.days.where((d) => DateUtils.isSameDay(d.date, picked)).firstOrNull ?? w.days.first;
    bool shows(WeekItem i) => i.status != 'skipped' && (on || !(i.isPep || i.kind == 'test'));
    final items = [for (final i in day.items) if (shows(i)) i];
    // The day's Pep session leads as the photo card; everything else in
    // its own look under it.
    final session = items.where((i) => i.kind == 'pep' && i.mode != 'rest').firstOrNull;
    // Coming up (round 3, owner): real things only, never free days. What's
    // on after the picked day this week, then your trial if it's later.
    final later = [
      for (final d in w.days)
        if (d.date.isAfter(day.date) && !d.date.isBefore(w.today)) ...[
          if (d.countdown != null) (d, null as WeekItem?),
          for (final i in d.items)
            if (shows(i) && i.kind != 'rest' && i.mode != 'rest') (d, i),
        ],
    ].take(4).toList();
    final trialDate = s.settings.countdownDate;
    final trialTitle = s.settings.countdown?['title'] as String?;
    final trialLater = trialDate != null && trialTitle != null && trialDate.isAfter(w.days.last.date) ? trialDate : null;
    void open(WeekDay d, WeekItem i) {
      if (i.isPep && i.mode != 'rest') {
        go(SessionScreen(sessionKey: i.id));
      } else if (i.kind == 'test') {
        go(TestScreen(drill: i.drill ?? '', name: i.title));
      } else {
        go(const WeekScreen());
      }
    }

    final label = day.isToday ? 'Today' : DateFormat('EEEE').format(day.date);
    final canToggle = cfg?.plan == PlanActivation.optIn || cfg?.id == 'improve';
    return BPage(
      eyebrow: 'Pep',
      title: 'My plan',
      // Stage 7g (owner): turning the plan on or off is a functional button
      // at the top right, not a card or a chip in the page.
      actions: [if (canToggle) PlanToggle(on: on)],
      children: [
        if (hurt)
          Pressable(
            onTap: () => go(const HealthScreen()),
            child: const SafetyNote('Resting: your sessions are paused until you feel better. Your team days stay on your schedule; tell your coach if something hurts.', icon: 'shield'),
          ),
        PlanCalendar(week: w, picked: day.date, planOn: on, onPick: (d) => setState(() => _picked = d)),
        // The picked day, then what's coming up: every item the same small
        // card (DayItemCard), and a day with nothing on it says so.
        BLab(label, note: DateFormat('EEE d MMM').format(day.date)),
        if (day.countdown != null) CountdownDayCard(date: day.date, title: day.countdown!, onTap: () => showCountdownSheet(context)),
        if (items.isEmpty && day.countdown == null)
          // Nothing on: say so, and let them plan something on that day.
          FreeDayCard(day: day, onTap: day.date.isBefore(w.today) ? null : () => showEventSheet(context, date: day.date))
        else
          for (final i in items) DayItemCard(day: day, item: i, onOpen: () => open(day, i)),
        if (session != null && session.mode == 'light' && !hurt)
          Text(day.matchDay ? 'Light today: it\'s match day.' : 'Light today: a match is close.', style: bNote),
        const BLab('Coming up'),
        if (later.isEmpty && trialLater == null)
          const EmptyState(compact: true, icon: 'calendar', title: 'Nothing else this week', message: 'What you add shows here.')
        else ...[
          for (final (d, i) in later)
            if (i == null)
              CountdownDayCard(date: d.date, title: d.countdown!, onTap: () => showCountdownSheet(context))
            else
              DayItemCard(day: d, item: i, onOpen: () => open(d, i)),
          if (trialLater != null) CountdownDayCard(date: trialLater, title: trialTitle!, onTap: () => showCountdownSheet(context)),
        ],
        // The plan's own places, as the app's list (owner: bring the
        // buttons back, same spacing every time).
        const BLab('Your plan', list: true),
        Panel(
          flat: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(children: [
            BRow(icon: 'calendar', title: 'Full schedule', sub: 'Your football and Pep\'s sessions', chevron: true, onTap: () => go(const WeekScreen())),
            // No team days yet: the easy way to add them.
            if (!w.days.any((d) => d.items.any((i) => i.kind == 'team' || i.kind == 'match')))
              BRow(icon: Kinds.icon('team'), iconColor: Kinds.team, title: 'Add your team days', sub: 'Pep plans around your training and matches', chevron: true, onTap: () => go(const WeekScreen())),
            if (on) BRow(icon: 'pep', iconColor: Kinds.pep, title: 'Sessions', sub: 'Coming up and done lately', chevron: true, onTap: () => go(const SessionsScreen())),
          ]),
        ),
      ],
    );
  }
}

/// The plan's on/off switch for the top of My plan: a dark pill with the
/// word and the app's switch (TSwitch). Changing it saves at once.
class PlanToggle extends StatelessWidget {
  const PlanToggle({super.key, required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) => Semantics(
        toggled: on,
        button: true,
        label: on ? 'Plan on. Turn it off' : 'Plan off. Turn it on',
        excludeSemantics: true,
        child: Pressable(
          onTap: () => setPlan(context, on: !on),
          child: Glass(
            dark: true,
            child: Container(
              height: 44,
              padding: const EdgeInsets.only(left: 16, right: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(on ? 'Plan on' : 'Plan off', style: TType.rowTitle.copyWith(fontSize: 14, color: Tk.ink)),
                const SizedBox(width: 8),
                IgnorePointer(child: TSwitch(value: on, onChanged: (_) {})),
              ]),
            ),
          ),
        ),
      );
}

const _playsWords = {'friends': 'With friends', 'team': 'With a team', 'alone': 'On my own', 'starting': 'Just getting started'};

/// Improve my game: change how you usually play. Pep's plan follows at once
/// (with a team: Push; otherwise Steady; a date ahead: Trial-ready).
Future<void> showPlaysWithSheet(BuildContext context) {
  final s = context.read<AppState>();
  return showEditSheet<void>(
    context,
    title: 'How do you usually play?',
    sub: 'Pep fits your plan around it.',
    child: Builder(
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final e in _playsWords.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                try {
                  await s.saveSettings({'playsWith': e.key});
                  await s.loadWeek();
                } catch (err) {
                  if (context.mounted) showToast(context, "Couldn't save that", detail: '$err', ok: false, aboveTabs: false);
                }
              },
              child: Text(e.value),
            ),
          ),
      ]),
    ),
  );
}

/// One of Pep's four doors on the overview: a Glow card ([VisualTile]) with
/// the door's job colour, a glass icon, a small label, its name and one line
/// of status. The same four doors in the same places for every development
/// goal; only the words inside change.
class PepDoor extends StatelessWidget {
  const PepDoor({
    super.key,
    required this.icon,
    required this.colour,
    required this.title,
    required this.sub,
    required this.onTap,
    this.eyebrow,
    this.pep,
    this.fresh = false,
    this.wide = false,
    this.pepTint = false,
    this.status,
  });

  /// The always-there dot (Stage 7c). Null: neon when something's new,
  /// otherwise white.
  final TileStatus? status;

  /// In Pep's violet: a review of his is ready (Stage 7b).
  final bool pepTint;

  final String icon;
  final Color colour;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final String? eyebrow;

  /// Pep himself in the glass, in place of the icon.
  final PepMood? pep;

  /// Something new inside (a review ready): the dot on the card's edge.
  final bool fresh;
  final bool wide;

  @override
  Widget build(BuildContext context) => VisualTile(
        icon: icon,
        colour: colour,
        eyebrow: eyebrow,
        title: title,
        // Stage 7c: Pep's doors show their name only; the dot says the state.
        sub: '',
        pep: pep,
        status: status ?? (fresh ? TileStatus.fresh : TileStatus.some),
        wide: wide,
        compact: !wide,
        pepTint: pepTint,
        onTap: onTap,
      );
}


