import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/pep_parts.dart';
import '../widgets/pitch_picker.dart' show PitchPicker;
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import '../widgets/scout_road.dart';
import '../widgets/visual_cards.dart';
import '../state/goal_config.dart';
import 'home_screen.dart' show openUpload, showCountdownSheet;
import 'video_screen.dart' show VideoScreen;
import 'pep_destinations.dart';
import 'pitchside_screen.dart' show AllChallengesScreen;
import 'profile_screen.dart' show EditProfileScreen;
import 'review_screens.dart';
import 'training_screens.dart';

/// The Pep tab (UX spec v1.1 §7; Stage 3).
///
/// Three states, from the goal (goal_config.dart, PlanActivation):
///   active    Pep and one line for this goal → the one next step (small:
///             Home has the big card) → four destinations (My plan, My focus,
///             Video feedback, Progress) → the trial date (Trial-ready) or
///             profile preparation (Pathway) → health and recovery.
///   Casual    no plan unless asked: a video looked at, a challenge, results
///             if any, and "Want a training plan?".
///   Explore   Meet Pep, one-off video feedback, choose a goal. No grids.
/// No bands or comparisons anywhere (D3): measurements, bests and your own
/// trend only. Purple is Pep's colour; your main colour is you.
class PepScreen extends StatefulWidget {
  const PepScreen({super.key});

  @override
  State<PepScreen> createState() => _PepScreenState();

  /// "You have a match on Sunday. Today is your last big training day before it."
  static String weekLine(Week? w) {
    if (w == null) return "Here's your week with Pep.";
    final today = w.days.where((d) => d.isToday).firstOrNull;
    final match = w.days.where((d) => d.matchDay && !d.date.isBefore(today?.date ?? w.today)).firstOrNull;
    if (match == null) return 'No match this week. A good week to build.';
    if (match.isToday) return 'Match day today. Warm up well and enjoy it.';
    final gap = match.date.difference(today?.date ?? w.today).inDays;
    if (gap == 1) return 'You have a match tomorrow. Keep today light.';
    if (gap == 2) return 'You have a match on ${match.weekday}. Today is your last big training day before it.';
    return 'You have a match on ${match.weekday}.';
  }

}

