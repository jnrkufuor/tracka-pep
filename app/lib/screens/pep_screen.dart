import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import '../widgets/scout_road.dart';
import '../widgets/skill_areas_view.dart' show AreasScreen, PositionsScreen, SkillScreen;
import 'home_screen.dart' show TodayHero, openUpload;
import 'profile_screen.dart' show EditProfileScreen;
import 'review_screens.dart';
import 'training_screens.dart';

/// The Pep tab (canvas: Pep tab, Focus and tests, How a test works).
///
/// Pep talks to you about your week and your growth: a greeting that knows
/// your next match, shortcuts (reviews, tips, schedule, sessions, focus,
/// health), what's growing, today's training, and what's new from Pep.
/// Ratings are bands and trends, never a 0-100 score (DESIGN.md). Purple is
/// Pep's colour; your main colour is you.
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
  List<ReviewTip>? tips;
  ProgressState? progress;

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
      final t = await api.tips();
      if (mounted) setState(() => tips = t);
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

  void _go(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  void _test() {
    final t = focus?.nextTest;
    _go(t == null ? const FocusScreen() : TestScreen(drill: t.drill, name: t.name));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final f = focus;
    final ready = s.videos.where((v) => v.status == 'READY').toList();
    final newest = ready.firstOrNull;
    final name = s.me?.profile.firstName ?? '';
    final tested = f?.bests.isNotEmpty ?? false;
    // Day one (canvas "Pep tab on day one"): a starter week, no tips yet.
    final dayOne = ready.isEmpty && !tested;
    final mood = switch (s.health?.status) {
      'pain' || 'injured' => PepMood.concerned,
      'sore' => PepMood.calm,
      _ => dayOne || newest != null ? PepMood.excited : pepIdleMood(),
    };
    // Goal "just looking around" (canvas: Pep tab without a goal): Pep offers
    // to guide you instead of showing a plan you didn't ask for.
    final looking = s.me?.profile.goal == 'looking';
    final children = looking ? _locked() : (dayOne ? _dayOne(s, name, mood) : _main(s, f, name, mood, ready, newest));
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await s.refresh();
            await _load();
          },
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: [
            for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(height: 18), FadeInUp(index: i, child: c)],
          ]),
        ),
      ),
    );
  }

  List<Widget> _locked() {
    Widget perk(String icon, String t) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(children: [
            IconTile(icon: icon, size: 40),
            const SizedBox(width: 14),
            Expanded(child: Text(t, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink))),
          ]),
        );
    return [
      const SizedBox(height: 12),
      const Center(child: PepFace(PepMood.asking, size: 96)),
      Column(children: [
        Text('PEP', style: TType.eyebrow.copyWith(color: Tk.pep)),
        const SizedBox(height: 6),
        Text('Want me to guide you?', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 6),
        const Text("I'm an AI guide for players who have a goal. Pick one and here's what you get.", textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, height: 1.45, color: Tk.muted)),
      ]),
      Column(children: [
        perk('calendar', 'A week built around your life'),
        perk('vision', "Pep's read on every video you film"),
        perk('clock', 'Timed tests and PBs'),
        perk('chart', "A profile that shows how you're growing"),
      ]),
      // Pep's own button: his violet aura, not your main colour.
      Semantics(
        button: true,
        label: 'Pick a goal',
        excludeSemantics: true,
        child: Pressable(
          onTap: () => _go(const EditProfileScreen()),
          child: Container(
            height: Tk.btnMain,
            alignment: Alignment.center,
            decoration: BoxDecoration(gradient: Aura.pep.gradient, borderRadius: BorderRadius.circular(999)),
            child: const Text('Pick a goal', style: TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
          ),
        ),
      ),
      const Text('You can keep watching and doing challenges without one.', textAlign: TextAlign.center, style: bNote),
    ];
  }

  /// Keep working on: the key skills for your position that Pep hasn't seen
  /// yet, or that aren't strong yet, each with what to do next.
  List<Widget> _keepDoing(AppState s) {
    final areas = s.coach?.skillAreas;
    final key = [
      for (final g in areas?.groups ?? const <SkillGroup>[])
        for (final i in g.items)
          if (i.key && (!i.measured || !const ['strong', 'standout'].contains(i.band))) i,
    ].take(3).toList();
    if (key.isEmpty) return const [];
    return [
      const BLab('Keep working on'),
      Panel(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (final (k, i) in key.indexed) ...[
            if (k > 0) const Padding(padding: EdgeInsets.only(left: 38), child: Divider(height: 1)),
            Pressable(
              onTap: () => _go(SkillScreen(item: i, group: '', comparedWith: areas!.comparedWith)),
              semanticLabel: i.name,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
                child: Row(children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: context.accent.main, shape: BoxShape.circle)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(i.name, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                      Text(
                        i.measured ? 'Keep training it. Film it again in a week.' : (i.howToMeasure ?? 'Film a match so Pep can see it.'),
                        style: bNote,
                      ),
                    ]),
                  ),
                  const TIcon('chevron', size: 12, color: Tk.muted),
                ]),
              ),
            ),
          ],
        ]),
      ),
    ];
  }

  List<Widget> _dayOne(AppState s, String name, PepMood mood) {
    final w = s.week;
    final pos = s.me?.profile.positions.firstOrNull;
    final items = <(WeekDay, WeekItem)>[
      for (final d in w?.days ?? const <WeekDay>[])
        for (final i in d.items)
          if ((i.kind == 'pep' && i.mode != 'rest') || i.kind == 'test' || i.kind == 'match') (d, i),
    ];
    return [
      Row(children: [
        PepFace(mood, size: 52),
        const SizedBox(width: 14),
        Expanded(child: BHead(eyebrow: 'Pep', eyebrowColor: Tk.pep, title: name.isEmpty ? 'Hi.' : 'Hi $name.', size: 28, sub: 'Your first week is ready.')),
      ]),
      BPepNote(
        mood: PepMood.reading,
        title: 'Your starter week',
        // Say what to do, step by step (feedback: guide, don't describe).
        text: "I've set this week up for a ${pos ?? 'player'} like you. Follow it day by day: start with the first test, then the sessions. "
            "After your test and one video, I'll change it to fit you.",
        chip: 'See the week',
        onTap: () => _go(const WeekScreen()),
      ),
      // Guide (feedback): the academy pathway (profile preparation), every step, and the key
      // skills to keep working on.
      BLab('Your academy pathway', link: 'By position', onLink: () => _go(const PositionsScreen())),
      ScoutRoad(go: {
        'profile': () => _go(const EditProfileScreen()),
        'test': _test,
        'clip': () => openUpload(context),
        'skills': () => _go(const AreasScreen()),
        'week': () => _go(const WeekScreen()),
      }),
      ..._keepDoing(s),
      BLab('Your first week', link: 'Edit week', onLink: () => _go(const WeekScreen())),
      if (items.isNotEmpty)
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(children: [
            for (final (k, (d, i)) in items.indexed)
              BRow(
                icon: switch (i.kind) { 'test' => 'target', 'match' => 'calendar', _ => 'cone' },
                title: i.title,
                sub: [d.weekday.substring(0, 3), if (i.time != null) i.time!, if (i.durationMin != null) '${i.durationMin} min'].join(' · '),
                trailing: i.kind == 'test' && k == items.indexWhere((x) => x.$2.kind == 'test')
                    ? BChip('First', color: context.accent.on, background: context.accent.main, caps: true)
                    : null,
                divider: k < items.length - 1,
                onTap: i.isPep ? () => _go(SessionScreen(sessionKey: i.id)) : (i.kind == 'test' ? _test : null),
              ),
          ]),
        ),
      BCta('Start your first test', onTap: _test),
      const BLab('No tips yet'),
      const BDashed(
        padding: EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text("I learn from your videos. Film one like this and I'll show you one thing you do well and one to work on.",
              style: TextStyle(fontSize: 13, height: 1.45, color: Tk.muted)),
          SizedBox(height: 14),
          _FilmTip('camera', 'Film from the side', 'Halfway line or touchline, phone sideways'),
          SizedBox(height: 14),
          _FilmTip('you', 'Keep your whole body in frame', 'Head to boots, the whole video'),
          SizedBox(height: 14),
          _FilmTip('clock', '20 to 60 seconds', 'One drill or one passage of play'),
        ]),
      ),
    ];
  }

  List<Widget> _main(AppState s, FocusState? f, String name, PepMood mood, List<Video> ready, Video? newest) {
    // Canvas "1. Pep tab": Pep and his greeting, six shortcut pills with
    // coloured icons (a dot when something's new), today's training, health,
    // new from Pep, how you play, your numbers.
    final shortcuts = <(String, Color, String, bool, VoidCallback)>[
      ('eye2', Tk.pep, 'Reviews', ready.isNotEmpty, () => _go(const ReviewsScreen())),
      ('burst', Tk.gold, 'Tips', (tips?.isNotEmpty ?? false), () => _go(const TipsScreen())),
      ('calendar', Tk.ink, 'Schedule', false, () => _go(const WeekScreen())),
      ('play', context.accent.main, 'Sessions', false, () => _go(const SessionsScreen())),
      ('target', Tk.blue, 'Focus', false, () => _go(const FocusScreen())),
      ('heart', Tk.red, 'Health', false, () => _go(const HealthScreen())),
    ];
    final nums = progress?.numbers ?? const <NumberSeries>[];
    final areas = f?.focus ?? const <AreaLine>[];
    return [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _TapPep(mood: mood),
        const SizedBox(width: 14),
        Expanded(
          child: EnterFade(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_greeting(name), style: const TextStyle(fontFamily: TType.display, fontSize: 22, fontWeight: FontWeight.w600, height: 1.1, color: Tk.ink)),
              const SizedBox(height: 4),
              Text(PepScreen.weekLine(s.week), style: const TextStyle(fontSize: 14, height: 1.4, color: Tk.muted)),
            ]),
          ),
        ),
      ]),
      // Six shortcuts in two rows, close together. Something new shows as a
      // small lime dot floating on the pill's corner, like a badge.
      Column(children: [
      for (var r = 0; r < shortcuts.length; r += 3)
        Padding(
          padding: EdgeInsets.only(top: r == 0 ? 0 : 8),
          child: Row(children: [
            for (var i = r; i < r + 3 && i < shortcuts.length; i++) ...[
              if (i > r) const SizedBox(width: 8),
              Expanded(
                child: Stack(clipBehavior: Clip.none, children: [
                  Pressable(
                    onTap: shortcuts[i].$5,
                    semanticLabel: shortcuts[i].$4 ? '${shortcuts[i].$3}, something new' : shortcuts[i].$3,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(999)),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        TIcon(shortcuts[i].$1, size: 15, color: shortcuts[i].$2),
                        const SizedBox(width: 6),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(shortcuts[i].$3, maxLines: 1, style: TType.rowTitle.copyWith(fontSize: 13.5, color: Tk.ink)),
                          ),
                        ),
                      ]),
                    ),
                  ),
                  if (shortcuts[i].$4)
                    Positioned(
                      right: 4,
                      top: -4,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(color: context.accent.main, shape: BoxShape.circle, border: Border.all(color: Tk.bg, width: 3)),
                      ),
                    ),
                ]),
              ),
            ],
          ]),
        ),
      ]),
      if (s.week != null) ...[const BLab('Today'), TodayHero(week: s.week!)],
      // Guide (feedback): the academy pathway (profile preparation), every step, and the key
      // skills to keep working on.
      BLab('Your academy pathway', link: 'By position', onLink: () => _go(const PositionsScreen())),
      ScoutRoad(go: {
        'profile': () => _go(const EditProfileScreen()),
        'test': _test,
        'clip': () => openUpload(context),
        'skills': () => _go(const AreasScreen()),
        'week': () => _go(const WeekScreen()),
      }),
      ..._keepDoing(s),
      Pressable(
        onTap: () => showHealthSheet(context),
        child: const SafetyNote('In pain or hurt? Rest, and see a doctor or physio. I can give you an easier plan.', icon: 'shield'),
      ),
      if (newest != null || f?.nextTest != null) ...[
        const BLab('New from Pep'),
        if (newest != null)
          AuraCard(
            aura: Aura.pep,
            image: newest.thumbnailUrl ?? Modules.photos['match'],
            label: 'Review ready',
            title: newest.displayTitle,
            details: [if (newest.reviewNote != null) ('check', newest.reviewNote!)],
            onTap: () => _go(const ReviewsScreen()),
          ),
        if (f?.nextTest != null)
          AuraCard(
            aura: Aura.blue,
            image: Modules.photos['training'],
            label: 'Next Pep test',
            title: f!.nextTest!.name,
            details: [('calendar', f.nextTest!.date == null ? 'Due now' : _day(f.nextTest!.date!))],
            onTap: _test,
          ),
      ],
      if (areas.isNotEmpty) ...[
        BLab('How you play', link: 'See all', onLink: () => _go(const FocusScreen())),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(children: [for (final x in areas) _HowRow(x)]),
        ),
      ],
      if (nums.isNotEmpty) ...[
        BLab('Your numbers', link: 'See all', onLink: () => _go(const NumbersScreen())),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            for (final (i, n) in nums.take(3).indexed) NumberRow(n: n, divider: i < nums.take(3).length - 1, onTap: () => _go(NumberScreen(n: n))),
          ]),
        ),
      ],
      const InfoNote(InfoNote.pep),
    ];
  }
}

