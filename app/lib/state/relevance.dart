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
    this.level,
    this.minor = false,
    this.permissions = const {},
    this.dayOne = false,
    this.trialDate,
    this.today,
    this.hasGame = false,
    this.hasNearby = false,
    this.hasSession = false,
    this.hasFocus = false,
    this.planOn,
    this.hasFeedback = false,
    this.measurements = 0,
    this.videos = 0,
    this.portfolio = 0,
    this.saved = 0,
    this.hasChallenge = false,
    this.hasCommunity = false,
    this.savedLayout,
    this.layout,
  });

  final String? goal;
  final String? level;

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

  /// Games or pitches near the player exist (real listings only).
  final bool hasNearby;
  final bool hasSession;
  final bool hasFocus;

  /// The player turned the plan on or off; null = the goal's default.
  final bool? planOn;
  final bool hasFeedback;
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
    final c = goalConfig(goal, level: level);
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
class HomePlan {
  const HomePlan({this.primary, this.supporting = const [], this.more = const []});

  final String? primary;
  final List<String> supporting;
  final List<String> more;

  List<String> get all => [if (primary != null) primary!, ...supporting, ...more];

  @override
  String toString() => 'HomePlan(primary: $primary, supporting: $supporting, more: $more)';
}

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
  final c = goalConfig(f.goal, level: f.level);
  return switch (card) {
    HomeCard.trial => f.trialDate != null && f.today != null && !_day(f.trialDate!).isBefore(_day(f.today!)),
    HomeCard.game => f.hasGame,
    HomeCard.nearby => f.hasNearby,
    HomeCard.session => f.planActive && f.hasSession,
    HomeCard.focus => f.planActive && f.hasFocus,
    HomeCard.week => f.planActive,
    // Profile preparation is a Pathway thing only (spec §7, §11).
    HomeCard.pathway => c?.id == 'academy',
    HomeCard.feedback => f.hasFeedback,
    // One result is a baseline, still worth showing; nothing measured: no card.
    HomeCard.progress => f.measurements > 0,
    HomeCard.portfolio => f.videos > 0,
    HomeCard.challenge => f.hasChallenge,
    HomeCard.community => f.hasCommunity,
    HomeCard.saved => f.saved > 0,
    HomeCard.videos => f.videos > 0,
    // Pep's hello: for the light goals, on day one.
    HomeCard.pepIntro => f.dayOne && (c?.id == 'fun' || c?.id == 'looking'),
    _ => false,
  };
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

bool eligible(String card, HomeFacts f) => allowed(card, f) && available(card, f);

/// Steps 3 to 5: the Home plan.
HomePlan resolveHome(HomeFacts f) {
  final c = goalConfig(f.goal, level: f.level);
  if (c == null) return const HomePlan();
  final lay = f.layout ?? (f.savedLayout == null ? null : HomeLayout.fromLegacy(f.savedLayout!));

  // The player's choices: a card they took off Home stays off (spec §3.4).
  bool hidden(String card) => lay?.hidden.contains(card) ?? false;
  bool turnedOn(String card) => lay?.order.contains(card) ?? false;

  final candidates = HomeCard.all.where((k) => eligible(k, f) && !hidden(k)).toList();

  // 3. One primary: the goal's preference order, first eligible.
  String? primary;
  for (final k in c.primaryOrder) {
    if (candidates.contains(k)) {
      primary = k;
      break;
    }
  }

  // 4. Supporting: cards the goal promotes (prominent, then available),
  // then the player's own order, then the fixed card order. Deterministic.
  int rank(String k) => switch (c.card(k)) {
        Prominence.prominent => 0,
        Prominence.available => 1,
        Prominence.off => 2,
      };
  int position(String k) => lay?.order.indexOf(k) ?? -1;
  final rest = candidates.where((k) => k != primary && (c.card(k) != Prominence.off || turnedOn(k))).toList()
    ..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      if (r != 0) return r;
      final pa = position(a), pb = position(b);
      if (pa != pb) return (pa < 0 ? 1 << 20 : pa).compareTo(pb < 0 ? 1 << 20 : pb);
      return HomeCard.all.indexOf(a).compareTo(HomeCard.all.indexOf(b));
    });
  // Only cards the goal promotes can be supporting; extra cards the player
  // turned on go below.
  final supporting = rest.where((k) => c.card(k) != Prominence.off).take(3).toList();
  final more = rest.where((k) => !supporting.contains(k)).toList();
  return HomePlan(primary: primary, supporting: supporting, more: more);
}
