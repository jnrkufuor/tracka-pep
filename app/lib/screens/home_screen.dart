import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/ds.dart';
import '../widgets/goal_switch.dart';
import '../widgets/pep.dart';
import '../widgets/scout_road.dart';
import '../widgets/tour.dart' show TourKeys;
import 'feed_screens.dart';
import 'games_screens.dart' show CreateGameScreen, GameScreen, gameWhen;
import 'guardian_screens.dart' show GuardianCard;
import 'notifications_screen.dart' show NotificationsScreen;
import 'pep_screen.dart' show FocusScreen, NumberRow, NumberScreen, NumbersScreen, TestScreen;
import 'pitchside_screen.dart' show AllChallengesScreen, ChallengeAura, ChallengeRecordScreen, EventsNearYou;
import 'review_screens.dart' show ReviewsScreen;
import 'profile_screen.dart' show EditProfileScreen;
import 'training_screens.dart';
import 'upload_screen.dart';
import 'uploads_screen.dart' show UploadsCard;
import 'video_screen.dart';
import 'videos_screen.dart';

/// Home (canvas: Home, Home: edit mode, Customise home).
///
/// A stack of cards the player chooses and orders (Customise home, saved in
/// settings as `homeCards`). "Your road" is always on. Growth, not time:
/// progress is shown as change ("0.3 s faster"), never as weeks left.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onOpenTab});

  final ValueChanged<int> onOpenTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Every card Home can show: id → (name, what it shows).
/// Every card Home can show, by id: (name, what it's for). Customise home
/// lists exactly these, and Home draws them in the order you set.
const homeCardInfo = <String, (String, String)>{
  'road': ('Road to scout-ready', 'Your next step, ticked off as you go'),
  'start': ('Start here', 'Your first steps on Tracka'),
  'week': ('This week', 'Your days and sessions at a glance'),
  'noticed': ('Pep noticed', 'One thing from your videos'),
  'progress': ('Your progress', 'Sessions, tests and your streak'),
  'numbers': ('Your numbers', 'Your latest results, and which way they go'),
  'reviews': ("Pep's reviews", 'Your newest reads from Pep'),
  'challenge': ('Challenges', 'This week and the fun ones'),
  'clips': ('Your videos', 'Your newest videos'),
  'pitchside': ('Worth a watch', 'Players your age on Pitchside'),
  'games': ('Games near you', 'Pickup games and 5-a-sides close by'),
  'events': ('Events near you', 'Matches and meet-ups in your area'),
};

/// Pep's suggested Home for each goal: what matters for that player comes
/// first. Changing your goal sets this layout (you can still move cards).
List<String> defaultHomeCards(String? goal) => switch (goal) {
      'fun' => ['games', 'week', 'events', 'challenge', 'pitchside', 'clips'],
      'looking' => ['pitchside', 'challenge', 'games', 'events', 'clips'],
      'academy' => ['road', 'start', 'week', 'noticed', 'progress', 'numbers', 'reviews', 'challenge', 'clips', 'pitchside'],
      'school' => ['road', 'start', 'week', 'progress', 'noticed', 'challenge', 'numbers', 'clips', 'games'],
      'standout' => ['start', 'week', 'noticed', 'reviews', 'numbers', 'road', 'challenge', 'clips', 'pitchside'],
      'better' => ['start', 'week', 'progress', 'numbers', 'noticed', 'challenge', 'clips'],
      _ => ['road', 'start', 'week', 'noticed', 'progress', 'challenge', 'clips', 'pitchside'],
    };

List<String> homeCardsFor(AppSettings s, String? goal) {
  // Older saved layouts used other names for two cards.
  String now(String c) => switch (c) { 'readiness' => 'road', 'streak' => 'progress', _ => c };
  final chosen = <String>[];
  for (final c in (s.homeCards ?? defaultHomeCards(goal)).map(now)) {
    if (homeCardInfo.containsKey(c) && !chosen.contains(c)) chosen.add(c);
  }
  return chosen;
}

