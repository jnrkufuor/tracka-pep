import '../api/models.dart' show WeekDay;
import 'goal_config.dart';

/// The relevance resolver (UX spec v1.1 §3, Stage 1): what Home should put
/// first for this player, right now.
///
/// It answers one question, in the spec's order:
///   1. Is the player ALLOWED to see it? (age, guardian permissions)
///   2. Is it REAL? (no game card without a game, no progress without a
///      measurement, no countdown after the date)
///   3. What is the one next thing to do? (the goal's primary list, first
///      eligible card wins)
///   4. What supports it? (up to three more, prominent before available,
///      then in the player's own order)
///   5. Everything else the player turned on goes below.
///
/// Concept: a PURE FUNCTION. Same inputs, same answer; no network, no
/// widgets, no clock (today is passed in). That's what lets the tests in
/// test/relevance_test.dart check six goals × adults and minors × every
/// permission state in milliseconds (handbook chapter 05, testing).
///
/// Safety note: hiding a card here is presentation only. The server still
/// refuses anything the player isn't allowed to do (guardian.py); this just
/// avoids offering it.
///
/// Stage 1 builds and tests this; Home starts using it in Stage 2.

/// What the resolver knows about the player. Everything is a plain value so
/// tests can build any situation in one line.
class HomeFacts {
  const HomeFacts({
    required this.goal,
    this.roadFinished = false,
    this.level,
    this.playsWith,
    this.hasDate,
    this.minor = false,
    this.permissions = const {},
    this.dayOne = false,
    this.trialDate,
    this.today,
    this.hasGame = false,
    this.hasTeam = false,
    this.hurt = false,
    this.hasNearby = false,
    this.hasSession = false,
    this.hasFocus = false,
    this.planOn,
    this.hasFeedback = false,
    this.newReview = false,
    this.measurements = 0,
    this.videos = 0,
    this.portfolio = 0,
    this.saved = 0,
    this.hasChallenge = false,
    this.hasCommunity = false,
    this.savedLayout,
    this.layout,
    this.matchToday = false,
    this.gameToday = false,
    this.teamToday = false,
    this.sessionToday = false,
    this.commitmentSoon = false,
  });

  // Stage 7g: what is happening TODAY (and in the next two days), from the
  // week the player set up. Only things they scheduled themselves; done or
  // skipped items don't count, so finishing something moves Home on.

  /// Their team has a match today, still to play.
  final bool matchToday;

  /// A game they host or joined is today.
  final bool gameToday;

  /// Their team trains today (not a match).
  final bool teamToday;

  /// A Pep session is planned today (not a rest day), and the plan is on.
  final bool sessionToday;

  /// A match in the next two days (not today): time to get ready.
  final bool commitmentSoon;

  final String? goal;

  /// Round 5: every preparation step is done and the player pressed
  /// Finish, so the pathway card leaves Home. It comes back on its own if a
  /// step stops being done (a photo removed, say).
  final bool roadFinished;
  final String? level;

  /// Improve my game: how the player usually plays (null if skipped).
  final String? playsWith;

  /// A date ahead in the player's settings, as AppState sees it (so Home
  /// and Pep agree on Improve's variant). Null: from [trialDate].
  final bool? hasDate;

  /// This player's goal configuration, variants included.
  GoalConfig? get config => goalConfig(goal, level: level, playsWith: playsWith, hasDate: hasDate ?? _trialAhead(this));

  /// Under 18. With [permissions] (from GET /v1/me: post, shareCard, search,
  /// games), decides what a minor is offered.
  final bool minor;
  final Map<String, bool> permissions;

  /// Brand new: nothing done yet.
  final bool dayOne;

  /// A countdown date the player set themselves (settings.countdown). Never
  /// derived from the goal.
  final DateTime? trialDate;
  final DateTime? today;

  /// A game the player hosts or said they're interested in, still to come.
  final bool hasGame;

  /// The player's own team has training or a match still to come this week
  /// (the team days and match day they gave Pep). Push mode puts it first.
  final bool hasTeam;

  /// The player said something hurts (pain or injured). Home then never leads
  /// with something to train or play: today's card shows the rest state.
  final bool hurt;

  /// Games or pitches near the player exist (real listings only).
  final bool hasNearby;
  final bool hasSession;
  final bool hasFocus;

