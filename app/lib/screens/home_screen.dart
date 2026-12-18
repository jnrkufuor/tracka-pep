import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../state/goal_config.dart';
import '../state/relevance.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/ds.dart';
import '../widgets/goal_switch.dart';
import '../widgets/home_parts.dart';
import '../widgets/pep.dart';
import '../widgets/scout_road.dart';
import '../widgets/tour.dart' show TourKeys;
import '../widgets/reels_row.dart';
import '../widgets/visual_cards.dart';
import 'games_screens.dart' show GameScreen, PitchGamesScreen, gameWhen;
import 'card_screens.dart' show PortfolioScreen, ShareCardScreen;
import 'guardian_screens.dart' show GuardianCard;
import 'notifications_screen.dart' show NotificationsScreen;
import 'pep_destinations.dart' show setPlan;
import 'pep_screen.dart' show FocusScreen, NumberRow, NumberScreen, NumbersScreen, TestScreen;
import 'pitchside_screen.dart' show ChallengeAura, ChallengeRecordScreen;
import 'profile_screen.dart' show EditProfileScreen;
import 'review_screens.dart' show ReviewsScreen;
import 'saved_screen.dart';
import 'training_screens.dart';
import 'upload_screen.dart';
import 'uploads_screen.dart' show UploadsCard;
import 'video_screen.dart';
import 'videos_screen.dart';