class _HomeScreenState extends State<HomeScreen> {
  ProgressState? progress;
  ChallengesState? challenges;
  List<FeedPost>? feed;
  GamesState? games;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AppState>().api;
    try {
      final p = await api.progress();
      if (mounted) setState(() => progress = p);
    } catch (_) {}
    try {
      final c = await api.challenges();
      if (mounted) setState(() => challenges = c);
    } catch (_) {}
    try {
      final f = await api.feed();
      if (mounted) setState(() => feed = f.posts.take(6).toList());
    } catch (_) {}
    try {
      final g = await api.games();
      if (mounted) setState(() => games = g);
    } catch (_) {}
  }

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening';
  }

  /// The day picked in the week strip (canvas Home: "tap the days"). Today at first.
  DateTime? picked;

  void _go(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)).then((_) => _load());

  /// Greeting, your name, and the settings and bell buttons (canvas Home top).
  Widget _top(AppState s, String name, {bool welcome = false}) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: EnterFade(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(welcome ? 'Welcome' : _greeting(), style: const TextStyle(fontSize: 14, color: Tk.muted)),
              Text(name.isEmpty ? 'Hello' : name, style: const TextStyle(fontFamily: TType.display, fontSize: 30, fontWeight: FontWeight.w600, color: Tk.ink, height: 1.1)),
            ]),
          ),
        ),
        BRoundButton(icon: 'settings', label: 'Customise home', onTap: () => _go(const CustomiseHomeScreen())),
        const SizedBox(width: 8),
        BRoundButton(
          icon: 'bell',
          label: s.unread > 0 ? 'Notifications, ${s.unread} new' : 'Notifications',
          count: s.unread,
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
            await s.loadUnread();
          },
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final me = s.me;
    final name = me?.profile.firstName ?? '';
    final goal = me?.profile.goal;
    final cards = homeCardsFor(s.settings, goal);
    final p = progress;
    final tested = p?.tests.isNotEmpty ?? false;
    final following = {for (final f in feed ?? const <FeedPost>[]) if (f.author.following) f.author.id}.length;
    final start = [
      (title: 'Tell Pep about your game', sub: 'Done when you signed up', done: true, go: () {}),
      (title: 'Show Pep where you are starting', sub: 'Sprint and juggling check, about 15 min', done: tested, go: () => _go(const FocusScreen())),
      (title: 'Upload your first video', sub: 'Any game or drill. 20 seconds is enough', done: s.videos.isNotEmpty, go: () => openUpload(context)),
      (title: 'Follow 3 players', sub: 'Fills up your Pitchside feed', done: following >= 3, go: () => widget.onOpenTab(1)),
    ];
    // Day one (canvas "Home on day one"): no tests and no clips yet.
    final dayOne = !tested && s.videos.isEmpty;
    final startOpen = start.any((x) => !x.done);
    final ready = s.videos.where((v) => v.status == 'READY').firstOrNull;
    // Home's movable cards, by id. Customise home sets which show and their order.
    final sections = <String, List<Widget>>{
      'road': [
        KeyedSubtree(
          child: ScoutRoad(compact: true, go: {
            'profile': () => _go(const EditProfileScreen()),
            'test': () => _go(const FocusScreen()),
            'clip': () => openUpload(context),
            'skills': () => widget.onOpenTab(3),
            'week': () => _go(const WeekScreen()),
          }),
        ),
      ],
      'start': [if (startOpen) KeyedSubtree(key: TourKeys.progress, child: _StartHere(items: start))],
      'week': [
        if (s.week != null)
          KeyedSubtree(key: dayOne ? TourKeys.road : null, child: WeekCard(week: s.week!, picked: picked, onPick: (d) => setState(() => picked = d))),
      ],
      'noticed': [
            if (!dayOne && ready != null)
              PepNoticed(text: ready.reviewNote ?? 'I watched ${ready.displayTitle}. Your tips are ready.', onTap: () => _go(VideoScreen(videoId: ready.id))),
      ],
      'challenge': [
            if (!dayOne && challenges != null) ...[
              BLab('Challenges', link: 'See all', onLink: () => _go(const AllChallengesScreen())),
              ChallengeCarousel(state: challenges!),
            ],
      ],
      'progress': [
            ...[
              BLab('Your progress', link: dayOne ? null : 'See all', onLink: () => _go(const NumbersScreen())),
              KeyedSubtree(key: startOpen ? null : TourKeys.progress, child: ProgressCard(p: p, videos: s.videos)),
            ],
      ],
      'clips': [
            ...[
              BLab('Your videos', link: dayOne ? null : 'See all', onLink: () => _go(const VideosScreen())),
              if (s.videos.isEmpty)
                Panel(
                  onTap: () => openUpload(context),
                  child: Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: context.accent.main, shape: BoxShape.circle),
                      child: TIcon('plus', size: 20, color: context.accent.on, stroke: 6),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Film your first video', style: TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Tk.ink)),
                        Text('A game, training or a trick. Pep can watch it if you want.', style: bNote),
                      ]),
                    ),
                  ]),
                )
              else
                const _LatestClips(),
            ],
      ],
      'games': [
            if (games?.games.isNotEmpty ?? false) ...[
              BLab('Games near you', link: 'See all', onLink: () => widget.onOpenTab(1)),
              Panel(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(children: [
                  for (final (i, g) in games!.games.take(3).indexed)
                    BRow(
                      icon: 'users',
                      title: g.title,
                      sub: '${gameWhen(g.startsAt)} · ${g.interested} interested',
                      divider: i < games!.games.take(3).length - 1,
                      onTap: () => _go(GameScreen(game: g)),
                    ),
                ]),
              ),
            ],
      ],
      'events': [
        BLab('Events near you', link: 'Pitchside', onLink: () => widget.onOpenTab(1)),
        const EventsNearYou(),
      ],
      'numbers': [
        if (p?.numbers.isNotEmpty ?? false) ...[
          BLab('Your numbers', link: 'See all', onLink: () => _go(const NumbersScreen())),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(children: [
              for (final (i, n) in p!.numbers.take(3).indexed)
                NumberRow(n: n, divider: i < p.numbers.take(3).length - 1, onTap: () => _go(NumberScreen(n: n))),
            ]),
          ),
        ],
      ],
      'reviews': [
        if (s.videos.any((v) => v.status == 'READY')) ...[
          BLab("Pep's reviews", link: 'See all', onLink: () => _go(const ReviewsScreen())),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(children: [
              for (final (i, v) in s.videos.where((v) => v.status == 'READY').take(2).indexed)
                BRow(
                  icon: 'pep',
                  iconColor: Tk.pep,
                  title: v.displayTitle,
                  sub: v.reviewNote ?? 'Tap to see what Pep saw',
                  divider: i == 0 && s.videos.where((v) => v.status == 'READY').length > 1,
                  onTap: () => _go(VideoScreen(videoId: v.id)),
                ),
            ]),
          ),
        ],
      ],
      'pitchside': [
            if (feed?.isNotEmpty ?? false) ...[
              BLab('Worth a watch', link: 'Pitchside', onLink: () => widget.onOpenTab(1)),
              _WorthAWatch(posts: feed!),
            ],
      ],
    };
    // Tests, streak and academy-ready all live in the progress card.
    final order = cards;
    final children = goal == 'looking'
        ? <Widget>[
            ..._explorer(s, name),
            // Then the cards you picked (the explorer page already shows clips and a challenge).
            for (final id in order)
              if (id != 'pitchside' && id != 'challenge') ...?sections[id],
          ]
        : <Widget>[
            if (s.offline) const OfflineBanner(),
            const GuardianCard(),
            _top(s, name, welcome: dayOne),
            _GoalPill(goal: goal),
            if (p?.countdown != null) CountdownCard(c: p!.countdown!),
            if (dayOne)
              BPepNote(
                mood: PepMood.excited,
                title: name.isEmpty ? "Hi, I'm Pep" : "Hi $name, I'm Pep",
                text: "I've made a schedule for your first week. Tap Schedule to change anything. To get the most out of Tracka, work through Start here first.",
                onTap: () => widget.onOpenTab(2),
              )
            else if (goal == 'fun' && games?.games.isNotEmpty == true)
              _NextGameHero(game: games!.games.first)
            else if (s.week != null)
              KeyedSubtree(key: TourKeys.road, child: TodayHero(week: s.week!)),
            // Casual players: two quick actions as pills.
            if (goal == 'fun')
              ActionPills(
                first: ('pace', 'Warm-up', () => _go(const SessionsScreen())),
                second: ('plus', 'Plan a game', () => _go(const CreateGameScreen())),
              ),
            // Your clip's progress, just above the schedule: uploading, then
            // Pep watching, then ready (it changes by itself).
            if (s.queue.active.isNotEmpty || s.videos.any((v) => v.processing) || s.doneToShow != null) const UploadsCard(),
            // The cards you picked, in your order (Customise home: drag to move).
            for (final id in order) ...?sections[id],
          ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            await s.refresh();
            await _load();
          },
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 110 + MediaQuery.paddingOf(context).bottom),
            children: [
              for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(height: 14), FadeInUp(index: i, child: c)],
            ],
          ),
        ),
      ),
    );
  }
}