  /// The player turned the plan on or off; null = the goal's default.
  final bool? planOn;
  final bool hasFeedback;

  /// Pep's latest review hasn't been opened yet. Only then can feedback be
  /// the big top card (Stage 7f: a review you've already read isn't news).
  final bool newReview;
  final int measurements;
  final int videos;
  final int portfolio;
  final int saved;
  final bool hasChallenge;

  /// Pitchside has posts this player may see.
  final bool hasCommunity;

  /// The Home layout the player saved before Stage 2 (settings.homeCards:
  /// OLD ids, in order), or null if they never customised.
  final List<String>? savedLayout;

  /// This goal's own layout (settings.homeLayouts, Stage 2). Wins over
  /// [savedLayout].
  final HomeLayout? layout;

  bool get planActive {
    final c = config;
    if (c == null) return false;
    return planOn ??
        switch (c.plan) {
          PlanActivation.byDefault => true,
          PlanActivation.optIn || PlanActivation.off => false,
        };
  }
}

/// One goal's Home as the player set it: the cards in their order, and the
/// cards they took off (canonical ids).
class HomeLayout {
  const HomeLayout({this.order = const [], this.hidden = const []});

  final List<String> order;
  final List<String> hidden;

  /// A pre-Stage-2 layout (old ids, the cards that were on): the same order,
  /// and every old card that wasn't in it counts as taken off.
  factory HomeLayout.fromLegacy(List<String> saved) {
    final order = canonicalLayout(saved);
    return HomeLayout(order: order, hidden: [for (final c in legacyCardMap.values.toSet()) if (!order.contains(c)) c]);
  }

  factory HomeLayout.fromJson(Map<String, dynamic> j) => HomeLayout(
        order: [for (final x in (j['order'] as List? ?? const [])) if (HomeCard.all.contains(x)) x as String],
        hidden: [for (final x in (j['hidden'] as List? ?? const [])) if (HomeCard.all.contains(x)) x as String],
      );

  Map<String, dynamic> toJson() => {'order': order, 'hidden': hidden};
}

/// Which layout applies to a goal: its own if saved; else, until any goal
/// has its own, the old single layout from before Stage 2 (nothing is
/// rewritten); else none (the goal's defaults).
HomeLayout? layoutFor(String? goal, {Map<String, HomeLayout> layouts = const {}, List<String>? legacy}) {
  final own = layouts[goal];
  if (own != null) return own;
  if (layouts.isEmpty && legacy != null) return HomeLayout.fromLegacy(legacy);
  return null;
}

/// Home's answer: one primary card, up to three supporting, then the rest.
/// Home in three layers (Stage 7d, "simple but full"):
///
/// 1. [primary]: YOUR PRIORITY, the one goal-specific next action.
/// 2. [football]: YOUR FOOTBALL, the player's own tools, development and
///    identity (plan, focus, feedback, progress, videos, profile...).
/// 3. [explore]: EXPLORE TRACKA, ways to take part (challenges, Pitchside,
///    football near you).
///
/// The goal changes ORDER and PROMINENCE, not access: a Get discovered player
/// still sees Pep's feedback and challenges, an Improve player still sees
/// Pitchside. [starters] are cards shown in their starter state (no history
/// yet): an action that begins it, never made-up content.
class HomePlan {
  const HomePlan({this.primary, this.football = const [], this.explore = const [], this.starters = const {}, this.safety = false, this.why});

  /// Stage 7g: the player said something hurts. Safety is the priority: Home
  /// shows the rest card in the priority slot and nothing else there.
  final bool safety;

  /// Which rung of the priority ladder chose [primary] (for tests and
  /// debugging): safety, match, trial, team, soon, session, review, goal.
  final String? why;

  final String? primary;
  final List<String> football;
  final List<String> explore;
  final Set<String> starters;

  /// Old name (before Stage 7d) for the cards under the lead.
  List<String> get supporting => [...football, ...explore];

  List<String> get all => [if (primary != null) primary!, ...football, ...explore];

  @override
  String toString() => 'HomePlan(primary: $primary ($why), football: $football, explore: $explore, starters: $starters)';
}

/// Which layer a card belongs to. Everything not listed as Explore is the
/// player's own football.
const exploreCards = [HomeCard.challenge, HomeCard.community, HomeCard.nearby];