/// Home (UX spec v1.1 §6, Stage 2): the same skeleton for every goal.
///
///   greeting  [customise] [bell]
///   [your goal ▾]
///   ONE next action, big          (the goal's first eligible card)
///   up to three supporting cards, each opening one place
///     activities → compact photo cards; real data → visual tiles;
///     utility steps → one-line rows (widgets/visual_cards.dart)
///   anything else you turned on   (Customise)
///
/// What goes where is decided by state/relevance.dart from the goal
/// (state/goal_config.dart), the player's permissions and real data: no card
/// without something real behind it. Fewer, more meaningful things, not all
/// the cards at once. Growth, not time: progress is change, never weeks left.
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
  'road': ('Your academy pathway', 'Your next preparation step, ticked off as you go'),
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
List<String> defaultHomeCards(String? goal) =>
    // From the goal configuration (state/goal_config.dart); no goal yet: the general layout.
    goalConfigs[goal]?.homeDefaults ?? const ['road', 'start', 'week', 'noticed', 'progress', 'challenge', 'clips', 'pitchside'];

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
  /// Stage 7f: the items Home showed last time (to tell which are new).
  Set<String> _shownIds = const {};

  ProgressState? progress;
  ChallengesState? challenges;
  List<FeedPost>? feed;
  GamesState? games;
  FocusState? focus;
  List<FeedPost>? saved;

  /// The player card's settings (the portfolio's videos), Round 7.
  CardState? card;

  /// The first load finished (until then the primary card is a placeholder,
  /// so Home doesn't change its mind while data arrives).
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Everything Home reads, at the same time. Each part may fail on its own
  /// (offline, a slow endpoint): the cards that need it simply don't show.
  /// The goal Home last loaded for. Stage 7d fix: Home stays alive in the tab
  /// stack, so after a goal switch it kept the old goal's data (and the old
  /// plan state), and Improve's Focus and Today never showed.
  String? _loadedGoal;
  String? _loadedCountdown;
  int? _loadedSchedule;

  Future<void> _load() async {
    final api = context.read<AppState>().api;
    _loadedGoal = context.read<AppState>().me?.profile.goal;
    final cd = context.read<AppState>().settings.countdown;
    _loadedCountdown = '${cd?['title']}|${cd?['date']}';
    _loadedSchedule = context.read<AppState>().scheduleVersion;
    Future<T?> get<T>(Future<T> Function() f) async {
      try {
        return await f();
      } catch (_) {
        return null;
      }
    }

    final r = await Future.wait<Object?>([
      get(api.progress),
      get(api.challenges),
      get(api.feed),
      get(api.games),
      get(api.focus),
      get(api.saved),
      get(api.card),
    ]);
    if (!mounted) return;
    setState(() {
      progress = r[0] as ProgressState? ?? progress;
      challenges = r[1] as ChallengesState? ?? challenges;
      final f = r[2] as ({List<FeedPost> posts, bool canPost})?;
      if (f != null) feed = f.posts.take(6).toList();
      games = r[3] as GamesState? ?? games;
      focus = r[4] as FocusState? ?? focus;
      saved = r[5] as List<FeedPost>? ?? saved;
      card = r[6] as CardState? ?? card;
      _loaded = true;
    });
  }

  /// Your week, Your game, On Pitchside and Play, in the goal's order.
  List<Widget> _sections(AppState s, HomePlan plan, _HomeCards cards, String? goal) {
    final b = s.goalCfg?.behaviour;
    final shown = {if (plan.primary != null) plan.primary!};

    // Your week: only when the week has something on it (no empty strips).
    final w = s.week;
    final week = <Widget>[
      if (w != null && plan.football.contains(HomeCard.week) && !plan.starters.contains(HomeCard.week) && w.days.any((d) => d.countdown != null || d.items.any((i) => weekKind(i) != null))) ...[
        BLab('Your week', link: 'My plan', onLink: () => _go(const WeekScreen())),
        WeekStrip(week: w, challengeEnds: challenges?.thisWeek.endsOn, onOpen: () => _go(const WeekScreen())),
      ],
    ];

    // Your game: small tiles; the portfolio as its own card where the goal
    // is about being seen; anything else (team, countdown...) as before.
    final ids = plan.football.where((k) => !shown.contains(k) && k != HomeCard.week).toList();
    final bigPortfolio = ids.contains(HomeCard.portfolio) && s.goalCfg?.card(HomeCard.portfolio) == Prominence.prominent;
    // Stage 7e: the tiles always sit in the same places (Focus, From Pep,
    // Progress, Portfolio...), whatever the goal or a new date does to the
    // ranking. Only which tiles show changes, never where they are.
    // Round 10 (owner: "Customise isn't synced"): the tiles kept a fixed
    // order and ignored the order you set in Customise. Now your order wins
    // when you've set one; otherwise the fixed places stay (Stage 7e).
    final layouts = {for (final e in s.homeLayouts.entries) e.key: HomeLayout.fromJson(e.value)};
    final myOrder = layoutFor(goal, layouts: layouts, legacy: s.settings.homeCards)?.order ?? const <String>[];
    final tileOrder = myOrder.isEmpty
        ? _tileOrder
        : ([..._tileOrder]..sort((x, y) {
            int at(String k) => myOrder.contains(k) ? myOrder.indexOf(k) : 1000 + _tileOrder.indexOf(k);
            return at(x).compareTo(at(y));
          }));
    final tiles = <Widget>[
      for (final k in tileOrder)
        // Explore: Saved takes Progress's place (Stage 7f).
        if (ids.contains(k) && !(bigPortfolio && k == HomeCard.portfolio) && !(goal == 'looking' && k == HomeCard.progress)) ...[cards.mini(k, starter: plan.starters.contains(k))].whereType<Widget>(),
    ];
    // Stage 7f: nothing twice. The focus card at the top already leads into
    // today's session, so the session card doesn't follow it here.
    final carried = plan.primary == HomeCard.focus && cards.focusSession() != null;
    final rest = [for (final k in ids) if (!_tileOrder.contains(k) && k != HomeCard.portfolio && !(carried && k == HomeCard.session)) k];
    final game = <Widget>[
      if (tiles.isNotEmpty || bigPortfolio || rest.isNotEmpty) BLab('Your game', link: 'Customise', onLink: () => _go(const CustomiseHomeScreen())),
      // Dated and team things first (a session, the countdown, your team):
      // they matter more than the tiles.
      if (rest.isNotEmpty) cards.summaries(rest, starters: plan.starters),
      if (bigPortfolio) PortfolioCard(clips: [for (final id in card?.portfolio ?? const <String>[]) ...s.videos.where((v) => v.id == id).take(1)], onTap: () => _go(const PortfolioScreen())),
      if (tiles.isNotEmpty) KeyedSubtree(key: TourKeys.progress, child: MiniGrid(tiles: tiles)),
    ];

    // On Pitchside: the Reels row (only the card in focus plays).
    final pitch = <Widget>[
      if (plan.explore.contains(HomeCard.community) && !shown.contains(HomeCard.community))
        if (feed?.isNotEmpty ?? false)
          ReelsRow(title: 'On Pitchside', posts: feed!, link: 'Feed', onSeeAll: () => widget.onOpenTab(1))
        else ...[
          const BLab('On Pitchside'),
          cards.summaries(const [HomeCard.community], starters: const {HomeCard.community}),
        ],
    ];

    // Play: compact challenge and game cards in a carousel. Only real ones.
    final c = challenges;
    final g = games?.games ?? const <Game>[];
    final playCards = <Widget>[
      if (c != null && plan.explore.contains(HomeCard.challenge) && !shown.contains(HomeCard.challenge))
        AuraCard(
          aura: Modules.challengeAt(0),
          icon: 'trophy',
          image: c.thisWeek.image ?? Modules.photoFor(c.thisWeek.name),
          label: "This week's challenge",
          title: c.thisWeek.name,
          details: [('clock', _endsIn(c.thisWeek.endsOn))],
          onTap: () => _go(ChallengeRecordScreen(challenge: c.thisWeek)),
        ),
      // Never the game already on the top card (Stage 7e: nothing twice).
      if (plan.explore.contains(HomeCard.nearby))
        for (final game in g.where((x) => !(shown.contains(HomeCard.nearby) && x == g.first) && !(shown.contains(HomeCard.game) && x.id == cards.myGame?.id)).take(3))
          CompactGameCard(game: game, onTap: () => _go(GameScreen(game: game))),
      // The fun ones stay in Play even when this week's is the top card.
      if (c != null && (plan.explore.contains(HomeCard.challenge) || shown.contains(HomeCard.challenge)))
        for (final (i, f) in c.fun.take(3).indexed)
          AuraCard(
            aura: Modules.challengeAt(i + 1),
            icon: 'trophy',
            image: Modules.photoFor(f.name),
            label: 'Just for fun',
            title: f.name,
            details: const [('clock', 'Any time')],
            onTap: () => _go(ChallengeRecordScreen.forFun(f, aura: Modules.challengeAt(i + 1))),
          ),
    ];
    final play = <Widget>[
      if (playCards.isNotEmpty) ...[const BLab('Play'), PlayCarousel(cards: playCards)]
      else if (plan.explore.contains(HomeCard.nearby)) ...[const BLab('Play'), cards.summaries(const [HomeCard.nearby], starters: const {HomeCard.nearby})],
    ];

    final order = switch ((goal, b)) {
      ('looking', _) => [pitch, game, play, week],
      ('play', _) || (_, 'fun') => [week, play, pitch, game],
      _ => [week, game, pitch, play],
    };
    return [for (final sec in order) ...sec];
  }

  String _endsIn(DateTime end) {
    final days = end.difference(DateTime.now()).inDays + 1;
    return days <= 1 ? 'Ends today' : 'Ends in $days days';
  }

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening';
  }

  /// The day picked in the week strip (canvas Home: "tap the days"). Today at first.
  DateTime? picked;
  void _pick(DateTime d) => setState(() => picked = d);

  // Stage 7f: cards grow into their page (and shrink back into the card).
  void _go(Widget page) => openPage<void>(context, page).then((_) => _load());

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
    // A new goal since the last load: load again (once, after this frame).
    // Stage 7e: the same for a new countdown day (the card, the order and
    // the tiles all follow it).
    final countdownKey = '${s.settings.countdown?['title']}|${s.settings.countdown?['date']}';
    if (_loaded && (goal != _loadedGoal || countdownKey != _loadedCountdown || s.scheduleVersion != _loadedSchedule)) {
      _loadedGoal = goal;
      _loadedCountdown = countdownKey;
      _loadedSchedule = s.scheduleVersion;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    final level = me?.profile.level;
    final p = progress;
    final tested = p?.tests.isNotEmpty ?? false;
    // Day one (canvas "Home on day one"): no tests and no videos yet.
    final dayOne = !tested && s.videos.isEmpty;
    final ready = s.videos.where((v) => v.status == 'READY').firstOrNull;
    final cfg = s.goalCfg;
    final now = DateTime.now();
    final myGame = games?.games.where((g) => (g.mine || g.interestedByMe) && g.startsAt.isAfter(now)).firstOrNull;

    // What Home puts first (state/relevance.dart, UX spec v1.1 §3, §6):
    // allowed → real → one next action → up to three summaries → the rest.
    final layouts = {for (final e in s.homeLayouts.entries) e.key: HomeLayout.fromJson(e.value)};
    final hurt = const ['pain', 'injured'].contains(s.health?.status ?? s.week?.health);
    // Stage 7g: today's football, for the priority ladder.
    final on = todayFacts(s.week?.days ?? const [], now);
    bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
    final facts = HomeFacts(
      matchToday: on.match,
      teamToday: on.team,
      sessionToday: on.session,
      commitmentSoon: on.soon,
      gameToday: myGame != null && sameDay(myGame.startsAt.toLocal(), now),
      goal: goal,
      roadFinished: s.roadFinishPressed && roadSteps(s, go: const {}).every((x) => x.done),
      level: level,
      playsWith: s.settings.playsWith,
      hasDate: s.dateAhead,
      minor: (me?.profile.age ?? 99) < 18,
      // The server's answer for this player (an under-18 needs the guardian's games yes).
      permissions: {'games': games?.canJoin ?? false},
      dayOne: dayOne,
      trialDate: p?.countdown?.date,
      today: now,
      hasGame: myGame != null,
      hasTeam: s.week != null && nextTeam(s.week!) != null,
      hurt: hurt,
      // Stage 7d: games and events count; a pitch alone isn't something to do.
      hasNearby: games?.games.isNotEmpty ?? false,
      hasSession: s.week != null,
      hasFocus: focus?.focus.isNotEmpty ?? false,
      // Opt-in goals: on when asked for. Improve my game: on unless turned off.
      planOn: cfg?.plan == PlanActivation.optIn
          ? (s.week?.sessionsPerWeek ?? 0) > 0
          : cfg?.id == 'improve' && s.week?.sessionsPerWeek == 0
              ? false
              : null,
      hasFeedback: ready != null,
      newReview: ready != null && s.isNewReview(ready),
      measurements: p?.numbers.length ?? 0,
      videos: s.videos.length,
      saved: saved?.length ?? 0,
      hasChallenge: challenges?.thisWeek != null,
      hasCommunity: feed?.isNotEmpty ?? false,
      layout: layoutFor(goal, layouts: layouts, legacy: s.settings.homeCards),
    );
    final plan = resolveHome(facts);
    final cards = _HomeCards(this, s, myGame: myGame, ready: ready, dayOne: dayOne);
    cards.top = plan.safety ? null : plan.primary;

    final children = <Widget>[
      if (s.offline) const OfflineBanner(),
      // Account and safety notices stand apart from the cards (spec §3).
      const GuardianCard(),
      _top(s, name, welcome: dayOne),
      _GoalPill(goal: goal),
      // Your video's progress: uploading, Pep watching, ready (it changes by itself).
      if (s.queue.active.isNotEmpty || s.videos.any((v) => v.processing) || s.doneToShow != null) const UploadsCard(),
      // One next action.
      // Stage 7f: the placeholder fades into the top card (same slot, same
      // key), instead of cutting over.
      // A new top card (goal or date changed) cross-fades the same way.
      // Stage 7f: Explore has no top card; it opens on Pitchside.
      if (!(_loaded && plan.primary == null && !plan.safety && goal == 'looking'))
      KeyedSubtree(
        key: TourKeys.road,
        child: Reveal(
          loading: !_loaded,
          contentKey: '${plan.safety ? 'safety' : plan.primary ?? 'first-step'}|$goal',
          skeleton: const Skeleton(height: 260, radius: Tk.rCard),
          // Stage 7g: one item in the priority slot. Safety first: pain
          // pauses training everywhere (Home, Pep, My plan, reminders), and
          // the rest card IS the priority.
          child: !_loaded
              ? const SizedBox()
              : plan.safety
                  ? Pressable(
                      onTap: () => _go(const HealthScreen()),
                      child: const SafetyNote('You said something hurts. Rest first: Pep has paused your sessions. Tap to update how you feel.', icon: 'shield'),
                    )
                  : (plan.primary != null ? cards.primary(plan.primary!) : cards.fallback(goal)),
        ),
      ),
      // Round 7: the sections under the top card, in a fixed shape. The
      // goal only decides which sits higher (widgets/home_parts.dart).
      if (_loaded) ..._sections(s, plan, cards, goal),
    ];
    // What each item is, for its key: its own key, a heading's words, or
    // its kind (numbered when there are several of a kind).
    final seen = <String, int>{};
    final ids = [
      for (final c in children)
        (() {
          final base = c.key != null ? '${c.key}' : (c is BLab ? 'BLab:${c.text}' : '${c.runtimeType}');
          final n = seen[base] = (seen[base] ?? -1) + 1;
          return '$base#$n';
        })(),
    ];
    if (_loaded) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _shownIds = ids.toSet());
    }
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
              // One spacing rule (Stage 7c): a heading sits 10 under the
              // section before it plus its own 10 (so 28 between sections),
              // and its content 10 under it; cards in a section 12 apart.
              // Stage 7f: every item keeps a stable key (what it is, not
              // where it is), so when the goal or layout changes the items
              // that stay keep their state and place (a playing reel keeps
              // playing) and only new ones animate in.
              for (final (i, c) in children.indexed)
                KeyedSubtree(
                  key: ValueKey(ids[i]),
                  child: SettleIn(
                    animate: _shownIds.isNotEmpty && !_shownIds.contains(ids[i]),
                    child: Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : (c is BLab ? 18 : (children[i - 1] is BLab ? 10 : 12))),
                      child: FadeInUp(index: i, child: c),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Every Home card in two sizes (UX spec v1.1 §6): the big one when it's the
/// next action, and a one-line summary that opens one place. Both read the
/// same data; there's one card per thing, never two (Pep noticed and reviews
/// are one "latest feedback" card; numbers and progress are one "progress").
class _HomeCards {
  _HomeCards(this.h, this.s, {required this.myGame, required this.ready, required this.dayOne});

  final _HomeScreenState h;
  final AppState s;
  final Game? myGame;
  final Video? ready;
  final bool dayOne;

  /// Stage 7g RULE "nothing twice": the card in the priority slot. Your game
  /// never repeats what it shows (the same match, training, game or
  /// session), in any form: photo card, row or tile.
  String? top;

  /// Your team's football (a match or team training) belongs to the team
  /// card; when that card is the priority, nothing else may show it.
  bool _teamOnTop(WeekItem it) => (top == HomeCard.team) && (it.kind == 'team' || it.kind == 'match');

  /// The item the priority card is about, when it's one of the week's items.
  WeekItem? get _topItem => switch (top) {
        HomeCard.team => s.week == null ? null : nextTeam(s.week!)?.$2,
        HomeCard.session => s.week == null ? null : _todayItem(s.week!).$1,
        HomeCard.focus => focusSession(),
        _ => null,
      };
  bool _onTop(WeekItem it) => _teamOnTop(it) || (_topItem?.id == it.id);

  BuildContext get context => h.context;
  void _go(Widget page) => h._go(page);
  void _tab(int i) => h.widget.onOpenTab(i);

  Map<String, VoidCallback> get _roadGo => {
        'profile': () => _go(const EditProfileScreen(tab: 'football')),
        'about': () => _go(const EditProfileScreen()),
        // Get discovered: preview (Me shows the card) and share, any time.
        'preview': () => _tab(3),
        'share': () => _go(const ShareCardScreen()),
        'test': () => _go(const FocusScreen()),
        'clip': () => openUpload(context),
        'skills': () => _tab(3),
        'week': () => _go(const WeekScreen()),
      };

  /// The big card for the one next action.
  /// Today's Pep session, not done yet, while it isn't a rest or a hurt day:
  /// the session the focus card leads into (Stage 7f).
  WeekItem? focusSession() {
    final w = s.week;
    if (w == null || const ['pain', 'injured'].contains(s.health?.status ?? w.health)) return null;
    final it = w.todayDay?.items.where((i) => i.kind == 'pep' && i.mode != 'rest' && i.status != 'done').firstOrNull;
    return it;
  }

  Widget primary(String card) {
    final p = h.progress;
    switch (card) {
      case HomeCard.trial: {
        // Round 3 (owner's pick, Trial C): the compact aura card with a ring.
        final c = p!.countdown!;
        return TrialCard(title: c.title, date: c.date, daysLeft: c.daysLeft, onTap: () => showCountdownSheet(context));
      }
      case HomeCard.game: {
        return _NextGameHero(game: myGame!, label: 'YOUR NEXT GAME');
      }
      case HomeCard.nearby: {
        final g = h.games!;
        if (g.games.isNotEmpty) return _NextGameHero(game: g.games.first, label: 'GAME NEAR YOU');
        // The nearest pitch as a photo card; the next two as rows under it.
        final first = g.places.first;
        final more = g.places.skip(1).take(2).toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BLab('Pitches near you', link: 'Pitchside', onLink: () => _tab(1)),
          PhotoActivityCard(
            photo: Modules.photos['pitch'],
            height: 200,
            eyebrow: 'Pitch near you',
            title: first.name,
            details: [
              if (first.town.isNotEmpty) ('pin', first.town),
              if (first.surface.isNotEmpty) ('ball', first.surface),
            ],
            actionLabel: 'Games at this pitch',
            onTap: () => _go(PitchGamesScreen(pitchId: first.id)),
          ),
          if (more.isNotEmpty) ...[
            const SizedBox(height: 10),
            Panel(flat: true, 
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(children: [
                for (final (i, pl) in more.indexed)
                  BRow(
                    icon: 'pin',
                    iconColor: Tk.blue,
                    title: pl.name,
                    sub: [pl.town, pl.surface].where((x) => x.isNotEmpty).join(' · '),
                    divider: i < more.length - 1,
                    onTap: () => _go(PitchGamesScreen(pitchId: pl.id)),
                  ),
              ]),
            ),
          ],
        ]);
      }
      case HomeCard.session: {
        return TodayHero(week: s.week!);
      }
      case HomeCard.team: {
        final (d, i) = nextTeam(s.week!)!;
        return TodayHero(week: s.week!, team: (d, i));
      }
      case HomeCard.focus: {
        final f = h.focus!.focus.first;
        // Stage 7f: today's Pep session trains this focus, so the top card
        // carries it (and Your game doesn't show it again): play starts it.
        final today = focusSession();
        return _FocusHero(
          item: f,
          session: today,
          onTap: today == null ? () => _go(const FocusScreen()) : () => _go(SessionScreen(sessionKey: today.id)),
        );
      }
      case HomeCard.week: {
        return WeekCard(week: s.week!, picked: h.picked, onPick: h._pick);
      }
      case HomeCard.pathway: {
        return ScoutRoad(compact: true, go: _roadGo, onFinish: () => context.read<AppState>().finishRoad());
      }
      case HomeCard.feedback: {
        // "Review ready" in Pep's violet, with the video's own thumbnail (or
        // Pep's eye when it has none): the original "New from Pep" card.
        final v = ready!;
        return AuraCard(
          aura: Aura.pep,
          big: true,
          image: v.thumbnailUrl,
          icon: 'pep',
          label: s.isNewReview(v) ? 'Review ready' : 'Latest from Pep',
          title: v.displayTitle,
          // Stage 7f: Pep's line under the title, and one full-width
          // button at the bottom, like "Film your go" on the challenge.
          sub: v.reviewNote ?? 'I watched it. Your tips are ready.',
          body: WideCardButton('Check it out', onTap: () => _go(VideoScreen(videoId: v.id))),
          onTap: () => _go(VideoScreen(videoId: v.id)),
        );
      }
      case HomeCard.progress: {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BLab('Your progress', link: 'See all', onLink: () => _go(const NumbersScreen())),
          Panel(
            flat: true,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(children: [
              for (final (i, n) in p!.numbers.take(3).indexed)
                NumberRow(n: n, divider: i < p.numbers.take(3).length - 1, onTap: () => _go(NumberScreen(n: n))),
            ]),
          ),
        ]);
      }
      case HomeCard.challenge: {
        // Stage 7f: the top card is always a Feature, the big size.
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: CardSize.feature),
          child: ChallengeAura(
            challenge: h.challenges!.thisWeek,
            label: 'Challenge of the week',
            big: true,
            wide: true,
            onTap: () => _go(ChallengeRecordScreen(challenge: h.challenges!.thisWeek)),
          ),
        );
      }
      case HomeCard.community: {
        return ReelsRow(title: 'Worth a watch', posts: h.feed!, onSeeAll: () => _tab(1));
      }
      case HomeCard.saved: {
        return ReelsRow(title: 'Saved', posts: h.saved!, isFeed: false, onSeeAll: () => _go(const SavedScreen()));
      }
      case HomeCard.videos: {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BLab('Your videos', link: 'See all', onLink: () => _go(const VideosScreen())),
          const _LatestClips(),
        ]);
      }
      case HomeCard.pepIntro: {
        return BPepNote(
          mood: PepMood.excited,
          title: "Hi, I'm Pep",
          text: "I'm here when you want me: a warm-up, a look at one of your videos, or a plan. Tap to see what I can do.",
          onTap: () => _tab(2),
        );
      }
      default: {
        return summaries([card]);
      }
    }
  }

  /// When nothing is ready to be the next action: one useful step that
  /// needs no data (spec §14 "New, no footage").
  Widget fallback(String? goal) {
    if (goal == null) return PepOffer(onTap: () => _go(const EditProfileScreen(tab: 'where')));
    // Stage 7d: the lead with no history yet is the goal's own first step,
    // not Pitchside for everyone (that read as "Home is empty").
    final b = s.goalCfg?.behaviour;
    if (goal == 'improve' || const ['better', 'push', 'school', 'academy', 'standout'].contains(b)) {
      return PhotoActivityCard(
        photo: Modules.photos['training'],
        height: CardSize.feature,
        eyebrow: 'First step',
        title: 'Show Pep how you play',
        details: const [('camera', 'Send one short video'), ('target', 'Pep picks your focus')],
        icon: 'camera',
        actionLabel: 'Send a video',
        onTap: () => openUpload(context, review: true),
      );
    }
    if (goal == 'play' || b == 'fun') {
      return PhotoActivityCard(
        photo: Modules.photos['pitch'],
        height: CardSize.feature,
        eyebrow: 'First step',
        title: 'Find your game',
        details: const [('pin', 'Games and pitches near you'), ('trophy', 'Challenges to try')],
        icon: 'pin',
        actionLabel: 'Open Pitchside',
        onTap: () => _tab(1),
      );
    }
    return PhotoActivityCard(
      photo: Modules.photos['match'],
      height: CardSize.feature,
      eyebrow: 'Pitchside',
      title: 'Have a look on Pitchside',
      details: const [('play', 'Videos from players your age'), ('trophy', 'Challenges')],
      icon: 'play',
      actionLabel: 'Open Pitchside',
      onTap: () => _tab(1),
    );
  }

  /// The supporting cards, in the order relevance gave them, each in the look
  /// its content earns (widgets/visual_cards.dart): something to go and do is
  /// a compact photo card; something with real data to draw is a visual tile
  /// (two to a row); a utility step stays a one-line row. Same cards, same
  /// order, same places they open: only how loud each one looks changes.
  Widget summaries(List<String> ids, {Set<String> starters = const {}}) {
    final blocks = <Widget>[];
    final tiles = <Widget Function(bool wide)>[];
    final rows = <({String icon, Color colour, String title, String sub, VoidCallback go})>[];
    void flushTiles() {
      if (tiles.isNotEmpty) blocks.add(TileGrid(tiles: [...tiles]));
      tiles.clear();
    }

    void flushRows() {
      if (rows.isNotEmpty) blocks.add(_rows([...rows]));
      rows.clear();
    }

    for (final id in ids) {
      // No history yet: the starter, as a tile (your football) or a row.
      if (starters.contains(id)) {
        final st = _starterTile(id);
        if (st != null) {
          flushRows();
          tiles.add(st);
          continue;
        }
        final sr = _starterRow(id);
        if (sr != null) {
          flushTiles();
          rows.add(sr);
        }
        continue;
      }
      final photo = _photoCard(id);
      if (photo != null) {
        flushTiles();
        flushRows();
        blocks.add(photo);
        continue;
      }
      final tile = _tile(id);
      if (tile != null) {
        flushRows();
        tiles.add(tile);
        continue;
      }
      final row = _summary(id);
      if (row != null) {
        flushTiles();
        rows.add(row);
      }
    }
    flushTiles();
    flushRows();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, b) in blocks.indexed) ...[if (i > 0) SizedBox(height: b is ReelsRow ? 18 : 12), b],
    ]);
  }

  /// One-line rows in one panel: icon, what it is, the one detail that
  /// matters, and where it opens.
  Widget _rows(List<({String icon, Color colour, String title, String sub, VoidCallback go})> rows) => Panel(flat: true, 
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(children: [
          for (final (i, r) in rows.indexed)
            BRow(
              icon: r.icon,
              iconColor: r.colour,
              title: r.title,
              sub: r.sub,
              chevron: true,
              divider: i < rows.length - 1,
              onTap: r.go,
            ),
        ]),
      );

  /// Supporting activities as compact photo cards (or null: not one of those,
  /// or nothing to show, and the row takes over).
  Widget? _photoCard(String id) {
    switch (id) {
      case HomeCard.session: {
        final w = s.week;
        if (w == null) return null;
        // Resting, a rest day or nothing planned: the plain row says so.
        if (const ['pain', 'injured'].contains(s.health?.status ?? w.health)) return null;
        final (today, kind) = _todayItem(w);
        WeekItem? item = today;
        WeekDay? day = w.todayDay;
        // Today belongs to the team: their card says so, this one shows Pep's
        // next session instead of the same training twice.
        if (kind == 'team') {
          final n = w.nextSession;
          item = n?.$2;
          day = n?.$1;
        }
        final it = item;
        if (it == null || it.kind == 'rest' || it.mode == 'rest' || it.kind == 'team' || _onTop(it)) return null;
        final isToday = day?.isToday ?? true;
        final done = it.status == 'done';
        final when = isToday ? 'Today' : DateFormat('EEEE').format(day!.date);
        final (eyebrow, photo, VoidCallback open) = switch (it.kind) {
          'test' => ('Pep test', Modules.photos['training']!, () => _go(TestScreen(drill: it.drill ?? '', name: it.title))),
          'match' => ('Match day', Modules.photos['match']!, () => openUpload(context)),
          _ => (done ? 'Done today' : (isToday ? 'Today' : 'Next session'), Modules.photoFor(it.title), () => _go(SessionScreen(sessionKey: it.id))),
        };
        return PhotoActivityCard(
          photo: photo,
          eyebrow: eyebrow,
          title: it.title,
          details: [
            ('calendar', when),
            if (it.durationMin != null) ('clock', '${it.durationMin} min'),
          ],
          icon: done ? 'check' : (it.kind == 'match' ? 'camera' : 'play'),
          actionLabel: it.kind == 'match' ? 'Film it' : 'Start',
          onTap: open,
        );
      }
      case HomeCard.team: {
        final t = s.week == null ? null : nextTeam(s.week!);
        if (t == null) return null;
        // Hurt: the team's day stays visible, but quietly, as a row.
        if (const ['pain', 'injured'].contains(s.health?.status ?? s.week!.health)) return null;
        final match = t.$2.kind == 'match';
        return PhotoActivityCard(
          photo: Modules.photos[match ? 'match' : 'team'],
          eyebrow: match ? 'Your next match' : 'Team training',
          title: t.$2.title,
          details: [('calendar', teamWhen(t.$1, t.$2))],
          actionLabel: 'See my week',
          onTap: () => _go(const WeekScreen()),
        );
      }
      case HomeCard.game: {
        final g = myGame;
        if (g == null) return null;
        return PhotoActivityCard(
          photo: Modules.photos['pitch'],
          eyebrow: 'Your next game',
          title: g.title,
          details: [('calendar', gameWhen(g.startsAt)), ('users', '${g.players} players')],
          actionLabel: 'Open the game',
          onTap: () => _go(GameScreen(game: g)),
        );
      }
      case HomeCard.nearby: {
        final g = h.games;
        if (g == null) return null;
        // Stage 7d: a game to go to, never just a pitch.
        final game = g.games.where((x) => x.id != myGame?.id).firstOrNull;
        if (game == null) return null;
        final n = g.games.length;
        return PhotoActivityCard(
          photo: Modules.photos['pitch'],
          eyebrow: 'Game near you',
          title: game.title,
          details: [
            ('calendar', gameWhen(game.startsAt)),
            if (n > 1) ('pin', '$n games near you'),
          ],
          actionLabel: 'Open the game',
          onTap: () => _go(GameScreen(game: game)),
        );
      }
      case HomeCard.challenge: {
        final c = h.challenges?.thisWeek;
        if (c == null) return null;
        return ChallengeAura(challenge: c, label: "This week's challenge", onTap: () => _go(ChallengeRecordScreen(challenge: c)));
      }
      case HomeCard.community: {
        // Worth a watch: a Reels-style row straight on the page.
        final f = h.feed;
        if (f == null || f.isEmpty) return null;
        return ReelsRow(title: 'Trending on Pitchside', posts: f, link: 'Feed', onSeeAll: () => _tab(1));
      }
    }
    return null;
  }

  /// Supporting cards that open one of the player's own places: two to a
  /// row as short tiles, or wide (alone on a row) with one small, real tag.
  /// Null: the row takes over.
  Widget Function(bool wide)? _tile(String id) {
    final p = h.progress;
    switch (id) {
      case HomeCard.focus: {
        final f = h.focus?.focus.firstOrNull;
        if (f == null) return null;
        final trend = f.state != 'measured' ? null : switch (f.trend) { 'growing' => 'Growing', 'steady' => 'Steady', 'dipping' => 'Dipping', _ => null };
        return (wide) => VisualTile(
              wide: wide,
              compact: !wide,
              icon: 'target',
              colour: VisualTile.focus,
              eyebrow: 'Working on',
              title: 'Your focus',
              sub: '',
              tag: trend,
              onTap: () => _go(const FocusScreen()),
            );
      }
      case HomeCard.progress: {
        final n = p?.numbers.firstOrNull;
        if (n == null) return null;
        final baseline = n.results.length < 2;
        return (wide) => VisualTile(
              wide: wide,
              compact: !wide,
              icon: 'chart',
              colour: VisualTile.progress,
              eyebrow: baseline ? 'Baseline' : 'Latest',
              title: 'Your progress',
              sub: '',
              tag: baseline ? null : n.change,
              tagColour: n.better ? Tk.green : Tk.stone,
              onTap: () => _go(const NumbersScreen()),
            );
      }
      case HomeCard.feedback: {
        final v = ready;
        if (v == null) return null;
        return (wide) => VisualTile(
              wide: wide,
              compact: !wide,
              icon: 'pep',
              colour: VisualTile.feedback,
              // Pep's own card: his face, in his colour.
              pep: s.isNewReview(v) ? PepMood.excited : PepMood.happy,
              eyebrow: s.isNewReview(v) ? 'Review ready' : 'Reviewed',
              title: 'Latest from Pep',
              sub: '',
              onTap: () => _go(VideoScreen(videoId: v.id)),
            );
      }
      case HomeCard.week: {
        final w = s.week;
        if (w == null) return null;
        final pep = [for (final d in w.days) ...d.items.where((i) => i.isPep && i.mode != 'rest')];
        final done = pep.where((i) => i.status == 'done').length;
        return (wide) => VisualTile(
              wide: wide,
              compact: !wide,
              icon: 'calendar',
              colour: VisualTile.plan,
              eyebrow: 'This week',
              title: 'Your plan',
              sub: '',
              tag: pep.isEmpty ? null : '$done / ${pep.length}',
              onTap: () => _go(const WeekScreen()),
            );
      }
      case HomeCard.trial: {
        final c = p?.countdown;
        if (c == null) return null;
        return (wide) => VisualTile(
              wide: wide,
              compact: !wide,
              // The trial's own icon and colour, everywhere (Kinds).
              icon: Kinds.icon('trial'),
              colour: Kinds.trial,
              eyebrow: 'Your trial',
              title: c.title,
              sub: '',
              tag: c.daysLeft == 0 ? 'Today' : (c.daysLeft == 1 ? '1 day' : '${c.daysLeft} days'),
              onTap: () => showCountdownSheet(context),
            );
      }
      case HomeCard.saved: {
        final f = h.saved;
        if (f == null || f.isEmpty) return null;
        return (wide) => VisualTile(
              wide: wide,
              compact: !wide,
              icon: 'bookmark',
              colour: VisualTile.dates,
              eyebrow: 'Saved',
              title: 'Saved',
              sub: '',
              tag: '${f.length}',
              onTap: () => _go(const SavedScreen()),
            );
      }
      case HomeCard.videos: {
        final v = s.videos.firstOrNull;
        if (v == null) return null;
        return (wide) => VisualTile(
              wide: wide,
              compact: !wide,
              icon: 'clip',
              colour: VisualTile.videos,
              eyebrow: 'Your videos',
              title: 'Your videos',
              sub: '',
              onTap: () => _go(const VideosScreen()),
            );
      }
    }
    return null;
  }

  /// Round 7: Your game's small tiles. One short value each ("2 skills",
  /// "1 video", "0.5 s faster", "3 videos"); a starter says what to do.
  /// Null: this card isn't a tile (team, countdown...: shown as before).
  Widget? mini(String id, {bool starter = false}) {
    final p = h.progress;
    String n(int x, String one, [String? many]) => '$x ${x == 1 ? one : (many ?? '${one}s')}';
    switch (id) {
      case HomeCard.focus:
        final f = h.focus?.focus ?? const [];
        return MiniTile(icon: 'target', colour: VisualTile.focus, label: 'Focus', value: starter || f.isEmpty ? 'After a video' : n(f.length, 'skill'), onTap: () => _go(const FocusScreen()));
      case HomeCard.feedback:
        final done = s.videos.where((v) => v.status == 'READY' && v.reviewNote != null).length;
        return MiniTile(
          icon: 'pep',
          colour: VisualTile.feedback,
          label: 'From Pep',
          value: starter || ready == null ? 'Send a video' : n(done == 0 ? 1 : done, 'video'),
          fresh: ready != null && s.isNewReview(ready!),
          onTap: starter || ready == null ? () => openUpload(context, review: true) : () => _go(const ReviewsScreen()),
        );
      case HomeCard.progress:
        final x = p?.numbers.firstOrNull;
        return MiniTile(
          icon: 'chart',
          colour: VisualTile.progress,
          label: 'Progress',
          value: starter || x == null ? 'Do a test' : (x.results.length < 2 ? '${x.show(x.latest)}${x.unit.isEmpty ? '' : ' ${x.unit}'}' : x.change),
          onTap: () => _go(starter || x == null ? const FocusScreen() : const NumbersScreen()),
        );
      case HomeCard.portfolio:
        final k = h.card?.portfolio.length ?? 0;
        return MiniTile(icon: 'portfolio', colour: Tk.blue, label: 'Portfolio', value: k == 0 ? 'Pick videos' : n(k, 'video'), onTap: () => _go(const PortfolioScreen()));
      case HomeCard.videos:
        final k = s.videos.length;
        return MiniTile(icon: 'clip', colour: VisualTile.videos, label: 'Videos', value: k == 0 ? 'Add one' : n(k, 'video'), onTap: k == 0 ? () => openUpload(context) : () => _go(const VideosScreen()));
      case HomeCard.saved:
        final k = h.saved?.length ?? 0;
        if (k == 0 && !starter) return null;
        return MiniTile(icon: 'bookmark', colour: VisualTile.dates, label: 'Saved', value: k == 0 ? 'Save from the feed' : n(k, 'video'), onTap: () => _go(const SavedScreen()));
    }
    return null;
  }

  /// Stage 7d STARTER STATES: a card with no history yet, as one action
  /// that begins it. Never a made-up result, session or game.
  Widget Function(bool wide)? _starterTile(String id) {
    Widget Function(bool) t(String icon, Color colour, String eyebrow, String title, VoidCallback go, {PepMood? pep}) =>
        (wide) => VisualTile(wide: wide, compact: !wide, icon: icon, colour: colour, pep: pep, eyebrow: eyebrow, title: title, sub: '', tag: 'Start', onTap: go);
    switch (id) {
      case HomeCard.feedback:
        return t('camera', VisualTile.feedback, 'Pep watches', 'Send Pep a video', () => openUpload(context, review: true), pep: PepMood.asking);
      case HomeCard.videos:
        return t('clip', VisualTile.videos, 'Your videos', 'Add your first video', () => openUpload(context));
      case HomeCard.progress:
        return t('chart', VisualTile.progress, 'Your progress', 'Do a timed test', () => _go(const FocusScreen()));
      case HomeCard.portfolio:
        return t('portfolio', VisualTile.focus, 'Portfolio', 'Pick your best videos', () => _go(const PortfolioScreen()));
      case HomeCard.focus:
        return t('target', VisualTile.focus, 'Your focus', 'Picked from your video', () => openUpload(context, review: true));
      case HomeCard.week:
        // The plan offer (opt-in goals): asking turns it on, never by itself.
        return t('calendar', VisualTile.plan, 'Optional', 'Want a training plan?', () => setPlan(context, on: true));
    }
    return null;
  }

  ({String icon, Color colour, String title, String sub, VoidCallback go})? _starterRow(String id) => switch (id) {
        HomeCard.community => (icon: 'pitch', colour: Tk.blue, title: 'Pitchside', sub: 'See what other players are posting', go: () => _tab(1)),
        HomeCard.nearby => (icon: 'pin', colour: Tk.blue, title: 'Games near you', sub: 'None coming up yet', go: () => _tab(1)),
        _ => null,
      };

  ({String icon, Color colour, String title, String sub, VoidCallback go})? _summary(String id) {
    final p = h.progress;
    final a = context.accent.main;
    switch (id) {
      case HomeCard.trial: {
        final c = p?.countdown;
        // Trial-ready with no date yet: make adding one easy to find.
        if (c == null) {
          return (icon: Kinds.icon('trial'), colour: Kinds.trial, title: 'Add your trial date', sub: 'Pep plans your preparation around it', go: () => showCountdownSheet(context));
        }
        return (icon: Kinds.icon('trial'), colour: Kinds.trial, title: c.title, sub: c.daysLeft == 0 ? "It's today" : '${c.daysLeft} days to go', go: () => showCountdownSheet(context));
      }
      case HomeCard.team: {
        final t = s.week == null ? null : nextTeam(s.week!);
        if (t == null) return null;
        return (icon: 'users', colour: Tk.blue, title: t.$2.title, sub: teamWhen(t.$1, t.$2), go: () => _go(const WeekScreen()));
      }
      case HomeCard.game: {
        final g = myGame;
        if (g == null) return null;
        return (icon: 'users', colour: Tk.blue, title: g.title, sub: gameWhen(g.startsAt), go: () => _go(GameScreen(game: g)));
      }
      case HomeCard.nearby: {
        final g = h.games;
        if (g == null) return null;
        final n = g.games.length;
        return (icon: 'pin', colour: Tk.blue, title: 'Games near you', sub: n == 0 ? 'None coming up yet' : '$n coming up', go: () => _tab(1));
      }
      case HomeCard.session: {
        final w = s.week;
        if (w == null) return null;
        final hurt = const ['pain', 'injured'].contains(s.health?.status ?? w.health);
        final (item, kind) = _todayItem(w);
        // A match or team training is the team card's (never twice), and
        // anything the priority card already shows stays there.
        if (item != null && (item.kind == 'team' || item.kind == 'match' || _onTop(item))) return null;
        final rest = item == null || kind == 'rest' || item.mode == 'rest';
        return (
          icon: rest ? Kinds.icon('rest') : Kinds.icon('pep'),
          colour: rest ? Kinds.rest : Kinds.pep,
          title: item == null ? 'Plan your week' : rest ? (hurt ? 'Resting' : 'Rest day') : item.title,
          sub: item == null
              ? 'Pep fits sessions around your football'
              : rest
                  ? (hurt ? 'Sessions paused until you feel better' : 'A light stretch if you like')
                  : 'Today${item.durationMin != null ? ' · ${item.durationMin} min' : ''}',
          go: () => _go(item == null ? const WeekScreen() : const SessionsScreen()),
        );
      }
      case HomeCard.focus: {
        final f = h.focus?.focus.firstOrNull;
        if (f == null) return null;
        return (icon: 'target', colour: a, title: 'Focus: ${f.name}', sub: f.trendWords, go: () => _go(const FocusScreen()));
      }
      case HomeCard.week: {
        final w = s.week;
        if (w == null) return null;
        final pep = [for (final d in w.days) ...d.items.where((i) => i.isPep)];
        final done = pep.where((i) => i.status == 'done').length;
        return (icon: 'calendar', colour: Tk.green, title: 'This week', sub: '$done of ${pep.length} ${pep.length == 1 ? 'session' : 'sessions'} done', go: () => _go(const WeekScreen()));
      }
      case HomeCard.pathway: {
        final next = roadSteps(s, go: _roadGo).where((x) => !x.done).firstOrNull;
        return (
          icon: 'flag',
          colour: a,
          title: 'Next profile step',
          sub: next?.title ?? 'All steps done',
          go: next?.go ?? () => _tab(2),
        );
      }
      case HomeCard.feedback: {
        final v = ready;
        if (v == null) return null;
        return (icon: 'pep', colour: Tk.pep, title: 'Latest from Pep', sub: v.reviewNote ?? v.displayTitle, go: () => _go(VideoScreen(videoId: v.id)));
      }
      case HomeCard.progress: {
        final n = p?.numbers.firstOrNull;
        if (n == null) return null;
        return (
          icon: 'chart',
          colour: a,
          title: 'Your progress',
          sub: '${n.label}: ${_num(n.latest)}${n.unit.isEmpty ? '' : ' ${n.unit}'}',
          go: () => _go(const NumbersScreen()),
        );
      }
      case HomeCard.portfolio: {
        return (icon: 'portfolio', colour: a, title: 'Portfolio', sub: 'Pick up to 6 videos for your card', go: () => _tab(3));
      }
      case HomeCard.challenge: {
        final c = h.challenges?.thisWeek;
        if (c == null) return null;
        return (icon: 'trophy', colour: Tk.orange, title: c.name, sub: "This week's challenge", go: () => _go(ChallengeRecordScreen(challenge: c)));
      }
      case HomeCard.community: {
        final f = h.feed;
        if (f == null || f.isEmpty) return null;
        return (icon: 'pitch', colour: Tk.blue, title: 'Worth a watch', sub: 'New videos on Pitchside', go: () => _tab(1));
      }
      case HomeCard.saved: {
        final f = h.saved;
        if (f == null || f.isEmpty) return null;
        return (
          icon: 'bookmark',
          colour: Tk.gold,
          title: 'Saved',
          sub: '${f.length} saved ${f.length == 1 ? 'video' : 'videos'}',
          go: () => _go(const SavedScreen()),
        );
      }
      case HomeCard.videos: {
        final v = s.videos.firstOrNull;
        if (v == null) return null;
        return (icon: 'clip', colour: Tk.stone, title: 'Your videos', sub: v.displayTitle, go: () => _go(const VideosScreen()));
      }
      case HomeCard.pepIntro: {
        return (icon: 'pep', colour: Tk.pep, title: 'Meet Pep', sub: 'What Pep can do for you', go: () => _tab(2));
      }
    }
    return null;
  }

  static String _num(num? x) => x == null ? '–' : (x == x.roundToDouble() ? x.toStringAsFixed(0) : x.toStringAsFixed(2));

  /// Explorers and Casual players: the top video near you, big.
}