extension on _HomeScreenState {
  /// Home for players just looking around (canvas "Goal: just looking around"):
  /// the top clip near you, worth a watch, try this, and Pep's offer.
  List<Widget> _explorer(AppState s, String name) {
    final top = feed?.firstOrNull;
    final w = challenges?.thisWeek;
    return [
      if (s.offline) const OfflineBanner(),
      _top(s, name),
      _GoalPill(goal: s.me?.profile.goal),
      if (top != null)
        Pressable(
          onTap: () => _go(FeedScreen(posts: feed!, startAt: 0)),
          child: BThumb(url: top.thumbnailUrl, height: 300, radius: Tk.rCard, children: [
            Positioned(left: 18, top: 16, child: Text('TOP VIDEO NEAR YOU THIS WEEK', style: TType.eyebrow.copyWith(color: Colors.white))),
            Positioned(
              left: 18,
              right: 18,
              bottom: 18,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(top.author.shirtName, style: TType.rowTitle.copyWith(color: Colors.white)),
                    if (top.caption.isNotEmpty) Text(top.caption, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: Color(0xDDFFFFFF))),
                  ]),
                ),
                GlassButton(icon: 'play', label: 'Watch', size: 52, onTap: () => _go(FeedScreen(posts: feed!, startAt: 0))),
              ]),
            ),
          ]),
        ),
      if ((feed?.length ?? 0) > 1) ...[
        BLab('Worth a watch', link: 'Pitchside', onLink: () => widget.onOpenTab(1)),
        _WorthAWatch(posts: feed!.skip(1).toList()),
      ],
      if (w != null) ...[
        const BLab('Try this'),
        ChallengeAura(challenge: w, label: 'Challenge of the week', onTap: () => _go(ChallengeRecordScreen(challenge: w))),
      ],
      PepOffer(onTap: () => _go(const EditProfileScreen(tab: 'where'))),
    ];
  }
}

/// "Want a plan?": Pep's offer in his violet card, with a Pick a goal button.
class PepOffer extends StatelessWidget {
  const PepOffer({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(gradient: Aura.pep.gradient, borderRadius: BorderRadius.circular(Tk.rCard)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            PepFace(PepMood.asking, size: 30, color: Colors.white),
            SizedBox(width: 10),
            Text('Want a plan?', style: TextStyle(fontFamily: TType.display, fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white)),
          ]),
          const SizedBox(height: 8),
          const Text("Pick a goal whenever you're ready. I'll build your week and start analysing your videos.",
              style: TextStyle(fontSize: 14, height: 1.45, color: Color(0xFFEDE6FF))),
          const SizedBox(height: 14),
          Pressable(
            onTap: onTap,
            semanticLabel: 'Pick a goal',
            child: Container(
              height: Tk.btnInCard,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(999)),
              child: const Text('Pick a goal', style: TextStyle(fontFamily: TType.display, fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
          ),
        ]),
      );
}

/// Your goal under your name, with its icon (canvas: "Get into an academy"). Tap to change it.
class _GoalPill extends StatefulWidget {
  const _GoalPill({required this.goal});

  final String? goal;

  static const goals = {
    'fun': ('Play more, have fun', 'ball', Tk.green),
    'school': ('Make my school team', 'users', Tk.blue),
    'academy': ('Get into an academy', 'shield', Tk.red),
    'standout': ('Stand out where I play', 'star', Tk.gold),
    'better': ('Just get better', 'up', Tk.green),
    'looking': ('Just looking around', 'eye2', Tk.pep),
  };

  @override
  State<_GoalPill> createState() => _GoalPillState();
}

class _GoalPillState extends State<_GoalPill> {
  final _key = GlobalKey();
  static const goals = _GoalPill.goals;

  @override
  Widget build(BuildContext context) {
    final goal = widget.goal;
    final g = goals[goal] ?? ('Pick a goal', 'flag', Tk.gold);
    return Align(
      alignment: Alignment.centerLeft,
      child: Pressable(
        key: _key,
        // A dropdown of goals opens under the pill; Pep asks before switching.
        onTap: () => pickGoal(context, anchor: _key),
        semanticLabel: 'Your goal: ${g.$1}. Change it',
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
          decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            TIcon(g.$2, size: 14, color: g.$3),
            const SizedBox(width: 7),
            Flexible(child: Text(g.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: TType.display, fontSize: 13, fontWeight: FontWeight.w600, color: Tk.ink))),
            const SizedBox(width: 6),
            const RotatedBox(quarterTurns: 1, child: TIcon('chevron', size: 10, color: Tk.muted)),
          ]),
        ),
      ),
    );
  }
}

/// What today is about, from the week: the item and its kind.
(WeekItem?, String) _todayItem(Week w, {WeekDay? day}) {
  final d = day ?? w.todayDay ?? w.days.first;
  final item = d.items.where((i) => i.isPep && i.mode != 'rest').firstOrNull ??
      d.items.where((i) => i.kind == 'test').firstOrNull ??
      d.items.where((i) => i.kind == 'match').firstOrNull ??
      d.items.firstOrNull;
  return (item, item?.kind ?? 'rest');
}