/// How many cards each layer shows at most: enough to be full, few enough to
/// scan (two-up tiles, so six is three short rows).
const footballMax = 6;
const exploreMax = 3;

/// Old Home card ids (saved layouts, before Stage 1) → the canonical card
/// they now belong to. Several old cards can merge into one (spec §6:
/// "Pep noticed" + "reviews" = latest feedback). `road` and `start` become
/// the pathway step; [canonicalLayout] drops it for goals other than
/// Pathway. Ids from even older layouts are included.
const legacyCardMap = <String, String>{
  'road': HomeCard.pathway,
  'readiness': HomeCard.pathway,
  'start': HomeCard.pathway,
  'week': HomeCard.week,
  'noticed': HomeCard.feedback,
  'reviews': HomeCard.feedback,
  'progress': HomeCard.progress,
  'streak': HomeCard.progress,
  'numbers': HomeCard.progress,
  'challenge': HomeCard.challenge,
  'clips': HomeCard.videos,
  'pitchside': HomeCard.community,
  'games': HomeCard.nearby,
  'events': HomeCard.nearby,
};

/// A saved layout in canonical ids, order kept, duplicates merged at the
/// first place they appear. Unknown ids are dropped (never shown), so a
/// bad or old setting can't put an unexpected card on Home. Nothing is
/// written back: the stored setting stays as it was.
List<String> canonicalLayout(List<String> saved) {
  final out = <String>[];
  for (final old in saved) {
    final c = legacyCardMap[old] ?? (HomeCard.all.contains(old) ? old : null);
    if (c != null && !out.contains(c)) out.add(c);
  }
  return out;
}

/// Step 1: may this player see this card at all?
bool allowed(String card, HomeFacts f) {
  if (!f.minor) return true;
  return switch (card) {
    // Joining or hosting games needs the guardian's games yes for under-18s
    // (games.py). Without it, don't offer games at all.
    HomeCard.game || HomeCard.nearby => f.permissions['games'] ?? false,
    _ => true,
  };
}

/// Step 2: is there something real to show?
bool available(String card, HomeFacts f) {
  final c = f.config;
  return switch (card) {
    // A real date still to come; or, for Trial-ready with no date yet, the
    // short "Add your trial date" row (never the big card: see resolveHome).
    HomeCard.trial => _trialAhead(f) || (c?.behaviour == 'school' && f.trialDate == null),
    HomeCard.team => f.hasTeam,
    HomeCard.game => f.hasGame,
    HomeCard.nearby => f.hasNearby,
    HomeCard.session => f.planActive && f.hasSession,
    HomeCard.focus => f.planActive && f.hasFocus,
    HomeCard.week => f.planActive,
    // Profile preparation: the goals that list it (Pathway, and Get
    // discovered since Stage 7; spec §7, §11).
    HomeCard.pathway => c != null && c.card(HomeCard.pathway) != Prominence.off && !f.roadFinished,
    HomeCard.feedback => f.hasFeedback,
    // One result is a baseline, still worth showing; nothing measured: no card.
    HomeCard.progress => f.measurements > 0,
    HomeCard.portfolio => f.videos > 0,
    HomeCard.challenge => f.hasChallenge,
    HomeCard.community => f.hasCommunity,
    HomeCard.saved => f.saved > 0,
    HomeCard.videos => f.videos > 0,
    // Pep's hello: for the light goals, on day one.
    HomeCard.pepIntro => f.dayOne && (c?.behaviour == 'fun' || c?.behaviour == 'looking'),
    _ => false,
  };
}

/// Stage 7d: a card with no history yet can still show, as a STARTER: one
/// clear action that begins it ("Send Pep a video", "Do a timed test"). It
/// never invents a result, a session or a game. Cards whose content can only
/// be real (this week's challenge, a team, a trial date) have no starter.
bool starter(String card, HomeFacts f) {
  final c = f.config;
  return switch (card) {
    HomeCard.feedback => true, // send Pep a video
    HomeCard.videos => true, // add your first video
    HomeCard.progress => true, // do a timed test
    HomeCard.portfolio => f.videos > 0 && c?.card(HomeCard.portfolio) == Prominence.prominent, // pick your best
    HomeCard.focus => f.planActive, // Pep picks one after your first video
    // The plan offer, for goals where it's opt-in (never forced; Explore has
    // no plan at all).
    HomeCard.week => f.planActive || c?.plan == PlanActivation.optIn,
    HomeCard.community => true, // open Pitchside
    HomeCard.nearby => true, // find football near you (permissions still apply)
    // Stage 7f: Explore's Your game has a Saved tile even before you save
    // anything (it says how).
    HomeCard.saved => c?.card(HomeCard.saved) == Prominence.prominent,
    _ => false,
  };
}