/// The skill being worked on, as the next action (Steady, Trial-ready).
class _FocusHero extends StatelessWidget {
  const _FocusHero({required this.item, required this.onTap, this.session});

  final AreaLine item;
  final VoidCallback onTap;

  /// Today's Pep session for this focus, when there is one.
  final WeekItem? session;

  // Round 7: the focus on a photo, like every other top card. Stage 7f: a
  // Feature card (the big size, as the game and today cards), and with
  // today's session folded in: one card, not two of the same thing.
  @override
  Widget build(BuildContext context) => PhotoActivityCard(
        photo: Modules.photoFor(item.name),
        height: CardSize.feature,
        eyebrow: session == null ? "THIS WEEK'S FOCUS" : "TODAY · THIS WEEK'S FOCUS",
        title: item.name,
        details: [
          if (session != null) ('clock', '${session!.durationMin ?? 30} min session'),
          ('chart', item.trendWords),
        ],
        icon: 'play',
        actionLabel: session == null ? 'Open my focus' : "Start today's session",
        onTap: onTap,
      );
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

  // Same names, icons and colours as every other goal picker (state/goal_config.dart).
  static final goals = {for (final g in goalConfigs.values) g.id: (g.label, g.icon, g.colour)};

  @override
  State<_GoalPill> createState() => _GoalPillState();
}