class _PepScreenState extends State<PepScreen> {
  FocusState? focus;
  ProgressState? progress;
  bool _roadOpen = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AppState>().api;
    try {
      final f = await api.focus();
      if (mounted) setState(() => focus = f);
    } catch (_) {}
    try {
      final p = await api.progress();
      if (mounted) setState(() => progress = p);
    } catch (_) {}
  }

  String _greeting(String name) {
    final h = DateTime.now().hour;
    final part = h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening';
    return name.isEmpty ? '$part!' : '$part, $name!';
  }

  // Pep's cards grow into their page and shrink back (Stage 7b).
  void _go(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)).then((_) => _load());

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cfg = s.goalCfg;
    final health = s.health?.status ?? s.week?.health ?? 'fine';
    final hurt = health == 'pain' || health == 'injured';
    // Pep's face: worried when it hurts, calm when sore, excited when he has
    // a review waiting for you (as before the refactor), otherwise his idle look.
    final reviewWaiting = s.videos.any(s.isNewReview);
    final mood = switch (health) {
      'pain' || 'injured' => PepMood.concerned,
      'sore' => PepMood.calm,
      _ when reviewWaiting => PepMood.excited,
      _ => pepIdleMood(),
    };
    // Spec §7 "Activation and behaviour": Explore has no plan, Casual's is
    // opt-in, every other goal develops. The overview follows that, not just
    // Pep's opening line.
    final children = switch (cfg?.plan) {
      PlanActivation.off || null => _explore(s, hurt),
      PlanActivation.optIn when !planIsOn(s) => _casual(s, mood, hurt),
      _ => _active(s, cfg!, mood, hurt),
    };
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await s.refresh();
            await _load();
          },
          child: ListView(padding: EdgeInsets.fromLTRB(20, 16, 20, 110 + MediaQuery.paddingOf(context).bottom), children: [
            for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(height: 18), FadeInUp(index: i, child: c)],
          ]),
        ),
      ),
    );
  }

  /// Pep and one line: a greeting and what matters this week for THIS goal.
  Widget _header(AppState s, PepMood mood, String line) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _TapPep(mood: mood),
        const SizedBox(width: 14),
        Expanded(
          child: EnterFade(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_greeting(s.me?.profile.firstName ?? ''),
                  style: const TextStyle(fontFamily: TType.display, fontSize: 22, fontWeight: FontWeight.w600, height: 1.1, color: Tk.ink)),
              const SizedBox(height: 4),
              Text(line, style: const TextStyle(fontSize: 14, height: 1.4, color: Tk.muted)),
            ]),
          ),
        ),
      ]);

  /// Rest first: shown above everything else when the player said it hurts.
  Widget _restFirst() => Pressable(
        onTap: () => _go(const HealthScreen()),
        child: const SafetyNote('Rest first. Your sessions are paused until you feel better. If it still hurts, see a doctor or physio.', icon: 'shield'),
      );

  Widget _healthRow(AppState s) {
    final status = s.health?.status ?? s.week?.health ?? 'fine';
    return Panel(flat: true, 
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: BRow(
        icon: 'heart',
        iconColor: Tk.red,
        title: 'Health and recovery',
        sub: switch (status) {
          'sore' => 'Sore: your sessions are lighter for now',
          'pain' || 'injured' => 'Resting: sessions paused',
          _ => "How's your body? Tell Pep if something hurts",
        },
        chevron: true,
        divider: false,
        onTap: () => _go(const HealthScreen()),
      ),
    );
  }

  // ───────────────────────────── Active development (T, P, U, S; Casual with a plan)

  List<Widget> _active(AppState s, GoalConfig cfg, PepMood mood, bool hurt) {
    final f = focus;
    final w = s.week;
    final goal = cfg.behaviour;
    final ready = s.videos.where((v) => v.status == 'READY').toList();
    final watching = s.videos.where((v) => v.processing).length;
    final nums = progress?.numbers ?? const <NumberSeries>[];
    final pep = [for (final d in w?.days ?? const <WeekDay>[]) ...d.items.where((i) => i.isPep && i.mode != 'rest')];
    final done = pep.where((i) => i.status == 'done').length;
    final team = teamThisWeek(w);
    final countdown = progress?.countdown;
    final academyMode = s.me?.profile.level == 'academy';

    // One line that changes with the goal (spec §5, Pep posture).
    final line = hurt
        ? "Let's look after that first."
        : switch (goal) {
            'school' => countdown != null
                ? '${countdown.daysLeft} days to ${countdown.title}. ${countdown.daysLeft <= 2 ? 'Light days now.' : 'Steady preparation.'}'
                : 'No trial date yet, so a general plan for your position.',
            'academy' => academyMode ? 'Working around your academy sessions.' : 'Building a profile you can share, one step at a time.',
            'standout' => team.isEmpty ? PepScreen.weekLine(w) : 'Your team comes first. I fit around it.',
            'better' => 'Small steps this week. Nothing piles up.',
            _ => PepScreen.weekLine(w),
          };

    // The one next step, small: Home already shows the big card. A compact
    // photo card (visual_cards.dart), half the height of Home's hero.
    final next = w?.nextSession;
    final firstTeam = team.firstOrNull;
    String day(WeekDay d) => d.isToday ? 'Today' : DateFormat('EEEE').format(d.date);
    final Widget nextCard = switch (goal) {
      'standout' when firstTeam != null => PhotoActivityCard(
          height: 150,
          photo: Modules.photos[firstTeam.$2.kind == 'match' ? 'match' : 'team'],
          eyebrow: firstTeam.$2.kind == 'match' ? 'Next: your match' : 'Next: team training',
          title: firstTeam.$2.title,
          details: [('calendar', [day(firstTeam.$1), if (firstTeam.$2.time != null) firstTeam.$2.time!].join(' · ')), ('pep', 'Pep adds nothing on team days')],
          actionLabel: 'My plan',
          onTap: () => _go(const MyPlanScreen()),
        ),
      'better' when (f?.focus.isNotEmpty ?? false) => PhotoActivityCard(
          height: 150,
          photo: Modules.photoFor(f!.focus.first.name),
          eyebrow: "This week's focus",
          title: f.focus.first.name,
          details: const [('target', 'Why it matters, and how to practise it')],
          actionLabel: 'My focus',
          onTap: () => _go(const FocusScreen()),
        ),
      _ when next != null => PhotoActivityCard(
          height: 150,
          photo: Modules.photoFor(next.$2.title),
          eyebrow: 'Next session',
          title: next.$2.title,
          details: [
            ('calendar', day(next.$1)),
            if ((next.$2.durationMin ?? 0) > 0) ('clock', '${next.$2.durationMin} min'),
            if (next.$2.mode == 'light') ('heart', 'light'),
          ],
          icon: 'play',
          actionLabel: 'Start',
          onTap: () => _go(SessionScreen(sessionKey: next.$2.id)),
        ),
      _ => Panel(flat: true, 
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: BRow(icon: 'cone', iconColor: Tk.green, title: 'Nothing planned for now', sub: 'See your plan', chevron: true, divider: false, onTap: () => _go(const MyPlanScreen())),
        ),
    };

    // Tile order follows the goal: feedback is prominent for Pathway and Push (spec §7).
    final plan = PepDoor(
      icon: 'calendar',
      colour: VisualTile.plan,
      eyebrow: hurt ? 'Paused' : 'This week',
      title: 'My plan',
      status: hurt || pep.isEmpty ? TileStatus.empty : TileStatus.some,
      sub: hurt
          ? 'Paused while you rest'
          : pep.isEmpty
              ? (team.isEmpty ? 'Nothing planned this week' : 'Your team this week')
              : '$done of ${pep.length} ${pep.length == 1 ? 'session' : 'sessions'} done',
      onTap: () => _go(const MyPlanScreen()),
    );
    final focusTile = PepDoor(
      icon: 'target',
      colour: VisualTile.focus,
      eyebrow: 'Working on',
      title: 'My focus',
      status: (f?.focus.isEmpty ?? true) ? TileStatus.empty : TileStatus.some,
      sub: f == null ? '…' : (f.focus.isEmpty ? 'Picked from your goal and position' : f.focus.first.name),
      onTap: () => _go(const FocusScreen()),
    );
    // Pep's own colour. No video yet: Pep himself in the glass.
    final latest = ready.firstOrNull;
    final feedback = PepDoor(
      icon: 'pep',
      colour: VisualTile.feedback,
      pep: latest == null && watching == 0 ? PepMood.asking : (latest != null && s.isNewReview(latest) ? PepMood.excited : null),
      eyebrow: watching > 0 ? 'Pep is watching' : (latest == null ? 'Pep watches' : (s.isNewReview(latest) ? 'Review ready' : 'Reviewed')),
      title: 'Feedback',
      sub: watching > 0 ? 'Pep is watching $watching' : (ready.isEmpty ? 'Send Pep a video' : '${ready.length} ${ready.length == 1 ? 'review' : 'reviews'} · ${ready.first.displayTitle}'),
      status: ready.isNotEmpty && s.isNewReview(ready.first)
          ? TileStatus.fresh
          : (watching > 0 || ready.isNotEmpty ? TileStatus.some : TileStatus.empty),
      onTap: () => _go(const ReviewsScreen()),
    );
    final first = nums.firstOrNull;
    final prog = PepDoor(
      icon: 'chart',
      colour: VisualTile.progress,
      eyebrow: first == null ? 'Results' : (first.results.length < 2 ? 'Baseline' : 'Latest'),
      title: 'Progress',
      status: first == null ? TileStatus.empty : TileStatus.some,
      sub: first == null ? 'Nothing measured yet' : '${first.label}: ${first.show(first.latest)}${first.unit.isEmpty ? '' : ' ${first.unit}'}',
      onTap: () => _go(const NumbersScreen()),
    );
    // The same four doors in the same places for every development goal; only
    // what's inside changes (Stage 3 refinement 5).
    final tiles = [plan, focusTile, feedback, prog];

    final preparing = cfg.feature(Feature.profilePreparation) == Prominence.prominent;
    final steps = preparing
        ? roadSteps(s, go: {
            'profile': () => _go(const EditProfileScreen(tab: 'football')),
            'about': () => _go(const EditProfileScreen()),
            'test': () => _go(const FocusScreen()),
            'clip': () => openUpload(context),
            'skills': () => s.openTab(3),
            'week': () => _go(const MyPlanScreen()),
          })
        : const <RoadStep>[];

    return [
      _header(s, mood, line),
      // In pain: rest is the next step, not training (spec §7, health first).
      if (hurt) _restFirst() else nextCard,
      // Round 11: every section on the overview has a label, the same way
      // the Casual page does, so it reads: next, your four pages, your date,
      // your profile, your body.
      const BLab('Your training'),
      Column(children: [
        for (var r = 0; r < 4; r += 2)
          Padding(
            padding: EdgeInsets.only(top: r == 0 ? 0 : 10),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: tiles[r]),
                const SizedBox(width: 10),
                Expanded(child: tiles[r + 1]),
              ]),
            ),
          ),
      ]),
      // Trial-ready: the date, or a way to add one (spec §5).
      // Improve my game: a trial or match date is optional, and adding one
      // turns the plan towards it (goal_config.dart, _improve).
      if (goal == 'school' || cfg.id == 'improve') ...[
        const BLab('Working towards', list: true),
        Panel(flat: true, 
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: BRow(
            icon: 'flag',
            iconColor: Tk.gold,
            // Stage 7e: the days to go are in Pep's line above; here just
            // what and when (never the same countdown twice).
            title: countdown == null ? (cfg.id == 'improve' ? 'Add a trial or match date' : 'Add your trial date') : countdown.title,
            sub: countdown == null
                ? (cfg.id == 'improve' ? 'Optional. Pep aims your plan at it' : 'Pep plans your preparation around it')
                : '${DateFormat('EEE d MMM').format(countdown.date)} · Change',
            chevron: true,
            divider: false,
            onTap: () => showCountdownSheet(context).then((_) => _load()),
          ),
        ),
      ],
      // Pathway and Get discovered: profile preparation, kept apart from how
      // well you play.
      // Round 5: the section shows only while something is left to do, and
      // then only those steps. A finished profile needs no card here.
      if (preparing && steps.any((x) => !x.done)) ...[
        BLab('Profile preparation', link: _roadOpen ? 'Collapse' : 'Expand', onLink: () => setState(() => _roadOpen = !_roadOpen)),
        ScoutRoad(compact: !_roadOpen, go: {
          'profile': () => _go(const EditProfileScreen(tab: 'football')),
          'about': () => _go(const EditProfileScreen()),
          'test': () => _go(const FocusScreen()),
          'clip': () => openUpload(context),
          'skills': () => s.openTab(3),
          'week': () => _go(const MyPlanScreen()),
        }),
      ],
      const BLab('Your body', list: true),
      _healthRow(s),
      const InfoNote(InfoNote.pep),
    ];
  }

  // ───────────────────────────── Casual without a plan

  List<Widget> _casual(AppState s, PepMood mood, bool hurt) {
    final ready = s.videos.where((v) => v.status == 'READY').toList();
    final nums = progress?.numbers ?? const <NumberSeries>[];
    // Get discovered: Pep's feedback and timed tests are optional extras for
    // the profile, never steps it depends on (Stage 7).
    final discover = s.goalCfg?.id == 'discover';
    final rows = <(String, Color, String, String, VoidCallback)>[
      ('camera', Tk.pep, 'Get a video looked at', 'Pep watches it and gives you one thing to try', () => openUpload(context, review: true)),
      if (discover)
        ('clock', Tk.gold, 'Do a timed test', 'Optional. A measured result you can choose to show', () => _go(const FocusScreen()))
      else
        ('trophy', Tk.gold, 'Try a challenge', 'Something quick and fun with a ball', () => _go(const AllChallengesScreen())),
    ];
    // Round 5: Pep's two doors are always there, with the status dot (grey:
    // nothing yet, white: something, neon: new), so the page has the same
    // shape before and after Pep has seen anything.
    final tiles = <Widget Function(bool wide)>[
        (wide) => PepDoor(
              wide: wide,
              icon: 'pep',
              colour: VisualTile.feedback,
              eyebrow: ready.isEmpty ? 'From Pep' : (s.isNewReview(ready.first) ? 'Review ready' : 'Reviewed'),
              title: 'Feedback',
              sub: '',
              fresh: ready.isNotEmpty && s.isNewReview(ready.first),
              status: ready.isEmpty ? TileStatus.empty : (s.isNewReview(ready.first) ? TileStatus.fresh : TileStatus.some),
              onTap: () => _go(const ReviewsScreen()),
            ),
        (wide) => PepDoor(
              wide: wide,
              icon: 'chart',
              colour: VisualTile.progress,
              // Stage 7f: not "Results / Your results" (said twice).
              eyebrow: nums.isEmpty ? 'Nothing yet' : 'Latest',
              title: 'Progress',
              sub: '',
              status: nums.isEmpty ? TileStatus.empty : TileStatus.some,
              onTap: () => _go(const NumbersScreen()),
            ),
    ];
    return [
      _header(s, mood, discover ? 'Your profile is yours. I can add feedback and timed tests if you want them.' : "I'm here when you want me. No plan, no pressure."),
      if (hurt) _restFirst(),
      // Stage 7f: the plan offer first (owner), then what Pep gave you.
      BPepNote(
        mood: PepMood.asking,
        title: 'Want a training plan?',
        text: discover
            ? 'Short sessions around your own football, if you want them. Your profile never depends on a plan, and you can turn it off any time.'
            : "One short session a week, fitted around your games, to stay fit for them. You can turn it off any time.",
        chip: 'Turn on a plan',
        onTap: () => setPlan(context, on: true),
      ),

      // Round 5: three clear sections (what Pep gave you, what you can ask
      // for, your body), then the plan offer, instead of a mixed list.
      const BLab('From Pep'),
      TileGrid(tiles: tiles),
      const BLab('Ask Pep', list: true),
      Panel(flat: true,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Column(children: [
          for (final (k, (icon, colour, title, sub, go)) in rows.indexed)
            BRow(icon: icon, iconColor: colour, title: title, sub: sub, chevron: true, divider: k < rows.length - 1, onTap: go),
        ]),
      ),
      const BLab('Your body', list: true),
      _healthRow(s),
    ];
  }

  // ───────────────────────────── Explore

  List<Widget> _explore(AppState s, bool hurt) {
    final ready = s.videos.where((v) => v.status == 'READY').toList();
    return [
      const SizedBox(height: 8),
      const Center(child: PepFace(PepMood.asking, size: 96)),
      Column(children: [
        Text('PEP', style: TType.eyebrow.copyWith(color: Tk.pep)),
        const SizedBox(height: 6),
        Text("Hi, I'm Pep", textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 6),
        const Text(
          "Looking around is all you need. If you'd like, I can watch one video and tell you one thing that went well and one to try. No goal needed, and it stays private.",
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, height: 1.45, color: Tk.muted),
        ),
      ]),
      if (hurt) _restFirst(),
      // Pep's own button: his violet aura, not your main colour.
      Semantics(
        button: true,
        label: 'Ask Pep about a video',
        excludeSemantics: true,
        child: Pressable(
          onTap: () => openUpload(context, review: true),
          child: Container(
            height: Tk.btnMain,
            alignment: Alignment.center,
            decoration: BoxDecoration(gradient: Aura.pep.gradient, borderRadius: BorderRadius.circular(999)),
            child: const Text('Ask Pep about a video', style: TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
          ),
        ),
      ),
      if (ready.isNotEmpty)
        PepDoor(
          wide: true,
          icon: 'pep',
          colour: VisualTile.feedback,
          eyebrow: s.isNewReview(ready.first) ? 'Review ready' : 'Reviewed',
          title: 'Your video feedback',
          sub: '${ready.length} ${ready.length == 1 ? 'review' : 'reviews'} · ${ready.first.displayTitle}',
          fresh: s.isNewReview(ready.first),
          onTap: () => _go(const ReviewsScreen()),
        ),
      Center(child: TextButton(onPressed: () => _go(const EditProfileScreen()), child: const Text('Choose a goal'))),
      const Text('A goal gives you a plan, focus and progress. You can keep browsing without one.', textAlign: TextAlign.center, style: bNote),
    ];
  }
}