bool _trialAhead(HomeFacts f) => f.trialDate != null && f.today != null && !_day(f.trialDate!).isBefore(_day(f.today!));

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

bool eligible(String card, HomeFacts f) => allowed(card, f) && available(card, f);

/// Steps 3 to 5: the Home plan, in three layers.
///
/// Concept: RELEVANCE RANKING, not filtering. Every card the player is
/// allowed to see and hasn't taken off is a candidate; real content outranks
/// a starter; the goal decides the order (its prominent cards first) and
/// which one leads; the player's own order (Customise) wins over both.
/// Health and privacy still remove cards outright.
HomePlan resolveHome(HomeFacts f) {
  final c = f.config;
  if (c == null) return const HomePlan();
  final lay = f.layout ?? (f.savedLayout == null ? null : HomeLayout.fromLegacy(f.savedLayout!));
  bool hidden(String card) => lay?.hidden.contains(card) ?? false;

  // What may show at all: allowed (age, permissions), not taken off, not
  // asking a hurt player to train or play (their team's days stay), and
  // either real or a fair starter. Profile preparation stays with the goals
  // that have it, and the plan cards with a plan.
  bool shows(String k) {
    if (!allowed(k, f) || hidden(k)) return false;
    if (f.hurt && _active.contains(k) && k != HomeCard.team) return false;
    if (f.hurt && (k == HomeCard.progress || k == HomeCard.session)) return false;
    if (k == HomeCard.pathway && c.card(k) == Prominence.off) return false;
    if (planCards.contains(k) && !f.planActive && !(k == HomeCard.week && c.plan == PlanActivation.optIn)) return false;
    return available(k, f) || starter(k, f);
  }

  final candidates = HomeCard.all.where(shows).toList();
  final starters = {for (final k in candidates) if (!available(k, f)) k};

  // 1. Your priority (Stage 7g): ONE ladder for every goal, then the goal's
  // own order. Football the player actually scheduled outranks everything
  // except safety: a match today beats profile preparation, a challenge or
  // a suggestion, whatever the goal. Each rung only counts when its card
  // can show (allowed, not taken off in Customise, real content).
  //   safety → match today → trial today → team training today → a match
  //   or trial in the next two days → today's Pep session → a new review →
  //   the goal's own priority → (Home's fallback: a next action)
  bool real(String k) => candidates.contains(k) && !starters.contains(k);
  String? primary;
  String? why;
  if (f.hurt) return _finish(f, c, lay, candidates, starters, null, safety: true, why: 'safety');
  // Explore has no top card at all (it opens on Pitchside, Stage 7f): the
  // ladder is for the goals that have a priority.
  if (c.primaryOrder.isEmpty) return _finish(f, c, lay, candidates, starters, null);
  final trialToday = f.trialDate != null && f.today != null && _day(f.trialDate!) == _day(f.today!);
  final trialSoon = f.trialDate != null && f.today != null && !trialToday && _trialAhead(f) && _day(f.trialDate!).difference(_day(f.today!)).inDays <= 2;
  for (final (rung, k, on) in [
    ('match', HomeCard.team, f.matchToday),
    ('match', HomeCard.game, f.gameToday),
    ('trial', HomeCard.trial, trialToday),
    ('team', HomeCard.team, f.teamToday),
    ('soon', HomeCard.trial, trialSoon),
    ('soon', HomeCard.team, f.commitmentSoon),
    ('session', HomeCard.session, f.sessionToday),
    ('review', HomeCard.feedback, f.newReview),
  ]) {
    if (on && real(k)) {
      primary = k;
      why = rung;
      break;
    }
  }
  // Today's session: where the goal leads with the focus (Steady), the
  // focus card carries today's session (Stage 7f), so it takes the slot.
  if (primary == HomeCard.session) {
    final fi = c.primaryOrder.indexOf(HomeCard.focus);
    final si = c.primaryOrder.indexOf(HomeCard.session);
    if (fi >= 0 && (si < 0 || fi < si) && real(HomeCard.focus)) primary = HomeCard.focus;
  }
  if (primary != null) return _finish(f, c, lay, candidates, starters, primary, why: why);

  // The goal's own priority: its preference order, first with REAL content.
  // The trial card only leads with a real date.
  for (final k in c.primaryOrder) {
    if (f.hurt && _active.contains(k)) continue;
    if (k == HomeCard.feedback && !f.newReview) continue;
    if (candidates.contains(k) && !starters.contains(k) && (k != HomeCard.trial || _trialAhead(f))) {
      primary = k;
      why = 'goal';
      break;
    }
  }
  return _finish(f, c, lay, candidates, starters, primary, why: why);
}