/// The Today card (canvas: "Today card states"): a photo across the card, what
/// today is about in big type, details as icon and text, and a frosted play.
/// Session, Pep test, match day, done, rest (a twilight sky) or nothing planned
/// (quiet violet, curious Pep). Quiet days use a slimmer card.
class TodayHero extends StatelessWidget {
  const TodayHero({super.key, required this.week});

  final Week week;

  @override
  Widget build(BuildContext context) {
    final (item, kind) = _todayItem(week);
    void go(Widget p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => p));
    // Canvas "Today card states": rest day (night sky, a light stretch) and
    // no plan yet (Pep's violet: let's plan your week). Same size and layout
    // as the photo cards, so Home never jumps.
    if (item == null || kind == 'rest' || item.mode == 'rest') {
      final none = item == null;
      final open = none ? () => go(const WeekScreen()) : () => go(const SessionsScreen());
      return Semantics(
        button: true,
        label: none ? "Let's plan your week" : 'Rest day',
        child: Pressable(
          onTap: open,
          child: Container(
            constraints: const BoxConstraints(minHeight: 220),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Tk.rCard),
              gradient: none
                  ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF9468FF), Color(0xFF5B2FE0), Color(0xFF33197D)])
                  : const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF141B46), Color(0xFF2B2466), Color(0xFF4A3180)]),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(none ? 'PEP' : 'TODAY', style: TType.eyebrow.copyWith(color: Colors.white70))),
                if (none) const PepFace(PepMood.asking, size: 34, color: Colors.white) else const _Moon(),
              ]),
              const SizedBox(height: 28),
              Text(none ? "Let's plan\nyour week" : 'Rest day', style: const TextStyle(fontFamily: TType.display, fontSize: 30, height: 1.05, fontWeight: FontWeight.w600, color: Colors.white)),
              const SizedBox(height: 8),
              Text(none ? 'Pep fits sessions around your matches and school.' : 'Rest helps your legs get stronger.',
                  style: const TextStyle(fontSize: 14, height: 1.4, color: Color(0xE6FFFFFF))),
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: IconDetail('clock', none ? 'Takes 2 minutes' : 'Light stretch, 15 min', color: Colors.white, size: 13.5)),
                GlassButton(icon: none ? 'chevron' : 'play', label: none ? 'Plan my week' : 'Light stretch', size: 52, onTap: open),
              ]),
            ]),
          ),
        ),
      );
    }
    final done = item.status == 'done';
    final (label, photo, open) = switch (kind) {
      'test' => ('Pep test day', Modules.photos['training']!, () => go(TestScreen(drill: item.drill ?? '', name: item.title))),
      'match' => ('Match day', Modules.photos['match']!, () => openUpload(context)),
      _ => (done ? 'Done today' : 'Today', Modules.photoFor(item.title), () => go(SessionScreen(sessionKey: item.id))),
    };
    final details = [
      if (item.durationMin != null) ('clock', '${item.durationMin} min'),
      if (item.time != null) ('calendar', item.time!),
      if (kind == 'pep') ('ball', item.mode == 'light' ? 'Easy, before your match' : 'Ball control'),
      if (kind == 'test') ('pep', 'Pep times you'),
      if (kind == 'match') ('camera', 'Film it for Pep'),
    ];
    return Semantics(
      button: true,
      label: '$label: ${item.title}',
      child: Pressable(
        onTap: open,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Tk.rCard),
          child: SizedBox(
            height: 320,
            child: Stack(fit: StackFit.expand, children: [
              Image.asset(photo, fit: BoxFit.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0, .45, 1], colors: [Color(0x55000000), Color(0x22000000), Color(0xDD000000)]),
                ),
              ),
              Positioned(left: 20, top: 18, child: Text(label.toUpperCase(), style: TType.eyebrow.copyWith(color: Colors.white))),
              Positioned(
                left: 20,
                right: 20,
                bottom: 20,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(item.title, style: const TextStyle(fontFamily: TType.display, fontSize: 32, height: 1.02, fontWeight: FontWeight.w600, color: Colors.white)),
                      const SizedBox(height: 12),
                      Wrap(spacing: 14, runSpacing: 4, children: [for (final d in details) IconDetail(d.$1, d.$2, color: Colors.white, size: 13.5)]),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  if (done)
                    Glass(child: SizedBox(width: 58, height: 58, child: Center(child: TIcon('check', size: 22, color: context.accent.main, stroke: 6))))
                  else
                    GlassButton(icon: kind == 'match' ? 'camera' : 'play', label: kind == 'match' ? 'Film it' : 'Start', size: 58, onTap: open),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Casual players: the next game near you, as the big card (canvas HCasual "NEXT GAME").
class _NextGameHero extends StatelessWidget {
  const _NextGameHero({required this.game});

  final Game game;

  @override
  Widget build(BuildContext context) {
    void open() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GameScreen(game: game)));
    return Pressable(
      onTap: open,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Tk.rCard),
        child: SizedBox(
          height: 300,
          child: Stack(fit: StackFit.expand, children: [
            Image.asset(Modules.photos['pitch']!, fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x44000000), Color(0xDD000000)])),
            ),
            Positioned(left: 20, top: 18, child: Text('NEXT GAME', style: TType.eyebrow.copyWith(color: Colors.white))),
            Positioned(
              left: 20,
              right: 20,
              bottom: 20,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(game.title, style: const TextStyle(fontFamily: TType.display, fontSize: 30, height: 1.02, fontWeight: FontWeight.w600, color: Colors.white)),
                    const SizedBox(height: 10),
                    Wrap(spacing: 14, runSpacing: 4, children: [
                      IconDetail('calendar', gameWhen(game.startsAt), color: Colors.white, size: 13.5),
                      IconDetail('users', '${game.players} players', color: Colors.white, size: 13.5),
                    ]),
                  ]),
                ),
                GlassButton(icon: 'play', label: 'Open the game', size: 52, onTap: open),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// "This week" (canvas Home): the seven days in a row, today in lime, then the
/// picked day's item with a Start pill or Done.
class WeekCard extends StatelessWidget {
  const WeekCard({super.key, required this.week, required this.picked, required this.onPick});