/// One measurement in a list: name, change, a small line of past results, the latest value.
class NumberRow extends StatelessWidget {
  const NumberRow({super.key, required this.n, this.divider = true, this.onTap});

  final NumberSeries n;
  final bool divider;
  final VoidCallback? onTap;

  // Round 10 (owner: "Progress is weird, I can't figure it out"): the same
  // row as every list. Colour icon for the area, what was measured, what
  // changed in plain words (green when it's better, with an arrow), and the
  // latest number on the right. The tiny two-point chart is gone: with no
  // axis it said nothing; the full chart is one tap away.
  @override
  Widget build(BuildContext context) {
    final two = n.results.length >= 2;
    final up = two && n.better;
    final change = !two ? 'Starting point · ${n.conditionsLabel}' : '${n.change} · ${n.conditionsLabel}';
    return Semantics(
      button: onTap != null,
      label: '${n.label}: ${n.show(n.latest)} ${n.unit}. $change',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(children: [
            IconTile(icon: _areaIcon(n.area), size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                const SizedBox(height: 2),
                Row(children: [
                  if (up) ...[const TIcon('up', size: 12, color: Tk.green), const SizedBox(width: 4)],
                  Flexible(child: Text(change, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: up ? Tk.green : Tk.muted))),
                ]),
              ]),
            ),
            const SizedBox(width: 12),
            Text.rich(TextSpan(children: [
              TextSpan(text: n.show(n.latest), style: TType.stat.copyWith(fontSize: 22, color: Tk.ink)),
              if (n.unit.isNotEmpty) TextSpan(text: ' ${n.unit}', style: const TextStyle(fontSize: 12, color: Tk.muted)),
            ])),
            if (onTap != null) ...[const SizedBox(width: 8), const TIcon('chevron', size: 12, color: Tk.faint)],
          ]),
        ),
      ),
    );
  }
}