class _GoalPillState extends State<_GoalPill> {
  final _key = GlobalKey();
  static final goals = _GoalPill.goals;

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
  const TodayHero({super.key, required this.week, this.team});

  final Week week;

  /// Push mode: the team's next training or match instead of today's session.
  final (WeekDay, WeekItem)? team;

  @override
  Widget build(BuildContext context) {
    final (item, kind) = team != null ? (team!.$2, team!.$2.kind) : _todayItem(week);
    void go(Widget p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => p));
    if (team != null) return _teamCard(context, team!.$1, team!.$2, () => go(const WeekScreen()));
    // Canvas "Today card states": rest day (night sky, a light stretch) and
    // no plan yet (Pep's violet: let's plan your week). Same size and layout
    // as the photo cards, so Home never jumps.
    final hurt = const ['pain', 'injured'].contains(context.watch<AppState>().health?.status ?? week.health);
    if (hurt && team == null) return _resting(context, () => go(const HealthScreen()));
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
            height: CardSize.feature,
            child: Stack(fit: StackFit.expand, children: [
              Parallax(child: Image.asset(photo, fit: BoxFit.cover)),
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

extension on TodayHero {
  /// In pain or injured: no session, no stretch, just rest and who to tell.
  Widget _resting(BuildContext context, VoidCallback open) => Semantics(
        button: true,
        label: 'Resting: sessions paused',
        child: Pressable(
          onTap: open,
          child: Container(
            constraints: const BoxConstraints(minHeight: 220),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Tk.rCard),
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF141B46), Color(0xFF2B2466), Color(0xFF4A3180)]),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('TODAY', style: TType.eyebrow.copyWith(color: Colors.white70))),
                const _Moon(),
              ]),
              const SizedBox(height: 28),
              const Text('Resting', style: TextStyle(fontFamily: TType.display, fontSize: 30, height: 1.05, fontWeight: FontWeight.w600, color: Colors.white)),
              const SizedBox(height: 8),
              const Text('Your sessions are paused until you feel better. If it still hurts, see a doctor or physio, and tell an adult or your coach.',
                  style: TextStyle(fontSize: 14, height: 1.4, color: Color(0xE6FFFFFF))),
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                const Expanded(child: IconDetail('heart', 'Tell Pep when it feels better', color: Colors.white, size: 13.5)),
                GlassButton(icon: 'chevron', label: 'How I feel', size: 52, onTap: open),
              ]),
            ]),
          ),
        ),
      );

  /// The team's next commitment, in the same photo card as Today, so Home
  /// keeps one look. Pep's line says how the plan fits around it; there's no
  /// line-up, result or match management here (Phase 1).
  Widget _teamCard(BuildContext context, WeekDay d, WeekItem item, VoidCallback open) {
    final match = item.kind == 'match';
    final label = match ? 'Your next match' : 'Team training';
    return Semantics(
      button: true,
      label: '$label: ${item.title}, ${teamWhen(d, item)}',
      child: Pressable(
        onTap: open,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Tk.rCard),
          child: SizedBox(
            height: CardSize.feature,
            child: Stack(fit: StackFit.expand, children: [
              Parallax(child: Image.asset(Modules.photos[match ? 'match' : 'training']!, fit: BoxFit.cover)),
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
                      Wrap(spacing: 14, runSpacing: 4, children: [
                        IconDetail('calendar', teamWhen(d, item), color: Colors.white, size: 13.5),
                        // Stage 7g: on match day itself, a line about today, not "the day before".
                        IconDetail('pep', !match ? 'Pep plans around it' : (d.isToday ? 'Film it for Pep' : 'Pep keeps the day before light'), color: Colors.white, size: 13.5),
                      ]),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  GlassButton(icon: 'chevron', label: 'See my week', size: 58, onTap: open),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The team's next training or match still to come this week (from the team
/// days and match day the player gave Pep), or null.
(WeekDay, WeekItem)? nextTeam(Week w, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  for (final d in w.days) {
    if (DateUtils.dateOnly(d.date).isBefore(today) && !d.isToday) continue;
    final t = d.items.where((i) => (i.kind == 'team' || i.kind == 'match') && i.status != 'done' && i.status != 'skipped').firstOrNull;
    if (t != null) return (d, t);
  }
  return null;
}

/// "Today · 17:00", "Sat 5 Dec · 10:00".
String teamWhen(WeekDay d, WeekItem i) => [d.isToday ? 'Today' : DateFormat('EEE d MMM').format(d.date), if (i.time != null) i.time!].join(' · ');

/// Casual players: the next game near you, as the big card (canvas HCasual "NEXT GAME").
class _NextGameHero extends StatelessWidget {
  const _NextGameHero({required this.game, this.label = 'NEXT GAME'});

  final Game game;
  final String label;

  @override
  Widget build(BuildContext context) {
    void open() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GameScreen(game: game)));
    return Pressable(
      onTap: open,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Tk.rCard),
        child: SizedBox(
          height: CardSize.feature,
          child: Stack(fit: StackFit.expand, children: [
            Parallax(child: Image.asset(Modules.photos['pitch']!, fit: BoxFit.cover)),
            const DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x44000000), Color(0xDD000000)])),
            ),
            Positioned(left: 20, top: 18, child: Text(label, style: TType.eyebrow.copyWith(color: Colors.white))),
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
    // Stage 7f: Start only on the day itself. A later day's session can be
    // looked at (tap the row) but not started; a done one can be opened
    // again to see what you did.
    final canStart = item != null && item.isPep && item.mode != 'rest' && item.status == 'planned' && day.isToday;
    final canOpen = item != null && item.isPep && item.mode != 'rest' && !canStart;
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
        Pressable(
          onTap: canOpen ? () => go(SessionScreen(sessionKey: item.id)) : null,
          semanticLabel: canOpen ? 'Open ${item.title}' : null,
          child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFF1A1A1A), borderRadius: BorderRadius.circular(Tk.rTile)),
          child: Row(children: [
            if (item == null || kind == 'rest')
              Container(width: 48, height: 48, decoration: JobCircle.of(Tk.grey), child: Center(child: TIcon('clock', size: 20, color: JobCircle.on(Tk.grey), solid: true)))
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
              ])
            else if (canOpen)
              const TIcon('chevron', size: 16, color: Tk.muted),
          ]),
        ),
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
          // Stage 7f: the ring fills from empty the first time, then moves
          // to each new value (a session done) instead of jumping.
          child: GrowTo(
            value: r.planned == 0 ? 0 : r.done / r.planned,
            fromZero: true,
            builder: (_, v) => CustomPaint(
              painter: _RingPainter(colour: colour, value: v, width: 9),
              child: Center(child: Text('${r.done}/${r.planned}', style: TType.rowTitle.copyWith(fontSize: 17, color: Tk.ink))),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(r.label, style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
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

class CustomiseHomeScreen extends StatefulWidget {
  const CustomiseHomeScreen({super.key});

  @override
  State<CustomiseHomeScreen> createState() => _CustomiseHomeScreenState();
}

class _CustomiseHomeScreenState extends State<CustomiseHomeScreen> {
  /// The layout you just made, shown at once while it saves (an OPTIMISTIC
  /// update: the card stays where you dropped it instead of jumping back).
  HomeLayout? _mine;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final goal = s.me?.profile.goal;
    final cfg = s.goalCfg;
    // Only the cards this goal can show (spec §6: eligible cards only).
    final eligible = [
      for (final k in HomeCard.all)
        if (cfg != null && cfg.card(k) != Prominence.off) k,
    ];
    final layouts = {for (final e in s.homeLayouts.entries) e.key: HomeLayout.fromJson(e.value)};
    final own = _mine ?? layouts[goal];
    final current = own ?? layoutFor(goal, layouts: layouts, legacy: s.settings.homeCards) ?? const HomeLayout();
    // The same rule as Home (relevance.dart cardOn): the goal's own cards are
    // on unless you took them off; others only once you switch them on.
    bool isOn(String k) => cfg != null && !current.hidden.contains(k) && cardOn(k, cfg, own ?? HomeLayout(hidden: current.hidden));
    final on = [
      ...current.order.where((k) => eligible.contains(k) && isOn(k)),
      ...eligible.where((k) => !current.order.contains(k) && isOn(k)),
    ];
    final off = eligible.where((k) => !on.contains(k)).toList();

    Future<void> save(HomeLayout l) async {
      if (goal == null) return;
      setState(() => _mine = l);
      try {
        // This goal's layout only; the other goals keep theirs.
        await s.saveSettings({
          'homeLayouts': {goal: l.toJson()},
        });
      } catch (e) {
        if (mounted) {
          setState(() => _mine = null);
          showToast(context, "Couldn't save that", detail: '$e', ok: false, aboveTabs: false);
        }
      }
    }

    void set(List<String> nowOn) => save(HomeLayout(order: nowOn, hidden: eligible.where((k) => !nowOn.contains(k)).toList()));

    // Canvas "Customise home": each card a dark row. Cards on your home have
    // a grip on the left: hold it and drag to move the card up or down.
    Widget row(String id, {required bool isOn, int? index}) {
      final info = homeCardName(id, cfg)!;
      final card = Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(6, 10, 14, 10),
        decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          if (index != null)
            ReorderableDragStartListener(
              index: index,
              child: Semantics(
                label: 'Move ${info.$1}',
                child: const SizedBox(width: 40, height: 44, child: Center(child: _Grip())),
              ),
            )
          else
            const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(info.$1, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
              Text(info.$2, style: bNote),
            ]),
          ),
          BSwitch(value: isOn, onChanged: (v) => set(v ? [...on, id] : on.where((c) => c != id).toList())),
        ]),
      );
      // Hold anywhere on the card to pick it up (or drag the grip straight away).
      return index == null ? KeyedSubtree(key: ValueKey(id), child: card) : ReorderableDelayedDragStartListener(key: ValueKey(id), index: index, child: card);
    }

    return BPage(
      eyebrow: 'Your home',
      title: 'Customise home',
      sub: 'Pep picks the top card. Your order sets the cards under it, and a card shows when there is something in it. Each goal keeps its own Home.',
      children: [
        const BLab('On your home', list: true),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          // Stage 7f: the card you hold lifts a little (bigger, a soft
          // shadow) and you feel it pick up and drop.
          onReorderStart: (_) => Haptic.confirm(),
          onReorderEnd: (_) => Haptic.tick(),
          proxyDecorator: (child, _, lift) => AnimatedBuilder(
            animation: lift,
            child: child,
            builder: (_, child) {
              final t = Motion.arrive.transform(lift.value);
              return Transform.scale(
                scale: 1 + .03 * t,
                child: Material(
                  color: Colors.transparent,
                  elevation: 10 * t,
                  shadowColor: Colors.black,
                  borderRadius: BorderRadius.circular(Tk.rCard),
                  child: child,
                ),
              );
            },
          ),
          onReorder: (from, to) {
            final list = [...on];
            final item = list.removeAt(from);
            list.insert(to > from ? to - 1 : to, item);
            set(list);
          },
          children: [for (final (i, id) in on.indexed) row(id, isOn: true, index: i)],
        ),
        if (off.isNotEmpty) ...[
          const BLab('Switched off', list: true),
          Column(children: [for (final id in off) row(id, isOn: false)]),
        ],
        if (cfg?.card(HomeCard.trial) != Prominence.off) ...[
          const BLab('Countdown', list: true),
          Panel(flat: true, 
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: BRow(
              icon: 'flag',
              title: (s.settings.countdown?['title'] as String? ?? '').isEmpty ? 'Count down to a day' : s.settings.countdown!['title'] as String,
              sub: 'Trials, an open day or a big match. Pep plans the days before it.',
              divider: false,
              onTap: () => showCountdownSheet(context),
            ),
          ),
        ],
        BCta("Reset to Pep's suggestion", ghost: true, onTap: () => save(const HomeLayout())),
      ],
    );
  }
}