/// "How you play" (canvas Pep tab): an area, four little bars and one word.
class _HowRow extends StatelessWidget {
  const _HowRow(this.a);

  final AreaLine a;

  @override
  Widget build(BuildContext context) {
    final acc = context.accent;
    final (n, word, colour) = switch (a.band) {
      'well_above' || 'standout' || 'strong' => (3, 'Strong', acc.main),
      'above' => (2, 'Getting there', Tk.muted),
      'average' => (2, 'Getting there', Tk.muted),
      _ => (1, 'Work on', Tk.gold),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Expanded(child: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink))),
        for (var i = 0; i < 4; i++)
          Container(width: 14, height: 5, margin: const EdgeInsets.only(left: 4), decoration: BoxDecoration(color: i < n ? (n == 1 ? Tk.gold : acc.main) : const Color(0xFF2A2A2A), borderRadius: BorderRadius.circular(9))),
        SizedBox(width: 96, child: Text(word, textAlign: TextAlign.right, style: TextStyle(fontFamily: TType.display, fontSize: 13.5, fontWeight: FontWeight.w600, color: colour))),
      ]),
    );
  }
}

/// One measurement in a list: name, change, a small line of past results, the latest value.
class NumberRow extends StatelessWidget {
  const NumberRow({super.key, required this.n, this.divider = true, this.onTap});