/// Your numbers (canvas "Your numbers (see all)"): everything Pep has measured,
/// by area. Tap one to see every result.
class NumbersScreen extends StatefulWidget {
  const NumbersScreen({super.key});

  @override
  State<NumbersScreen> createState() => _NumbersScreenState();
}

class _NumbersScreenState extends State<NumbersScreen> {
  ProgressState? p;
  FocusState? focus;
  bool failed = false;

  /// The chart's date range (only offered once there's history to pick from).
  String range = 'All';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AppState>().api;
    try {
      final v = await api.progress();
      if (mounted) setState(() => p = v);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
    try {
      final f = await api.focus();
      if (mounted) setState(() => focus = f);
    } catch (_) {}
  }

  // Stage 7g (board "Pep v2 · Progress"): a development dashboard once there
  // is data, one clear action before that. Four states: nothing measured,
  // a first result (a starting point, never a change), a few results, and a
  // history (range picker, best). Tests and video measurements are kept
  // apart; showing up is its own card and never mixed with skill.
  @override
  Widget build(BuildContext context) {
    final v = p;
    void go(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (failed || v == null) {
      return BPage(eyebrow: 'Pep', title: 'Progress', children: [
        if (failed) StateView.error(onRetry: _load) else ...[const Skeleton(height: 320), const Skeleton(height: 140)],
      ]);
    }
    final n = v.numbers;
    final test = focus?.nextTest;
    if (n.isEmpty) {
      return BPage(eyebrow: 'Pep', title: 'Progress', children: [
        PhotoSessionCard(
          photo: Modules.photos['wall']!,
          height: 340,
          eyebrow: 'Your starting point',
          title: test?.name ?? 'Do a Pep test',
          line: 'A few minutes, just you and your phone',
          action: 'Do the test',
          onTap: test == null ? () => openUpload(context) : () => go(TestScreen(drill: test.drill, name: test.name)),
        ),
        PepLine('Or send me a match clip: I measure some skills from that too.', link: 'Send a clip', onLink: () => openUpload(context, review: true)),
      ]);
    }
    final lead = v.focusSeries.firstOrNull ?? ([...n]..sort((a, b) => b.results.length.compareTo(a.results.length))).first;
    final isFocus = v.focusSeries.contains(lead);
    final focusName = isFocus ? v.focus.where((f) => lead.skills.contains(f.id)).firstOrNull?.name : null;
    final rest = [for (final x in n) if (x != lead) x];
    final tests = [for (final x in rest) if (x.isTest) x];
    final videos = [for (final x in rest) if (!x.isTest) x];
    final span = lead.results.length < 2 ? 0 : lead.results.last.date.difference(lead.results.first.date).inDays;
    final ranged = lead.results.length >= 4 && span > 45;
    final since = !ranged || range == 'All' ? null : DateTime.now().subtract(Duration(days: range == '1M' ? 31 : 92));
    final fmt = DateFormat('d MMM');
    final a = context.accent;

    Widget grid(List<NumberSeries> xs) => LayoutBuilder(builder: (context, box) {
          final w = (box.maxWidth - 10) / 2;
          return Wrap(spacing: 10, runSpacing: 10, children: [
            for (final x in xs) SizedBox(width: w, child: ResultCard(n: x, onTap: () => go(NumberScreen(n: x)))),
          ]);
        });
    Widget head(String t, String note) => Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(t, style: TType.rowTitle.copyWith(fontSize: 19, color: Tk.ink))),
          Text(note, style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
        ]);