/// The Home cards by their canonical ids (state/goal_config.dart HomeCard):
/// name and what each shows, for Customise.
const homeCardNames = <String, (String, String)>{
  HomeCard.trial: ('Countdown', 'Days to a date you set, like trials'),
  HomeCard.team: ('Your team', 'Your next team training or match'),
  HomeCard.game: ('Your next game', 'A game you host or said you are in'),
  HomeCard.session: ('Today', "Today's session, test, match or rest"),
  HomeCard.pathway: ('Your academy pathway', 'The next step in preparing a profile you can share'),
  HomeCard.focus: ('Your focus', 'The skill you are working on'),
  HomeCard.week: ('This week', 'Your days and sessions at a glance'),
  HomeCard.feedback: ('Latest from Pep', 'The newest thing Pep saw in your videos'),
  HomeCard.progress: ('Your progress', 'Your latest measured results'),
  HomeCard.portfolio: ('Portfolio', 'The videos on your player card'),
  HomeCard.challenge: ('Challenges', 'This week and the fun ones'),
  HomeCard.community: ('Worth a watch', 'New videos on Pitchside'),
  HomeCard.nearby: ('Games near you', 'Games and events close by'),
  HomeCard.saved: ('Saved', 'Videos you saved on Pitchside'),
  HomeCard.videos: ('Your videos', 'Your newest videos'),
  HomeCard.pepIntro: ('Meet Pep', 'What Pep can do for you'),
};