  final Week week;
  final DateTime? picked;
  final ValueChanged<DateTime> onPick;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final sel = picked ?? week.todayDay?.date ?? week.days.first.date;
    final day = week.days.where((d) => DateUtils.isSameDay(d.date, sel)).firstOrNull ?? week.days.first;
    final (item, kind) = _todayItem(week, day: day);
    void go(Widget p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => p));
    final canStart = item != null && item.isPep && item.mode != 'rest' && item.status == 'planned' && !day.date.isBefore(week.today);
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('This week', style: TextStyle(fontFamily: TType.display, fontSize: 17, fontWeight: FontWeight.w600, color: Tk.ink))),
          SeeAll('Schedule', onTap: () => go(const WeekScreen())),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          for (final d in week.days)
            Expanded(
              child: Builder(builder: (context) {
                final on = DateUtils.isSameDay(d.date, sel);
                final today = d.isToday;
                final pepItems = d.items.where((i) => i.isPep && i.mode != 'rest');
                final allDone = pepItems.isNotEmpty && pepItems.every((i) => i.status == 'done');
                final match = d.matchDay || d.items.any((i) => i.kind == 'match');
                final fg = today ? a.on : Tk.ink;
                return Semantics(
                  button: true,
                  selected: on,
                  label: d.weekday,
                  excludeSemantics: true,
                  child: Pressable(
                    onTap: () => onPick(d.date),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(color: today ? a.main : on ? const Color(0xFF1F1F1F) : null, borderRadius: BorderRadius.circular(12)),
                      child: Column(children: [
                        Text(d.weekday.isEmpty ? '' : d.weekday.substring(0, 3), style: TextStyle(fontSize: 11, color: today ? a.on : Tk.faint)),
                        const SizedBox(height: 4),
                        Text('${d.date.day}', style: TextStyle(fontFamily: TType.display, fontSize: 17, fontWeight: FontWeight.w600, color: fg)),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 12,
                          child: allDone
                              ? TIcon('check', size: 12, color: today ? a.on : a.main, stroke: 6)
                              : (match || today)
                                  ? Center(child: Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: today ? a.on : Tk.gold)))
                                  : null,
                        ),
                      ]),
                    ),
                  ),
                );
              }),
            ),
        ]),
        const SizedBox(height: 12),
        Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFF1A1A1A), borderRadius: BorderRadius.circular(Tk.rTile)),
          child: Row(children: [
            if (item == null || kind == 'rest')
              Container(width: 48, height: 48, decoration: const BoxDecoration(color: Color(0xFF222222), shape: BoxShape.circle), child: const Center(child: TIcon('clock', size: 20, color: Tk.muted)))
            else
              ClipOval(child: SizedBox(width: 48, height: 48, child: Image.asset(Modules.photoFor(item.title), fit: BoxFit.cover))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(item == null || kind == 'rest' ? 'Rest day' : item.title, style: TType.rowTitle.copyWith(color: Tk.ink)),
                if (item != null && (item.time != null || item.durationMin != null))
                  Text([if (item.time != null) item.time!, if (item.durationMin != null) '${item.durationMin} min'].join(' · '), style: bNote),
              ]),
            ),
            if (canStart)
              Pressable(
                onTap: () => go(SessionScreen(sessionKey: item.id)),
                semanticLabel: 'Start',
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: a.main, borderRadius: BorderRadius.circular(999)),
                  child: Text('Start', style: TType.rowTitle.copyWith(fontSize: 13.5, color: a.on)),
                ),
              )
            else if (item?.status == 'done')
              Row(mainAxisSize: MainAxisSize.min, children: [
                TIcon('check', size: 14, color: a.main, stroke: 6),
                const SizedBox(width: 6),
                Text('Done', style: TextStyle(fontSize: 13, color: a.main)),
              ]),
          ]),
        ),
        if (week.health != 'fine') ...[
          const SizedBox(height: 12),
          Pressable(
            onTap: () => showHealthSheet(context),
            child: SafetyNote(week.health == 'sore'
                ? 'Pep has made your sessions lighter. Tap to update how your body feels.'
                : 'Pep has paused your training. Tap to update how your body feels.'),
          ),
        ],
      ]),
    );
  }
}

/// "Pep noticed" (canvas Home): one line from your latest clip, in Pep's violet card.
class PepNoticed extends StatelessWidget {
  const PepNoticed({super.key, required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(gradient: Aura.pep.gradient, borderRadius: BorderRadius.circular(Tk.rCard)),
          child: Row(children: [
            const SizedBox(width: 56, child: Center(child: PepFace(PepMood.watching, size: 44, color: Colors.white))),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('PEP NOTICED', style: TType.eyebrow.copyWith(color: Aura.pep.label)),
                const SizedBox(height: 4),
                Text(text, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.4, color: Colors.white)),
              ]),
            ),
          ]),
        ),
      );
}

/// Challenges on Home (canvas): aura cards you swipe sideways, with dots.
class ChallengeCarousel extends StatefulWidget {
  const ChallengeCarousel({super.key, required this.state});

  final ChallengesState state;

  @override
  State<ChallengeCarousel> createState() => _ChallengeCarouselState();
}

class _ChallengeCarouselState extends State<ChallengeCarousel> {
  final _c = PageController(viewportFraction: .86);
  int at = 0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.state.thisWeek;
    void go(Widget p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => p));
    final pages = <Widget>[
      ChallengeAura(challenge: w, label: 'Challenge of the week', onTap: () => go(ChallengeRecordScreen(challenge: w))),
      for (final (n, f) in widget.state.fun.indexed)
        AuraCard(
          aura: Modules.challengeAt(n + 1),
          image: Modules.photoFor(f.name),
          label: 'Just for fun',
          title: f.name,
          details: [('users', '${f.playersIn}'), ('clock', 'Any time')],
          onTap: () => openUpload(context, challenge: f.id, title: f.name),
        ),
    ];
    return Column(children: [
      SizedBox(
        height: 132,
        child: PageView(
          controller: _c,
          padEnds: false,
          onPageChanged: (i) => setState(() => at = i),
          children: [for (final p in pages) Padding(padding: const EdgeInsets.only(right: 10), child: p)],
        ),
      ),
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < pages.length; i++)
          AnimatedContainer(
            duration: Motion.of(context, Motion.select),
            width: i == at ? 16 : 6,
            height: 6,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(color: i == at ? Colors.white : const Color(0xFF3A3A3A), borderRadius: BorderRadius.circular(9)),
          ),
      ]),
    ]);
  }
}