    final one = lead.results.length == 1;
    return BPage(
      eyebrow: 'Pep',
      title: 'Progress',
      children: [
        // The lead card: your focus (or your longest history), big.
        Pressable(
          onTap: () => go(NumberScreen(n: lead)),
          semanticLabel: '${lead.label}: open every result',
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Tk.rCard),
              gradient: RadialGradient(
                center: const Alignment(1.1, -1.1),
                radius: 1.4,
                colors: [Color.lerp(Tk.card, a.main, .14)!, Color.lerp(Tk.card, a.main, .04)!, Tk.card],
                stops: const [0, .45, 1],
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text((isFocus ? 'Your focus · ${focusName ?? lead.label}' : lead.label).toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.eyebrow.copyWith(color: a.main))),
                if (ranged) _Range(value: range, onChanged: (r) => setState(() => range = r)),
              ]),
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text(lead.show(lead.latest), style: TType.stat.copyWith(fontSize: 48, color: Tk.ink)),
                const SizedBox(width: 8),
                Flexible(child: Text(lead.unit.isEmpty ? lead.label.toLowerCase() : '${lead.unit} · ${lead.label.toLowerCase()}', style: const TextStyle(fontSize: 13, color: Tk.muted))),
              ]),
              const SizedBox(height: 6),
              Text(
                one
                    ? 'Your starting point · ${fmt.format(lead.results.first.date)} · ${lead.conditionsLabel.toLowerCase()}'
                    : '${changeWords(lead)} · ${lead.results.length} comparable results · ${lead.conditionsLabel.toLowerCase()}',
                style: const TextStyle(fontSize: 13, height: 1.4, color: Tk.inkSoft),
              ),
              if (lead.results.length >= 3) ...[
                const SizedBox(height: 4),
                Text('Best ${lead.show(lead.best)}${lead.unit.isEmpty ? '' : ' ${lead.unit}'} · ${fmt.format(lead.results.firstWhere((r) => r.value == lead.best).date)}', style: const TextStyle(fontSize: 13, color: Tk.inkSoft)),
              ],
              const SizedBox(height: 14),
              if (one)
                Text(lead.isTest ? 'Do the same test again to see how it changes.' : 'Send another match clip to see how it changes.', style: const TextStyle(fontSize: 13, color: Tk.muted))
              else ...[
                ResultsChart(n: lead, since: since),
                if (!lead.isTest) ...[
                  const SizedBox(height: 8),
                  const Text('Match clips differ, so read the trend, not one clip.', style: TextStyle(fontSize: 12, color: Tk.muted)),
                ],
              ],
            ]),
          ),
        ),
        if (tests.isNotEmpty) ...[head('Tests', 'Same drill, same set-up'), grid(tests)],
        if (videos.isNotEmpty) ...[head('From your videos', 'Conditions vary'), grid(videos)],
        // Showing up: how often you train, kept apart from skill.
        if (v.streakWeeks > 0 || v.weekPlanned > 0)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(Tk.rCard)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('Showing up', style: TType.rowTitle.copyWith(fontSize: 16, color: Tk.ink))),
                if (v.weekPlanned > 0) Text('This week ${v.weekDone} of ${v.weekPlanned}', style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
              ]),
              const SizedBox(height: 8),
              Text(v.streakWeeks == 1 ? '1 week in a row with a session' : '${v.streakWeeks} weeks in a row with a session', style: TType.stat.copyWith(fontSize: 22, color: Tk.ink)),
              const SizedBox(height: 6),
              const Text('How often you train, not how good you are.', style: TextStyle(fontSize: 12.5, color: Tk.muted)),
            ]),
          ),
        const InfoNote('Only numbers Pep measured. Nothing here is guessed.'),
      ],
    );
  }
}