  final NumberSeries n;
  final bool divider;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: divider ? const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.line))) : null,
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                const SizedBox(height: 2),
                Text(n.change, style: TextStyle(fontSize: 12.5, color: n.better ? Tk.green : Tk.muted)),
              ]),
            ),
            SizedBox(width: 64, height: 26, child: CustomPaint(painter: _Spark([for (final r in n.results) r.value], colour: context.accent.main, invert: n.lower))),
            const SizedBox(width: 14),
            Text.rich(TextSpan(children: [
              TextSpan(text: n.show(n.latest), style: TType.stat.copyWith(fontSize: 22, color: Tk.ink)),
              if (n.unit.isNotEmpty) TextSpan(text: ' ${n.unit}', style: const TextStyle(fontSize: 12, color: Tk.muted)),
            ])),
          ]),
        ),
      );
}

/// A small line of results (higher is better; times are drawn upside down so
/// "up" still means better).
class _Spark extends CustomPainter {
  _Spark(this.values, {required this.colour, this.invert = false, this.dots = false});

  final List<double> values;
  final Color colour;
  final bool invert;
  final bool dots;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final lo = values.reduce(math.min), hi = values.reduce(math.max);
    final span = hi - lo == 0 ? 1 : hi - lo;
    Offset at(int i) {
      final x = values.length == 1 ? size.width : size.width * i / (values.length - 1);
      var t = (values[i] - lo) / span;
      if (invert) t = 1 - t;
      return Offset(x, size.height - 3 - t * (size.height - 6));
    }

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(path, Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = dots ? 2.5 : 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
    if (dots) {
      for (var i = 0; i < values.length; i++) {
        canvas.drawCircle(at(i), 4, Paint()..color = colour);
      }
    }
  }