/// Everything under the priority: the rest, ranked (relevance, not filter).
HomePlan _finish(HomeFacts f, GoalConfig c, HomeLayout? lay, List<String> candidates, Set<String> starters, String? primary, {bool safety = false, String? why}) {
  final ordered = f.layout?.order.isNotEmpty ?? false;
  int rank(String k) => switch (c.card(k)) { Prominence.prominent => 0, Prominence.available => 1, Prominence.off => 2 };
  int position(String k) {
    final i = lay?.order.indexOf(k) ?? -1;
    return i < 0 ? 1 << 20 : i;
  }

  int compare(String a, String b) {
    if (ordered) {
      final p = position(a).compareTo(position(b));
      if (p != 0) return p;
    }
    final r = rank(a).compareTo(rank(b));
    if (r != 0) return r;
    // Something real before a starter.
    final st = (starters.contains(a) ? 1 : 0).compareTo(starters.contains(b) ? 1 : 0);
    if (st != 0) return st;
    final p = position(a).compareTo(position(b));
    if (p != 0) return p;
    return HomeCard.all.indexOf(a).compareTo(HomeCard.all.indexOf(b));
  }

  final rest = candidates.where((k) => k != primary).toList()..sort(compare);
  final football = rest.where((k) => !exploreCards.contains(k)).take(footballMax).toList();
  final explore = rest.where(exploreCards.contains).take(exploreMax).toList();
  return HomePlan(primary: primary, football: football, explore: explore, starters: starters, safety: safety, why: why);
}

/// Cards that ask the player to train or play: never the lead card when hurt.
const _active = [HomeCard.team, HomeCard.game, HomeCard.nearby, HomeCard.challenge, HomeCard.focus];

/// The cards a training plan brings: today's session, the focus, the week.
const planCards = [HomeCard.session, HomeCard.focus, HomeCard.week];

/// Is [card] switched on for goal [c]? The goal's promoted cards are on
/// unless taken off; its other cards only when the player switched them on
/// in this goal's own layout; cards the goal leaves out never are.
bool cardOn(String card, GoalConfig c, HomeLayout? own) {
  if (own?.hidden.contains(card) ?? false) return false;
  // Stage 7d: the goal sets order, not access. Every card is on unless the
  // player took it off; profile preparation belongs to the goals that have it.
  return !(card == HomeCard.pathway && c.card(card) == Prominence.off);
}

/// Stage 7g: what's on TODAY and in the next two days, read from the week
/// the player set up (their team's days, Pep's sessions). Pure, so it's
/// tested with any week. Only planned items count: once something is done or
/// skipped it stops being the priority and Home moves on.
({bool match, bool team, bool session, bool soon}) todayFacts(List<WeekDay> days, DateTime today) {
  DateTime d(DateTime x) => DateTime(x.year, x.month, x.day);
  final t = d(today);
  bool has(WeekDay day, bool Function(String kind, String? mode) test) => day.items.any((i) => i.status == 'planned' && test(i.kind, i.mode));
  final todays = days.where((x) => d(x.date) == t);
  final soonDays = days.where((x) {
    final gap = d(x.date).difference(t).inDays;
    return gap >= 1 && gap <= 2;
  });
  return (
    match: todays.any((x) => has(x, (k, _) => k == 'match')),
    team: todays.any((x) => has(x, (k, _) => k == 'team')),
    session: todays.any((x) => has(x, (k, m) => k == 'pep' && m != 'rest')),
    soon: soonDays.any((x) => has(x, (k, _) => k == 'match')),
  );
}