/// 1M · 3M · All, for the chart (only with enough history).
class _Range extends StatelessWidget {
  const _Range({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: const Color(0xFF151515), borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final r in const ['1M', '3M', 'All'])
            Semantics(
              button: true,
              selected: r == value,
              label: r == '1M' ? 'Last month' : r == '3M' ? 'Last three months' : 'All results',
              excludeSemantics: true,
              child: Pressable(
                onTap: () => onChanged(r),
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.component),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(color: r == value ? const Color(0xFF2A2A2A) : null, borderRadius: BorderRadius.circular(999)),
                  child: Text(r, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: r == value ? Tk.ink : Tk.muted)),
                ),
              ),
            ),
        ]),
      );
}

/// One number (canvas "One number: 30 m sprint"): the latest value big, your
/// best, a chart of every result, every result with its date and where it
/// came from, and how it's measured.
class NumberScreen extends StatelessWidget {
  const NumberScreen({super.key, required this.n});

  final NumberSeries n;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final list = n.results.reversed.toList();
    return BPage(
      eyebrow: '${n.area} · ${n.conditionsLabel}',
      title: n.label,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(n.show(n.latest), style: TType.stat.copyWith(fontSize: 64, color: Tk.ink)),
          if (n.unit.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10, left: 4), child: Text(n.unit, style: const TextStyle(fontSize: 18, color: Tk.muted))),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                IconDetail('trophy', 'Your best ${n.show(n.best)}${n.unit.isEmpty ? '' : ' ${n.unit}'}', color: a.main),
                const SizedBox(height: 2),
                Text(n.results.length < 2 ? 'Baseline: your starting point' : '${n.change} than your first', style: TextStyle(fontSize: 12.5, color: n.results.length >= 2 && n.better ? Tk.green : Tk.muted)),
              ]),
            ),
          ),
        ]),
        const BLab('Over time'),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Stage 7g: the same chart as Progress, with its axes and dates.
            ResultsChart(n: n),
            const SizedBox(height: 10),
            Text(n.lower ? 'For a time, lower means quicker.' : 'Your own results only, in the order you did them.', style: bNote),
          ]),
        ),
        const BLab('Every result', list: true),
        Panel(
          flat: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            for (final r in list)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: null, // Round 6: no lines in lists
                child: Row(children: [
                  IconTile(icon: r.source == 'test' ? 'target' : 'clip', size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(DateFormat('d MMM').format(r.date), style: TType.rowTitle.copyWith(fontSize: 14.5, color: Tk.ink)),
                      Text(r.source == 'test' ? 'Pep test' : 'Video', style: bNote),
                    ]),
                  ),
                  Text(n.show(r.value), style: TType.stat.copyWith(fontSize: 20, color: r.value == n.best ? a.main : Tk.ink)),
                ]),
              ),
          ]),
        ),
        InfoNote([
          if (n.conditionsNote.isNotEmpty) '${n.conditionsNote}.' else '${n.conditionsLabel}.',
          'Only results taken this way are compared here; tests and match videos are kept apart.',
          if (n.results.length < 2) 'A trend needs at least two results.',
          'Video measurements can be off. Use them as a guide.',
        ].join(' ')),
      ],
    );
  }
}

/// Tap Pep and he bounces (canvas Pep tab: "Tap Pep").
class _TapPep extends StatefulWidget {
  const _TapPep({required this.mood});

  final PepMood mood;

  @override
  State<_TapPep> createState() => _TapPepState();
}

class _TapPepState extends State<_TapPep> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Tap Pep',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () {
            if (!Motion.reduced(context)) _c.forward(from: 0);
          },
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, child) {
              // pt-a: up and tilt left, tilt right, settle with a squash.
              final p = const Cubic(.3, 1.4, .5, 1).transform(_c.value);
              double k(List<double> v) {
                const at = [0.0, .25, .45, .65, .85, 1.0];
                for (var i = 0; i < at.length - 1; i++) {
                  if (p <= at[i + 1]) return v[i] + (v[i + 1] - v[i]) * ((p - at[i]) / (at[i + 1] - at[i]));
                }
                return v.last;
              }

              final y = k([0, -10, -4, -6, 0, 0]);
              final sc = k([1, 1.12, 1.08, 1.1, 1, 1]);
              final r = k([0, -8, 8, -5, 0, 0]) * math.pi / 180;
              return Transform(
                alignment: const Alignment(0, .8),
                transform: Matrix4.translationValues(0, y, 0)
                  ..multiply(Matrix4.rotationZ(r))
                  ..multiply(Matrix4.diagonal3Values(sc, sc, 1)),
                child: child,
              );
            },
            child: PepFace(widget.mood, size: 58),
          ),
        ),
      );
}

class FilmTip extends StatelessWidget {
  const FilmTip(this.icon, this.title, this.sub);

  final String icon;
  final String title;
  final String sub;

  @override
  Widget build(BuildContext context) => Row(children: [
        IconTile(icon: icon, size: 34),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TType.rowTitle.copyWith(fontSize: 14.5, color: Tk.ink)),
            Text(sub, style: bNote),
          ]),
        ),
      ]);
}

String _day(DateTime d) => const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][d.weekday - 1];