  @override
  bool shouldRepaint(_Spark old) => old.values != values;
}

/// Your numbers (canvas "Your numbers (see all)"): everything Pep has measured,
/// by area. Tap one to see every result.
class NumbersScreen extends StatefulWidget {
  const NumbersScreen({super.key});

  @override
  State<NumbersScreen> createState() => _NumbersScreenState();
}

class _NumbersScreenState extends State<NumbersScreen> {
  List<NumberSeries>? nums;
  String area = 'All';

  @override
  void initState() {
    super.initState();
    context.read<AppState>().api.progress().then((p) {
      if (mounted) setState(() => nums = p.numbers);
    }).catchError((_) {
      if (mounted) setState(() => nums = const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final n = nums;
    final areas = {for (final x in n ?? const <NumberSeries>[]) x.area};
    return BPage(
      eyebrow: 'Pep',
      title: 'Your numbers',
      sub: 'Every number Pep has measured from your videos and tests, so you can see how you are getting better. Tap one to see every result.',
      children: [
        if (n == null)
          const Skeleton(height: 200)
        else if (n.isEmpty)
          const EmptyNote('No numbers yet.')
        else ...[
          SingleChips<String>(options: {'All': 'All', for (final a in areas) a: a}, value: area, onChanged: (v) => setState(() => area = v)),
          for (final a in areas)
            if (area == 'All' || area == a) ...[
              BLab(a),
              Panel(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(children: [
                  for (final (i, x) in n.where((x) => x.area == a).indexed)
                    NumberRow(
                      n: x,
                      divider: i < n.where((x) => x.area == a).length - 1,
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => NumberScreen(n: x))),
                    ),
                ]),
              ),
            ],
          const InfoNote('Only numbers Pep measured from your videos. Nothing here is guessed.'),
        ],
      ],
    );
  }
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
      eyebrow: n.area,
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
                Text(n.results.length < 2 ? 'Your first result' : '${n.change} than your first', style: TextStyle(fontSize: 12.5, color: n.better ? Tk.green : Tk.muted)),
              ]),
            ),
          ),
        ]),
        const BLab('Over time'),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(height: 150, child: CustomPaint(size: Size.infinite, painter: _Spark([for (final r in n.results) r.value], colour: a.main, invert: n.lower, dots: true))),
            const SizedBox(height: 10),
            Text(n.lower ? 'Lower is better, so the line goes up as you get quicker.' : 'Higher is better.', style: bNote),
          ]),
        ),
        const BLab('Every result'),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            for (final (i, r) in list.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: i == list.length - 1 ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.line))),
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
        InfoNote(n.unit == 's'
            ? 'Pep timed this from your video, the same way every time. Results from tests and videos count the same.'
            : 'Pep counted this from your video. Results from tests and videos count the same.'),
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