/// "Your progress" (canvas Home): this week against your plan as rings, then
/// your latest results (a Pep test, clips, a new best, your streak).
class ProgressCard extends StatelessWidget {
  const ProgressCard({super.key, required this.p, required this.videos});

  final ProgressState? p;
  final List<Video> videos;

  @override
  Widget build(BuildContext context) {
    final x = p;
    final rings = (x?.rings.isNotEmpty ?? false)
        ? x!.rings
        : [Ring(kind: 'tests', label: 'Pep tests', planned: 1, done: 0), Ring(kind: 'matches', label: 'Matches', planned: 1, done: 0)];
    final t = x?.tests.firstOrNull;
    String fmt(double v, String unit) => unit == 's' ? '${v.toStringAsFixed(1)} s' : v.toStringAsFixed(0);
    final analysed = videos.where((v) => v.status == 'READY').length;
    final watching = videos.where((v) => v.processing).length;
    final rows = <(String, Color, String, String, String?, Color?)>[
      if (t != null) ('pep', Tk.pep, 'Pep test: ${t.label}', '${t.weeks} week${t.weeks == 1 ? '' : 's'} of tests', fmt(t.latest, t.unit), null),
      if (videos.isNotEmpty)
        ('clip', context.accent.main, '${videos.length} video${videos.length == 1 ? '' : 's'} uploaded', '$analysed analysed${watching > 0 ? ', $watching with Pep now' : ''}', '${videos.length}', null),
      if (t != null && t.better)
        ('up', Tk.green, 'New best: ${t.label}', 'Down from ${fmt(t.first, t.unit)}', '${fmt(t.change, t.unit)} ${t.unit == 's' ? 'faster' : 'more'}', Tk.green),
      if ((x?.streakWeeks ?? 0) > 0)
        ('streak', Tk.gold, '${x!.streakWeeks} week${x.streakWeeks == 1 ? '' : 's'} in a row', x.streakWeeks >= x.bestStreak ? 'Your best run yet' : 'Your best is ${x.bestStreak}', null, null),
    ];
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('THIS WEEK AGAINST YOUR PLAN', style: TType.eyebrow),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [for (final r in rings) _BigRing(r)]),
        if (rows.isNotEmpty) const SizedBox(height: 8),
        for (final (i, r) in rows.indexed)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(border: i == 0 ? const Border(top: BorderSide(color: Tk.line)) : const Border(top: BorderSide(color: Tk.line))),
            child: Row(children: [
              IconTile(icon: r.$1, color: r.$2, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.$3, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                  Text(r.$4, style: bNote),
                ]),
              ),
              if (r.$5 != null) Text(r.$5!, style: TType.rowTitle.copyWith(fontSize: r.$6 == null ? 18 : 14, color: r.$6 ?? Tk.ink)),
            ]),
          ),
        if (x == null || (rows.isEmpty && rings.every((r) => r.done == 0)))
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('Your results show up here after today\'s sprint and juggling check.', style: TextStyle(fontSize: 13, height: 1.45, color: Tk.muted)),
          ),
      ]),
    );
  }
}

class _BigRing extends StatelessWidget {
  const _BigRing(this.r);

  final Ring r;

  @override
  Widget build(BuildContext context) {
    final colour = switch (r.kind) { 'train' => context.accent.main, 'tests' => Tk.pep, _ => Tk.blue };
    return Semantics(
      label: '${r.label}: ${r.done} of ${r.planned}',
      excludeSemantics: true,
      child: Column(children: [
        SizedBox.square(
          dimension: 84,
          child: CustomPaint(
            painter: _RingPainter(colour: colour, value: r.planned == 0 ? 0 : r.done / r.planned, width: 9),
            child: Center(child: Text('${r.done}/${r.planned}', style: TType.rowTitle.copyWith(fontSize: 17, color: Tk.ink))),
          ),
        ),
        const SizedBox(height: 8),
        Text(r.label, style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
      ]),
    );
  }
}

/// "Start here": four first steps, ticked off as you do them (canvas day one).
class _StartHere extends StatelessWidget {
  const _StartHere({required this.items});

  final List<({String title, String sub, bool done, VoidCallback go})> items;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final n = items.where((x) => x.done).length;
    final next = items.where((x) => !x.done).firstOrNull;
    final cta = switch (next?.title) {
      'Do your baseline tests' => 'Start your first test',
      'Upload your first video' => 'Film your first video',
      'Follow 3 players' => 'Find players to follow',
      _ => null,
    };
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Start here', style: TextStyle(fontFamily: TType.display, fontSize: 18, fontWeight: FontWeight.w600, color: Tk.ink))),
          Text('$n done', style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: SizedBox(
            height: 5,
            child: Stack(children: [
              const Positioned.fill(child: ColoredBox(color: Color(0xFF262626))),
              FractionallySizedBox(widthFactor: n / items.length, heightFactor: 1, child: ColoredBox(color: a.main)),
            ]),
          ),
        ),
        const SizedBox(height: 4),
        for (final (i, x) in items.indexed)
          Pressable(
            onTap: x.done ? null : x.go,
            child: Container(
              padding: EdgeInsets.fromLTRB(0, 12, 0, i == items.length - 1 ? 6 : 12),
              decoration: i == items.length - 1 ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.line))),
              child: Row(children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: x.done ? a.main : null,
                    border: x.done ? null : Border.all(color: x == next ? a.main : const Color(0xFF3A3D36), width: 2),
                  ),
                  child: x.done
                      ? TIcon('check', size: 14, color: a.on, stroke: 6)
                      : Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: x == next ? a.main : Tk.faint)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(x.title,
                        style: TextStyle(
                          fontFamily: TType.display,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: x.done ? Tk.faint : Tk.ink,
                          decoration: x.done ? TextDecoration.lineThrough : null,
                          decorationColor: Tk.faint,
                        )),
                    const SizedBox(height: 2),
                    Text(x.sub, style: bNote.copyWith(fontSize: 12.5)),
                  ]),
                ),
              ]),
            ),
          ),
        if (cta != null && next != null) ...[const SizedBox(height: 8), BCta(cta, height: Tk.btnInCard, onTap: next.go)],
      ]),
    );
  }
}

