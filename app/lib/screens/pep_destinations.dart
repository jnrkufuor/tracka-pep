import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../state/goal_config.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import '../widgets/visual_cards.dart';
import 'home_screen.dart' show WeekCard;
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
    await s.loadWeek();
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

/// My plan: the team first (Pep plans around it), the next session, then the
/// two existing screens: the schedule and the sessions list.
class MyPlanScreen extends StatelessWidget {
  const MyPlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cfg = s.goalCfg;
    final goal = cfg?.behaviour;
    final on = planIsOn(s);
    final w = s.week;
    final team = teamThisWeek(w);
    final hurt = const ['pain', 'injured'].contains(s.health?.status ?? w?.health);
    void go(Widget p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => p));
    final sub = switch (goal) {
      'school' => 'Preparation around your days, aimed at the date you set. No date yet? A general plan for your position.',
      'academy' => s.me?.profile.level == 'academy'
          ? 'Extra work that fits around your academy sessions, never on top of them.'
          : 'Sessions for the skills you are working on, around your own football.',
      'standout' => 'Your team comes first. Pep adds short sessions on free days only, and keeps match weeks light.',
      'better' => 'A few short sessions a week. Skip or move any of them; nothing piles up.',
      'fun' => 'One short session a week to stay fit for your games. Turn it off any time.',
      'discover' => 'Optional sessions you asked for, around your own football. Your profile never depends on them.',
      _ => 'Your week with Pep.',
    };
    return BPage(
      eyebrow: 'Pep',
      title: 'My plan',
      sub: on ? sub : null,
      children: [
        if (!on) ...[
          const BPepNote(
            mood: PepMood.calm,
            title: 'No plan yet',
            text: "You don't need one to enjoy your football. If you'd like, I'll fit one short session a week around your games.",
          ),
          if (cfg?.plan == PlanActivation.optIn || cfg?.id == 'improve') BCta('Turn on a plan', onTap: () => setPlan(context, on: true)),
        ] else ...[
          // The week at a glance (Stage 7b: the widget Home used to have).
          if (w != null) ...[
            const BLab('This week'),
            const _PlanWeek(),
          ],
          if (team.isNotEmpty) ...[
            const BLab('Your team this week'),
            Panel(flat: true, 
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: Column(children: [
                for (final (k, (d, i)) in team.indexed)
                  BRow(
                    icon: i.kind == 'match' ? 'calendar' : 'users',
                    iconColor: Tk.blue,
                    title: i.title,
                    sub: [d.isToday ? 'Today' : DateFormat('EEEE').format(d.date), if (i.time != null) i.time!].join(' · '),
                    divider: k < team.length - 1,
                  ),
              ]),
            ),
            const InfoNote('Pep never adds a session on a team day, and keeps the days around a match light.'),
          ],
          if (hurt)
            Pressable(
              onTap: () => go(const HealthScreen()),
              child: const SafetyNote('Resting: your sessions are paused until you feel better. Your team days stay on your schedule; tell your coach if something hurts.', icon: 'shield'),
            )
          else ...[
            const BLab('Next session'),
            const TrainingCard(),
          ],
          Panel(flat: true, 
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(children: [
              BRow(icon: 'calendar', title: 'Schedule', sub: 'Your week: your football and Pep\'s sessions', chevron: true, onTap: () => go(const WeekScreen())),
              BRow(
                icon: 'cone',
                iconColor: Tk.green,
                title: 'Sessions',
                sub: 'Coming up and done lately',
                chevron: true,
                divider: cfg?.id == 'improve',
                onTap: () => go(const SessionsScreen()),
              ),
              // Improve my game: Pep reshapes the plan when this changes.
              if (cfg?.id == 'improve')
                BRow(
                  icon: 'users',
                  title: 'How you usually play',
                  sub: _playsWords[s.settings.playsWith] ?? 'Not set: tell Pep',
                  chevron: true,
                  divider: false,
                  onTap: () => showPlaysWithSheet(context),
                ),
            ]),
          ),
          if (cfg?.plan == PlanActivation.optIn || cfg?.id == 'improve') BCta('Turn the plan off', ghost: true, onTap: () => setPlan(context, on: false)),
        ],
      ],
    );
  }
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


/// The seven days of the plan with the picked day's session (WeekCard),
/// keeping which day is picked while you look.
class _PlanWeek extends StatefulWidget {
  const _PlanWeek();

  @override
  State<_PlanWeek> createState() => _PlanWeekState();
}

class _PlanWeekState extends State<_PlanWeek> {
  DateTime? _picked;

  @override
  Widget build(BuildContext context) {
    final w = context.watch<AppState>().week;
    if (w == null) return const SizedBox();
    return WeekCard(week: w, picked: _picked, onPick: (d) => setState(() => _picked = d));
  }
}