/// Pep › Focus and tests: what we're working on, and how we check it.
class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key});

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  FocusState? f;
  ProgressState? p;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AppState>().api;
    try {
      final v = await api.focus();
      if (mounted) setState(() => f = v);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
    // The progress preview is a bonus: without it the page still works.
    try {
      final pr = await api.progress();
      if (mounted) setState(() => p = pr);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final v = f;
    final s = context.watch<AppState>();
    if (failed || v == null) {
      return BPage(eyebrow: 'Pep', title: 'My focus', children: [
        if (failed) StateView.error(onRetry: _load) else ...[const Skeleton(height: 360), const Skeleton(height: 120)],
      ]);
    }
    void go(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    final first = v.focus.firstOrNull;
    if (first == null) {
      return BPage(eyebrow: 'Pep', title: 'My focus', children: [
        PepLine("I'll pick a skill once you've told me your position or sent me a clip.", link: 'Send a clip', onLink: () => openUpload(context, review: true)),
      ]);
    }
    // Stage 7g (board "Pep v2 · My focus"): one photo card, one note from
    // Pep, one thing to do. The test and the skill's details are secondary.
    // What Pep saw vs. a starting point is always said plainly: a focus
    // picked from your position never claims Pep noticed a weakness.
    final seen = first.reason == 'review' || first.reason == 'video';
    final pos = s.me?.profile.positions.firstOrNull;
    final latestReview = s.videos.where((x) => x.status == 'READY').firstOrNull;
    final why = first.why ?? '';
    final (note, link, onLink) = switch (first.reason) {
      'review' => ("Your latest review said to work on this. $why", 'See the review', latestReview == null ? null : () => go(VideoScreen(videoId: latestReview.id))),
      'video' => ("I've measured it in your videos${first.average != null ? ': ${first.average!.toLowerCase()}' : ''}. $why", null, null),
      'position' => (
          "${pos == null ? 'A key skill for your position' : 'A key skill for a ${PitchPicker.nameOf(pos).toLowerCase()}'}. ${s.videos.isEmpty ? "I haven't seen you play yet, so this is a starting point. Send me a match clip and I'll check it." : why}",
          s.videos.isEmpty ? 'Send a clip' : null,
          s.videos.isEmpty ? () => openUpload(context, review: true) : null,
        ),
      _ => ("A good first skill for anyone. $why", 'Send a clip', () => openUpload(context, review: true)),
    };
    // The results that measure this skill (same conditions only).
    final series = p?.focusSeries.where((n) => n.skills.contains(first.id)).firstOrNull;
    // The next Pep session that trains it (normal sessions train the focus).
    final w = s.week;
    final next = planIsOn(s) && w != null
        ? [
            for (final d in w.days)
              if (!d.date.isBefore(w.today))
                for (final i in d.items)
                  if (i.kind == 'pep' && i.mode == 'normal' && i.status == 'planned') (d, i),
          ].firstOrNull
        : null;
    return BPage(
      eyebrow: 'Pep',
      title: 'My focus',
      children: [
        _FocusHero(item: first, chip: seen ? 'Seen in your videos' : (first.reason == 'position' && pos != null ? 'Starter focus · for your position' : 'Starter focus'), seen: seen, series: series),
        PepLine(note.trim(), link: onLink == null ? null : link, onLink: onLink),
        // The one thing to do: the session that trains it, as a photo card.
        if (next != null)
          DayItemCard(day: next.$1, item: next.$2, big: true, onOpen: () => go(SessionScreen(sessionKey: next.$2.id)))
        else
          PhotoSessionCard(
            photo: Modules.photos['match']!,
            eyebrow: seen ? 'Keep Pep up to date' : 'Let Pep see it',
            title: 'Film a match clip',
            line: 'Pep checks ${first.name.toLowerCase()} in it',
            action: 'Send a clip',
            actionIcon: 'plus',
            onTap: () => openUpload(context, review: true),
          ),
        if (v.nextTest != null)
          Align(
            alignment: Alignment.centerLeft,
            child: PepChip('Optional test · ${v.nextTest!.name}', icon: 'target', onTap: () => go(TestScreen(drill: v.nextTest!.drill, name: v.nextTest!.name))),
          ),
        PepMore(
          title: 'About this skill',
          sub: 'What it is, and how Pep measures it',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (first.what != null) Text(first.what!, style: const TextStyle(fontSize: 14.5, height: 1.5, color: Tk.inkSoft)),
            const SizedBox(height: 10),
            Text(
              first.state == 'measured' ? 'Pep measures it in your videos (${first.group.toLowerCase()}), and compares you only with your own earlier results.' : "Pep hasn't measured it yet. Send a match clip and he will.",
              style: const TextStyle(fontSize: 13.5, height: 1.5, color: Tk.muted),
            ),
            if (series != null) ...[
              const SizedBox(height: 10),
              Pressable(
                onTap: () => go(const NumbersScreen()),
                semanticLabel: 'See it in Progress',
                child: Text('See it in Progress', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: context.accent.main)),
              ),
            ],
          ]),
        ),
      ],
    );
  }
}

/// The focus skill on a photo (Round 7; Stage 7f: just a quiet label and
/// the name at the bottom, nothing else on the picture).
class _FocusHero extends StatelessWidget {
  const _FocusHero({required this.item, this.chip, this.seen = false, this.series});

  final AreaLine item;

  /// Stage 7g: what this focus is based on ("Seen in your videos", "Starter
  /// focus"), so a starting point is never mistaken for something Pep saw.
  final String? chip;
  final bool seen;

  /// The results that measure it: a small preview inside the photo, only
  /// when there are real results.
  final NumberSeries? series;

  @override
  Widget build(BuildContext context) {
    final n = series;
    return Semantics(
      container: true,
      label: '${chip ?? ''}. ${item.group}: ${item.name}${n == null ? '' : '. Latest ${n.show(n.latest)} ${n.unit}, ${n.conditionsLabel}'}',
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Tk.rCard),
        child: SizedBox(
          height: n == null ? 340 : 380,
          child: Stack(fit: StackFit.expand, children: [
            Parallax(child: Image.asset(Modules.photoFor(item.name), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Tk.card))),
            const DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [.25, .55, 1], colors: [Color(0x14000000), Color(0x59000000), Color(0xEB000000)])),
            ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 18,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (chip != null) ...[photoChip(context, chip!, lime: seen), const SizedBox(height: 10)],
                Text(item.group.toUpperCase(), style: TType.eyebrow.copyWith(color: Colors.white70)),
                const SizedBox(height: 4),
                Text(item.name, style: TType.cardTitle.copyWith(fontSize: 26, height: 1.08, color: Colors.white)),
                if (n != null) ...[
                  const SizedBox(height: 12),
                  Container(height: 1, color: const Color(0x2EFFFFFF)),
                  const SizedBox(height: 12),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(n.show(n.latest), style: TType.stat.copyWith(fontSize: 28, color: Colors.white)),
                        const SizedBox(height: 2),
                        Text('${n.unit.isEmpty ? n.label.toLowerCase() : n.unit} · ${n.conditionsLabel.toLowerCase()}', style: const TextStyle(fontSize: 12, color: Color(0xCCFFFFFF))),
                      ]),
                    ),
                    SizedBox(width: 96, child: MiniSpark([for (final r in n.results) r.value], height: 34)),
                  ]),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// How far along a skill is, quietly (Stage 7f, replacing the pill with
