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
  final c = goalConfig(s.me?.profile.goal, level: s.me?.profile.level);
  if (c == null) return false;
  return switch (c.plan) {
    PlanActivation.byDefault => true,
    PlanActivation.optIn => (s.week?.sessionsPerWeek ?? 0) > 0,
    PlanActivation.off => false,
  };
}

/// Casual: turn the plan on (one short session a week) or off again. The
/// server remembers the choice (settings.planOptIn) and the number.
Future<void> setPlan(BuildContext context, {required bool on}) async {
  final s = context.read<AppState>();
  try {
    await s.saveSettings({'planOptIn': on, if (on) 'sessionsPerWeek': 1});
    await s.loadWeek();
    if (context.mounted) {
      showToast(context, on ? 'Plan on: one short session a week' : 'Plan off. Your results are kept.', aboveTabs: false);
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
    final goal = s.me?.profile.goal;
    final cfg = goalConfig(goal, level: s.me?.profile.level);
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
          if (cfg?.plan == PlanActivation.optIn) BCta('Turn on a plan', onTap: () => setPlan(context, on: true)),
        ] else ...[
          if (team.isNotEmpty) ...[
            const BLab('Your team this week'),
            Panel(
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
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(children: [
              BRow(icon: 'calendar', title: 'Schedule', sub: 'Your week: your football and Pep\'s sessions', chevron: true, onTap: () => go(const WeekScreen())),
              BRow(icon: 'cone', iconColor: Tk.green, title: 'Sessions', sub: 'Coming up and done lately', chevron: true, divider: false, onTap: () => go(const SessionsScreen())),
            ]),
          ),
          if (cfg?.plan == PlanActivation.optIn) BCta('Turn the plan off', ghost: true, onTap: () => setPlan(context, on: false)),
        ],
      ],
    );
  }
}

/// One of Pep's four doors on the overview: icon, name, one line of status.
class PepDoor extends StatelessWidget {
  const PepDoor({super.key, required this.icon, required this.colour, required this.title, required this.sub, required this.onTap, this.fresh = false});

  final String icon;
  final Color colour;
  final String title;
  final String sub;
  final VoidCallback onTap;

  /// Something new inside (a review ready): a small dot, like the old pills.
  final bool fresh;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        semanticLabel: fresh ? '$title, something new. $sub' : '$title. $sub',
        child: Container(
          constraints: const BoxConstraints(minHeight: 112),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(Tk.rCard)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              IconTile(icon: icon, size: 36, color: colour),
              const Spacer(),
              if (fresh) Container(width: 10, height: 10, decoration: BoxDecoration(color: context.accent.main, shape: BoxShape.circle)),
            ]),
            const SizedBox(height: 12),
            Text(title, style: TType.rowTitle.copyWith(fontSize: 15.5, color: Tk.ink)),
            const SizedBox(height: 2),
            Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: bNote.copyWith(fontSize: 12.5)),
          ]),
        ),
      );
}