/// Latest clips (canvas Home): cards you swipe sideways, all one size. Pep's
/// status and the clip's length sit on the photo in frosted glass.
class _LatestClips extends StatelessWidget {
  const _LatestClips();

  @override
  Widget build(BuildContext context) {
    final vids = context.watch<AppState>().videos.take(8).toList();
    return SizedBox(
      height: 196,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: vids.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final v = vids[i];
          final label = v.statusLabel;
          return SizedBox(
            width: 150,
            child: Pressable(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoScreen(videoId: v.id))),
              child: Container(
                decoration: BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(Tk.rClip)),
                clipBehavior: Clip.antiAlias,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  BThumb(url: v.thumbnailUrl, height: 128, radius: 0, children: [
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Glass(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          PepFace(v.processing ? PepMood.watching : PepMood.justHere, size: 12, color: Colors.white, breathe: false),
                          const SizedBox(width: 5),
                          Text(label, style: const TextStyle(fontSize: 11, color: Colors.white)),
                        ]),
                      ),
                    ),
                  ]),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                    child: Text(v.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 14, color: Tk.ink)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 2, 10, 0),
                    child: Text(DateFormat('EEE d MMM').format(v.createdAt), style: bNote),
                  ),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Worth a watch (canvas Home): players your age, cards you swipe sideways.
/// Respect (likes) top right in frosted glass; who and what at the bottom.
class _WorthAWatch extends StatelessWidget {
  const _WorthAWatch({required this.posts});

  final List<FeedPost> posts;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 196,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: posts.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final p = posts[i];
            return SizedBox(
              width: 140,
              child: Pressable(
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => FeedScreen(posts: posts, startAt: i))),
                child: BThumb(url: p.thumbnailUrl, height: 196, children: [
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Glass(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const TIcon('heart', size: 11, color: Tk.red),
                        const SizedBox(width: 4),
                        Text(p.respect >= 1000 ? '${(p.respect / 1000).toStringAsFixed(1)}k' : '${p.respect}', style: const TextStyle(fontSize: 11, color: Colors.white)),
                      ]),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 10,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(color: Color(0xFF8E2C6B), shape: BoxShape.circle),
                          child: Text(p.author.initials.isEmpty ? '?' : p.author.initials.substring(0, 1), style: const TextStyle(fontSize: 11, color: Colors.white)),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p.author.shirtName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 12.5, color: Colors.white)),
                            if (p.author.region != null) Text(p.author.region!, style: const TextStyle(fontSize: 10.5, color: Color(0xCCFFFFFF))),
                          ]),
                        ),
                      ]),
                      if (p.caption.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(p.caption, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.3, color: Colors.white)),
                      ],
                    ]),
                  ),
                ]),
              ),
            );
          },
        ),
      );
}


class CustomiseHomeScreen extends StatefulWidget {
  const CustomiseHomeScreen({super.key});

  @override
  State<CustomiseHomeScreen> createState() => _CustomiseHomeScreenState();
}

class _CustomiseHomeScreenState extends State<CustomiseHomeScreen> {
  /// The order you just made, shown at once while it saves (an OPTIMISTIC
  /// update: the card stays where you dropped it instead of jumping back).
  List<String>? _mine;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final goal = s.me?.profile.goal;
    final on = _mine ?? homeCardsFor(s.settings, goal);
    final off = homeCardInfo.keys.where((k) => !on.contains(k)).toList();
    Future<void> save(List<String> cards) async {
      setState(() => _mine = cards);
      try {
        await s.saveSettings({'homeCards': cards});
      } catch (e) {
        if (mounted) {
          setState(() => _mine = null);
          showToast(context, "Couldn't save that", detail: '$e', ok: false, aboveTabs: false);
        }
      }
    }
    // Canvas "Customise home": each card a dark row. Cards on your home have
    // a grip on the left: hold it and drag to move the card up or down.
    Widget row(String id, {required bool isOn, int? index}) {
      final card = Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(6, 10, 14, 10),
          decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            if (index != null)
              ReorderableDragStartListener(
                index: index,
                child: Semantics(
                  label: 'Move ${homeCardInfo[id]!.$1}',
                  child: const SizedBox(width: 40, height: 44, child: Center(child: _Grip())),
                ),
              )
            else
              const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(homeCardInfo[id]!.$1, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                Text(homeCardInfo[id]!.$2, style: bNote),
              ]),
            ),
              Switch(value: isOn, onChanged: (v) => save(v ? [...on, id] : on.where((c) => c != id).toList())),
          ]),
        );
      // Hold anywhere on the card to pick it up (or drag the grip straight away).
      return index == null ? KeyedSubtree(key: ValueKey(id), child: card) : ReorderableDelayedDragStartListener(key: ValueKey(id), index: index, child: card);
    }

    return BPage(
      eyebrow: 'Your home',
      title: 'Customise home',
      sub: 'Switch cards on or off. Hold a card and drag it to move it.',
      children: [
        const BLab('On your home'),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          proxyDecorator: (child, _, __) => Material(color: Colors.transparent, child: child),
          onReorder: (from, to) {
            final list = [...on];
            final item = list.removeAt(from);
            list.insert(to > from ? to - 1 : to, item);
            save(list);
          },
          children: [for (final (i, id) in on.indexed) row(id, isOn: true, index: i)],
        ),
        if (off.isNotEmpty) ...[
          const BLab('More cards you can add'),
          Column(children: [for (final id in off) row(id, isOn: false)]),
        ],
        const BLab('Countdown'),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: BRow(
            icon: 'flag',
            title: (s.settings.countdown?['title'] as String? ?? '').isEmpty ? 'Count down to a day' : s.settings.countdown!['title'] as String,
            sub: 'Trials, an open day or a big match. Pep plans the days before it.',
            divider: false,
            onTap: () => showCountdownSheet(context),
          ),
        ),
        BCta("Reset to Pep's suggestion", ghost: true, onTap: () => save(defaultHomeCards(goal))),
      ],
    );
  }
}