/// bars on the photo): a small coloured dot and the words in caps, like an
/// eyebrow. "JUST STARTED", "GROWING", "STEADY".
class FocusProgress extends StatelessWidget {
  const FocusProgress(this.a, {super.key});

  final AreaLine a;

  @override
  Widget build(BuildContext context) {
    final c = switch (a.trend) { 'growing' => context.accent.main, 'dipping' => Tk.gold, _ => const Color(0xFFD9DDD2) };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
      const SizedBox(width: 8),
      Text(a.trendWords.toUpperCase(), style: TType.eyebrow.copyWith(color: Colors.white.withValues(alpha: .85))),
    ]);
  }
}

String _areaIcon(String group) => switch (group.toLowerCase()) {
      'reading the game' => 'vision',
      'body' => 'pace',
      'attitude' => 'heart',
      _ => 'ball',
    };

/// How fast an area is growing, as three little bars (canvas: Focus and tests).
class TrendPill extends StatelessWidget {
  const TrendPill(this.a, {super.key});

  final AreaLine a;

  @override
  Widget build(BuildContext context) {
    final c = context.accent;
    // Your own trend only (D3): no band feeds this.
    final bars = switch (a.trend) { 'growing' => 3, 'steady' => 2, _ => 1 };
    final growing = a.trend == 'growing';
    final fg = growing ? c.main : (a.trend == 'dipping' ? Tk.gold : Tk.stone);
    final bg = growing ? c.tile : (a.trend == 'dipping' ? Tk.goldTile : Tk.stoneTile);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final (i, h) in [6.0, 9.0, 12.0].indexed) ...[
          if (i > 0) const SizedBox(width: 2),
          Container(width: 4, height: h, decoration: BoxDecoration(color: i < bars ? fg : Tk.lineStrong, borderRadius: BorderRadius.circular(3))),
        ],
        const SizedBox(width: 6),
        Text(a.trendWords, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg)),
      ]),
    );
  }
}

/// How a test works: what you need, the steps, then film it.
class TestScreen extends StatelessWidget {
  const TestScreen({super.key, required this.drill, required this.name});

  final String drill;
  final String name;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final d = context.read<AppState>().meta?.drills[drill];
    final cones = d?.cones.length ?? 0;
    final needs = [
      if (cones > 0) ('cone', '$cones cones or markers'),
      ('camera', 'Your phone'),
      ('users', 'A friend to film, or a phone stand'),
    ];
    final steps = [
      ('Warm up for 5 minutes', 'Jog, skips, a few short sprints at half speed.'),
      (d?.label ?? name, d?.how ?? 'Follow the steps on the upload screen.'),
      ('Film it', d?.needsCalibration ?? false ? 'Phone side-on, and mark the cones when you upload.' : 'Phone on its side, all of you in shot.'),
    ];
    return BPage(
      eyebrow: 'Test',
      title: name,
      sub: 'About 20 minutes. Do it the same way every time.',
      bottom: BCta('Film the test', icon: 'camera', onTap: () => openUpload(context, drill: drill, title: name)),
      children: [
        const BLab('You need', list: true),
        // What you need, as icon rows (never pills).
        Panel(flat: true, 
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            for (final (k, (icon, label)) in needs.indexed) BRow(icon: icon, title: label, divider: k < needs.length - 1),
          ]),
        ),
        const BLab('How it works', list: true),
        Panel(
          flat: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(children: [
            for (final (i, (title, how)) in steps.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: null, // Round 6: no lines in lists
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: GlassCircle.decoration,
                    child: Text('${i + 1}', style: TType.rowTitle.copyWith(fontSize: 13, color: a.main)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                      const SizedBox(height: 2),
                      Text(how, style: bNote.copyWith(fontSize: 12.5)),
                    ]),
                  ),
                ]),
              ),
          ]),
        ),
        const BPepNote(mood: PepMood.counting, text: 'I time you from the video. Your result goes into Progress, and onto your skills in Me.'),
        const SafetyNote("Stop if anything hurts. Skip the test if you're sick or injured."),
      ],
    );
  }
}

/// The next Pep test (canvas: "Next Pep test", like the big challenge card):
/// a blue aura card (tests are blue) with Pep's eye, the day and how long it
/// takes, and a frosted arrow. No box inside the card.
class NextTestCard extends StatelessWidget {
  const NextTestCard({super.key, required this.test, required this.onTap});

  final ({String drill, String name, DateTime? date, String? purpose}) test;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = test.date;
    final when = d == null ? 'Due now' : _when(d);
    return AuraCard(
      aura: Aura.blue,
      big: true,
      icon: 'target',
      image: Modules.photos['training'],
      label: 'Next Pep test',
      title: test.name,
      details: [('calendar', when), ('clock', '20 min')],
      // Same as the challenge cards: a short line, then a full-width frosted button.
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Why this test (UX spec v1.1 §7): it measures a focus, or it's a baseline.
        Text(test.purpose ?? 'Done the same way each time, so you can see real change.', style: const TextStyle(fontSize: 14, height: 1.45)),
        const SizedBox(height: 14),
        Pressable(
          onTap: onTap,
          semanticLabel: 'Start the test',
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(999)),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              TIcon('play', size: 16, color: Colors.white),
              SizedBox(width: 8),
              // Flexible: with very large text the words shrink to fit
              // instead of spilling past the button.
              Flexible(child: Text('Start the test', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white))),
            ]),
          ),
        ),
      ]),
      onTap: onTap,
    );
  }

  static String _when(DateTime d) {
    final today = DateUtils.dateOnly(DateTime.now());
    final days = DateUtils.dateOnly(d).difference(today).inDays;
    final name = _day(d);
    if (days <= 0) return 'Today';
    if (days == 1) return 'Tomorrow';
    return '$name, in $days days';
  }
}