/// A Home card's name and line for a goal: Get discovered calls the
/// profile-steps card what it is there, a player profile (Stage 7).
(String, String)? homeCardName(String id, GoalConfig? c) => c?.id == 'discover' && id == HomeCard.pathway
    ? ('Your player profile', 'The next thing to add to the profile you share')
    : homeCardNames[id];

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

/// Your game's small tiles, always in this order (Stage 7e).
const _tileOrder = [HomeCard.focus, HomeCard.feedback, HomeCard.progress, HomeCard.portfolio, HomeCard.videos, HomeCard.saved];

/// The countdown card (Stage 7e, cleaner): what and when, the days to go,
/// one strip of the days ahead in your colour ending on the day itself in
/// gold, and one short line. No legend: gold is the day, as on the calendar.
class CountdownCard extends StatelessWidget {
  const CountdownCard({super.key, required this.c});

  final Countdown c;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final s = context.watch<AppState>();
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, style: TType.rowTitle.copyWith(fontSize: 17, color: Tk.ink)),
              Text(DateFormat('EEE d MMM').format(c.date), style: bNote.copyWith(fontSize: 13)),
            ]),
          ),
          SeeAll('Change', onTap: () => showCountdownSheet(context)),
        ]),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          if (c.daysLeft > 0) ...[
            Text('${c.daysLeft}', style: TType.stat.copyWith(fontSize: 56, color: Tk.ink)),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(c.daysLeft == 0 ? "It's today" : c.daysLeft == 1 ? 'day to go' : 'days to go',
                style: c.daysLeft == 0 ? TType.stat.copyWith(fontSize: 40, color: Tk.ink) : const TextStyle(fontSize: 15, color: Tk.inkSoft)),
          ),
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          for (final d in c.days.take(21))
            Expanded(
              child: Container(
                height: d.isToday ? 18 : 10,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(color: d.plan == 'day' ? Tk.gold : a.main, borderRadius: BorderRadius.circular(9)),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        Text(countdownLine(c.daysLeft, health: s.health?.status ?? s.week?.health), style: const TextStyle(fontSize: 13.5, height: 1.45, color: Tk.muted)),
      ]),
    );
  }
}