class _FilmTip extends StatelessWidget {
  const _FilmTip(this.icon, this.title, this.sub);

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
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await context.read<AppState>().api.focus();
      if (mounted) setState(() => f = v);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = f;
    if (failed || v == null) {
      return BPage(eyebrow: 'Pep', title: 'Focus and tests', children: [
        if (failed) StateView.error(onRetry: _load) else ...[const Skeleton(height: 180), const Skeleton(height: 140)],
      ]);
    }
    return BPage(
      eyebrow: 'Pep',
      title: 'Focus and tests',
      sub: "The skills we're working on right now, picked from your goal and your videos, and the tests that show if they're getting better.",
      children: [
        const BLab('Working on now'),
        if (v.focus.isEmpty)
          const EmptyNote('Nothing to show yet.')
        else
          // Canvas "9. Focus and tests": one compact card per skill: name and
          // trend bars, how it's going, what the skill is, and where Pep checks it.
          for (final x in v.focus)
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  IconTile(icon: _areaIcon(x.group), size: 36),
                  const SizedBox(width: 12),
                  Expanded(child: Text(x.name, style: TType.rowTitle.copyWith(fontSize: 16, color: Tk.ink))),
                ]),
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerLeft, child: TrendPill(x)),
                if (x.what != null) ...[
                  const SizedBox(height: 10),
                  Text(x.what!, style: const TextStyle(fontSize: 14, height: 1.45, color: Tk.inkSoft)),
                ],
                const SizedBox(height: 8),
                Text('${x.group} · I check this in your videos.', style: bNote),
              ]),
            ),
        const BPepNote(mood: PepMood.reading, text: 'I pick these from your goal and your videos. When one is going well, we move on to the next.'),
        if (v.nextTest != null) ...[
          const BLab('Next test'),
          NextTestCard(
            test: v.nextTest!,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TestScreen(drill: v.nextTest!.drill, name: v.nextTest!.name))),
          ),
        ],
        const BLab('Your best so far'),
        if (v.bests.isEmpty)
          const EmptyNote('No tests yet.')
        else
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(children: [
              for (final (i, b) in v.bests.indexed)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: i == v.bests.length - 1 ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.line))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(b.label, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                        Text(b.unit == 's' ? 'Pep timed this from your video' : 'Pep counted this from your video', style: bNote),
                      ]),
                    ),
                    Text('${b.value}${b.unit.isEmpty ? '' : ' ${b.unit}'}',
                        style: const TextStyle(fontFamily: TType.display, fontSize: 18, fontWeight: FontWeight.w600, color: Tk.ink)),
                  ]),
                ),
            ]),
          ),
        const InfoNote(InfoNote.measured),
      ],
    );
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
    final bars = switch (a.trend) { 'growing' => a.band == 'well_above' || a.band == 'above' ? 3 : 2, 'steady' => 1, 'dipping' => 1, _ => 1 };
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
        Text(bars == 3 && growing ? 'Growing fast' : a.trendWords, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg)),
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
        const BLab('You need'),
        // What you need, as icon rows (never pills).
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            for (final (k, (icon, label)) in needs.indexed) BRow(icon: icon, title: label, divider: k < needs.length - 1),
          ]),
        ),
        const BLab('How it works'),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(children: [
            for (final (i, (title, how)) in steps.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: i == steps.length - 1 ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.line))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Tk.bg),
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
        const BPepNote(mood: PepMood.counting, text: 'I time you from the video. Your best goes into Focus and tests, and onto your skill areas in Me.'),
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

  final ({String drill, String name, DateTime? date}) test;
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
        const Text('Done the same way each time, so you can see real change.', style: TextStyle(fontSize: 14, height: 1.45)),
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
              Text('Start the test', style: TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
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