/// Three short lines: "hold here to drag".
class _Grip extends StatelessWidget {
  const _Grip();

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 3; i++) Container(width: 16, height: 2, margin: const EdgeInsets.symmetric(vertical: 2), color: Tk.muted),
      ]);
}


class _RingPainter extends CustomPainter {
  _RingPainter({required this.colour, required this.value, this.width = 7});

  final Color colour;
  final double value;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final w = width;
    final rect = (Offset.zero & size).deflate(w / 2);
    final track = Paint()
      ..color = colour.withValues(alpha: .18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    canvas.drawArc(rect, 0, 6.2832, false, track);
    final arc = Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w;
    final first = value.clamp(0.0, 1.0);
    if (first > 0) canvas.drawArc(rect, -1.5708, 6.2832 * first, false, arc);
    final second = (value - 1).clamp(0.0, 1.0);
    if (second > 0) canvas.drawArc(rect, -1.5708, 6.2832 * second, false, arc..color = Color.lerp(colour, Colors.white, .45)!);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.colour != colour;
}

/// The countdown card (canvas: "Countdown card: one card for any date"): the
/// day you're working towards, how many days to go, and a strip of the days
/// ahead. Train days are neon, the last easy days grey, today a bigger neon pill.
class CountdownCard extends StatelessWidget {
  const CountdownCard({super.key, required this.c});

  final Countdown c;

  static const _icons = {'school': 'users', 'academy': 'shield', 'trial': 'target', 'match': 'calendar', 'other': 'flag'};

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final easy = c.days.where((d) => d.plan == 'easy').length;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconTile(icon: _icons[c.kind] ?? 'flag', size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, style: TType.rowTitle.copyWith(fontSize: 17, color: Tk.ink)),
              Text(DateFormat('EEE d MMM').format(c.date), style: bNote.copyWith(fontSize: 13)),
            ]),
          ),
          SeeAll('Change', onTap: () => showCountdownSheet(context)),
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text('${c.daysLeft}', style: TType.stat.copyWith(fontSize: 56, color: Tk.ink)),
          const SizedBox(width: 8),
          Flexible(child: Text(c.daysLeft == 0 ? "It's today" : c.daysLeft == 1 ? 'day to go' : 'days to go', style: const TextStyle(fontSize: 15, color: Tk.inkSoft))),
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          for (final d in c.days.take(21))
            Expanded(
              child: Container(
                height: d.isToday ? 18 : 10,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: d.isToday || d.plan == 'train' ? a.main : d.plan == 'day' ? Tk.gold : const Color(0xFF5A5A5A),
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 14, children: [
          _Legend(colour: a.main, label: 'Train'),
          const _Legend(colour: Color(0xFF5A5A5A), label: 'Go easy'),
        ]),
        const SizedBox(height: 10),
        Text(
          easy == 0 ? "Rest well and enjoy it." : 'Train hard now. Go easy the last $easy days, so your legs feel fresh.',
          style: const TextStyle(fontSize: 13.5, height: 1.45, color: Tk.muted),
        ),
      ]),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.colour, required this.label});

  final Color colour;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: colour, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
      ]);
}

/// Set (or clear) the day the countdown card counts down to.
Future<void> showCountdownSheet(BuildContext context) {
  final s = context.read<AppState>();
  final cur = (s.settings.countdown ?? const {});
  final title = TextEditingController(text: cur['title'] as String? ?? '');
  var kind = cur['kind'] as String? ?? 'school';
  var day = DateTime.tryParse(cur['date'] as String? ?? '') ?? DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 14));
  return showEditSheet<void>(
    context,
    title: 'Count down to a day',
    child: StatefulBuilder(
      builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: title, maxLength: 60, decoration: const InputDecoration(labelText: 'What is it?', hintText: 'School team trials')),
        SingleChips<String>(
          options: const {'school': 'School team', 'academy': 'Academy', 'trial': 'Trial', 'match': 'Big match', 'other': 'Other'},
          value: kind,
          onChanged: (v) => set(() => kind = v),
          scroll: false,
        ),
        const SizedBox(height: 14),
        Pressable(
          onTap: () async {
            final d = await showDatePicker(context: ctx, initialDate: day, firstDate: DateUtils.dateOnly(DateTime.now()), lastDate: DateTime.now().add(const Duration(days: 365)));
            if (d != null) set(() => day = d);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(Tk.rTile)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Day', style: TextStyle(fontSize: 12.5, color: Tk.muted)),
              Text(DateFormat('EEEE d MMMM').format(day), style: const TextStyle(fontSize: 16, color: Tk.ink)),
            ]),
          ),
        ),
        const SizedBox(height: 18),
        BCta('Save', onTap: () async {
          final t = title.text.trim();
          await s.saveSettings({'countdown': {'title': t, 'date': DateFormat('yyyy-MM-dd').format(day), 'kind': kind}});
          if (ctx.mounted) Navigator.of(ctx).pop();
        }),
        if ((cur['title'] as String? ?? '').isNotEmpty)
          TextButton(
            onPressed: () async {
              await s.saveSettings({'countdown': {'title': '', 'kind': 'other'}});
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Remove the countdown'),
          ),
      ]),
    ),
  );
}

Future<void> openUpload(BuildContext context, {String? drill, String? challenge, String? title}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => UploadScreen(drill: drill, challenge: challenge, title: title)));


/// A crescent moon for the rest-day card: a white circle with a darker one over it.
class _Moon extends StatelessWidget {
  const _Moon();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 30,
        height: 30,
        child: Stack(children: [
          Container(decoration: const BoxDecoration(color: Color(0xFFFFF4D6), shape: BoxShape.circle)),
          Positioned(left: 9, top: -4, child: Container(width: 28, height: 28, decoration: const BoxDecoration(color: Color(0xFF141B46), shape: BoxShape.circle))),
        ]),
      );
}