/// The countdown card's one line. How the body feels comes first (Stage 4
/// carry-over): no build-up while it hurts.
String countdownLine(int daysLeft, {String? health}) {
  if (health == 'pain' || health == 'injured') return 'Something hurts, so rest comes first. See a doctor or physio if it lasts.';
  if (health == 'sore') return "Keep it light while you're sore.";
  if (daysLeft == 0) return 'Warm up well and enjoy it.';
  if (daysLeft <= 2) return 'Keep it light now, so you arrive fresh.';
  return 'Build up to the day.';
}

/// Set (or clear) the day the countdown card counts down to.
Future<void> showCountdownSheet(BuildContext context, {String? kind, DateTime? date}) {
  final s = context.read<AppState>();
  final cur = (s.settings.countdown ?? const {});
  final title = TextEditingController(text: cur['title'] as String? ?? '');
  var kind0 = kind ?? cur['kind'] as String? ?? 'school';
  var day = date ?? DateTime.tryParse(cur['date'] as String? ?? '') ?? DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 14));
  return showEditSheet<void>(
    context,
    title: 'Count down to a day',
    child: StatefulBuilder(
      builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: title, maxLength: 60, decoration: const InputDecoration(labelText: 'What is it?', hintText: 'School team trials')),
        SingleChips<String>(
          options: const {'school': 'School team', 'academy': 'Academy', 'trial': 'Trial', 'match': 'Big match', 'other': 'Other'},
          value: kind0,
          onChanged: (v) => set(() => kind0 = v),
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
          // Round 3 (owner: "I added a trial and got nothing"): say it's
          // saved and where it shows. scheduleEdited (via saveSettings)
          // puts it on My plan, the schedule and Home at once.
          final name = t.isEmpty ? 'Your trial' : t;
          try {
            await s.saveSettings({'countdown': {'title': name, 'date': DateFormat('yyyy-MM-dd').format(day), 'kind': kind0}});
          } catch (e) {
            if (ctx.mounted) showToast(ctx, "Couldn't save it", detail: '$e', ok: false, aboveTabs: false);
            return;
          }
          if (ctx.mounted) Navigator.of(ctx).pop();
          if (context.mounted) {
            showToast(context, '$name added for ${DateFormat('EEE d MMM').format(day)}', detail: "It's on My plan and your schedule. Pep keeps the days before it light.", aboveTabs: false);
          }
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

Future<void> openUpload(BuildContext context, {String? drill, String? challenge, String? title, bool review = false}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => UploadScreen(drill: drill, challenge: challenge, title: title, review: review)));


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
