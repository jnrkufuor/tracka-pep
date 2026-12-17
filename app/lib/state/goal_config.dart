import 'package:material_ui/material_ui.dart' show Color;

import '../theme/tokens.dart';

/// One goal configuration (UX spec v1.1 §3, Stage 1).
///
/// Tracka has six player goals, and each one changes what the app puts
/// first: Home's cards, how Pep works with you, where you land after setup,
/// which features are prominent. Before Stage 1 those choices were scattered
/// through the screens as `goal == 'fun'` checks. This file is the single
/// place that says what each goal means; screens ask it instead of testing
/// goal names themselves.
///
/// Concept: CONFIGURATION AS DATA. Six goals × a dozen behaviours is a table,
/// not a tangle of if-statements. Keeping it as a table means one goal can
/// change without touching the others, and tests can check every goal the
/// same way (handbook chapter 02, "Designing a system").
///
/// What this file is NOT: it doesn't decide permissions (that's the server,
/// guardian.py) and doesn't look at the player's data. The relevance resolver
/// (relevance.dart) combines this table with permissions and data.
///
/// The goal ids are the existing ones stored on the server
/// (pep/players/details.py GOALS); they never change.

/// How prominent a feature is for a goal (spec §11): prominent (H),
/// available when relevant (A), or not promoted by default (–).
enum Prominence { prominent, available, off }

/// Whether Pep's full weekly plan is on (spec §7 "Activation").
enum PlanActivation { byDefault, optIn, off }

/// Features whose prominence changes by goal (spec §11).
enum Feature {
  feed,
  games,
  challenges,
  playerCard,
  videoLibrary,
  videoFeedback,
  plan,
  tests,
  personalProgress,
  positionDevelopment,
  trialPreparation,
  matchPreparation,
  profilePreparation,
  portfolio,
  cardShare,
  health,
  privacy,
}

/// The Home cards in the new (canonical) set, spec §6. Ids are short words
/// that never change; screens map them to widgets.
abstract final class HomeCard {
  static const trial = 'trial'; // countdown to a date the player set
  static const game = 'game'; // a game you host or said you're interested in
  static const team = 'team'; // your own team's next training or match (Push)
  static const session = 'session'; // today's or the next Pep session, or rest
  static const pathway = 'pathway'; // next profile-preparation step (Pathway only)
  static const focus = 'focus'; // the skill being worked on
  static const week = 'week'; // this week at a glance
  static const feedback = 'feedback'; // latest Pep feedback (was: noticed, reviews)
  static const progress = 'progress'; // personal measured progress (was: progress, numbers)
  static const portfolio = 'portfolio';
  static const challenge = 'challenge';
  static const community = 'community'; // Pitchside preview (was: pitchside)
  static const nearby = 'nearby'; // games and pitches near you (was: games, events)
  static const saved = 'saved'; // posts you saved
  static const videos = 'videos'; // your newest videos (was: clips)
  static const pepIntro = 'pepIntro';

  static const all = [
    trial, team, game, session, pathway, focus, week, feedback, progress, portfolio, //
    challenge, community, nearby, saved, videos, pepIntro,
  ];
}

class GoalConfig {
  const GoalConfig({
    required this.id,
    required this.label,
    required this.line,
    required this.icon,
    required this.colour,
    required this.mode,
    required this.modeText,
    required this.homeDefaults,
    required this.home,
    required this.primaryOrder,
    required this.plan,
    required this.features,
    this.landingTab = 0,
    this.variant,
    this.base,
  });

  final String id;

  /// Exact label (spec §4) and the line under it in the goal pickers.
  final String label;
  final String line;
  final String icon;
  final Color colour;

  /// Pep's mode name and what Pep does, in Pep's voice (onboarding, the goal
  /// switch question, the "what changed" card).
  final String mode;
  final String modeText;

  /// The goal's Home as it is today (legacy card ids, in order). Used by the
  /// goal switch until Stage 2 moves Home to [home].
  final List<String> homeDefaults;

  /// Home cards and how much each matters for this goal (spec §6 matrix).
  /// Cards missing from the map are "–": not shown unless the player turns
  /// them on.
  final Map<String, Prominence> home;

  /// Which card may be the one primary action, in order of preference (spec
  /// §5). The first one that's eligible wins.
  final List<String> primaryOrder;

  final PlanActivation plan;
  final Map<Feature, Prominence> features;

  /// Bottom tab to land on after setup: 0 Home, 1 Pitchside (spec §4).
  final int landingTab;

  /// A variant of this goal chosen by other answers (Academy mode is Pathway
  /// for someone already at an academy, not a seventh goal; Improve my game
  /// works as Trial-ready, Push or Steady depending on how the player plays).
  final GoalConfig Function(GoalContext ctx)? variant;

  /// Whose behaviour this goal reuses, for screens that still work per goal
  /// (Pep's lines, the next step): Improve my game behaves as 'school',
  /// 'standout' or 'better'; Find my game as 'fun'. Null: its own [id].
  final String? base;

  /// The goal whose behaviour screens follow. Screens switch on this, never on
  /// [id], so a launch goal reuses the existing behaviour instead of copying it.
  String get behaviour => base ?? id;

  Prominence feature(Feature f) => features[f] ?? Prominence.off;
  Prominence card(String c) => home[c] ?? Prominence.off;
}

const _h = Prominence.prominent;
const _a = Prominence.available;

/// The six goals (spec §5, §6, §7, §11), kept as they were before Stage 7.
final Map<String, GoalConfig> _legacyConfigs = {
  'fun': const GoalConfig(
    id: 'fun',
    label: 'Play more, have fun',
    line: 'Find games, stay fit, enjoy it',
    icon: 'users',
    colour: Tk.green,
    mode: 'Casual mode',
    modeText: "I'll help you find games and pitches near you and stay fit for them. Filming is up to you, and there's no plan unless you want one.",
    homeDefaults: ['games', 'week', 'events', 'challenge', 'pitchside', 'clips'],
    home: {
      HomeCard.game: _h, HomeCard.nearby: _h, HomeCard.community: _h, HomeCard.challenge: _h, //
      HomeCard.session: _a, HomeCard.focus: _a, HomeCard.feedback: _a, HomeCard.progress: _a,
      HomeCard.saved: _a, HomeCard.pepIntro: _a, HomeCard.videos: _a,
    },
    primaryOrder: [HomeCard.challenge, HomeCard.game, HomeCard.nearby, HomeCard.community],
    plan: PlanActivation.optIn,
    features: {
      Feature.feed: _h, Feature.games: _h, Feature.challenges: _h, Feature.playerCard: _h, Feature.videoLibrary: _h, //
      Feature.videoFeedback: _a, Feature.plan: _a, Feature.tests: _a, Feature.personalProgress: _a,
      Feature.positionDevelopment: _a, Feature.matchPreparation: _a, Feature.portfolio: _a, Feature.cardShare: _a,
      Feature.health: _a, Feature.privacy: _h,
    },
  ),
  'school': const GoalConfig(
    id: 'school',
    label: 'Make my school team',
    line: 'Get picked when trials come round',
    icon: 'flag',
    colour: Tk.blue,
    mode: 'Trial-ready',
    modeText: "Tell me when trials are and I'll plan your preparation around the date. No date yet? I'll start with a general plan for your position.",
    homeDefaults: ['road', 'start', 'week', 'progress', 'noticed', 'challenge', 'numbers', 'clips', 'games'],
    home: {
      HomeCard.trial: _h, HomeCard.session: _h, HomeCard.focus: _h, //
      HomeCard.week: _a, HomeCard.feedback: _a, HomeCard.progress: _a, HomeCard.game: _a, HomeCard.team: _a,
      HomeCard.nearby: _a, HomeCard.community: _a, HomeCard.challenge: _a, HomeCard.videos: _a,
    },
    primaryOrder: [HomeCard.trial, HomeCard.session, HomeCard.focus, HomeCard.week],
    plan: PlanActivation.byDefault,
    features: {
      Feature.feed: _h, Feature.playerCard: _h, Feature.videoLibrary: _h, Feature.videoFeedback: _h, Feature.plan: _h, //
      Feature.tests: _h, Feature.personalProgress: _h, Feature.positionDevelopment: _h, Feature.trialPreparation: _h,
      Feature.health: _h, Feature.privacy: _h,
      Feature.games: _a, Feature.challenges: _a, Feature.matchPreparation: _a, Feature.profilePreparation: _a,
      Feature.portfolio: _a, Feature.cardShare: _a,
    },
  ),
  'academy': GoalConfig(
    id: 'academy',
    label: 'Get into an academy',
    line: 'Build a profile academies trust',
    icon: 'trophy',
    colour: Tk.red,
    mode: 'Pathway mode',
    modeText: "I'll help you build a profile you can share: short match videos, timed tests and what you're working on. It's preparation, not a promise of a place.",
    homeDefaults: const ['road', 'start', 'week', 'noticed', 'progress', 'numbers', 'reviews', 'challenge', 'clips', 'pitchside'],
    home: const {
      HomeCard.pathway: _h, HomeCard.session: _h, HomeCard.focus: _h, HomeCard.progress: _h, //
      HomeCard.trial: _a, HomeCard.game: _a, HomeCard.team: _a, HomeCard.week: _a, HomeCard.feedback: _a, HomeCard.portfolio: _a,
      HomeCard.nearby: _a, HomeCard.community: _a, HomeCard.challenge: _a, HomeCard.videos: _a,
    },
    primaryOrder: const [HomeCard.pathway, HomeCard.session, HomeCard.progress, HomeCard.feedback, HomeCard.portfolio],
    plan: PlanActivation.byDefault,
    features: const {
      Feature.feed: _h, Feature.playerCard: _h, Feature.videoLibrary: _h, Feature.videoFeedback: _h, Feature.plan: _h, //
      Feature.tests: _h, Feature.personalProgress: _h, Feature.positionDevelopment: _h, Feature.profilePreparation: _h,
      Feature.portfolio: _h, Feature.cardShare: _h, Feature.health: _h, Feature.privacy: _h,
      Feature.games: _a, Feature.challenges: _a, Feature.trialPreparation: _a, Feature.matchPreparation: _a,
    },
    // Already at an academy: same goal, Academy mode (spec §3).
    variant: (ctx) => ctx.level == 'academy' ? _academyMode : goalConfigs['academy']!,
  ),
  'standout': const GoalConfig(
    id: 'standout',
    label: 'Stand out where I play',
    line: 'More minutes, move up a level',
    icon: 'up',
    colour: Tk.gold,
    mode: 'Push mode',
    modeText: "I'll fit around your team's training and matches and help you focus on the few things that can earn you more minutes.",
    homeDefaults: ['start', 'week', 'noticed', 'reviews', 'numbers', 'road', 'challenge', 'clips', 'pitchside'],
    home: {
      // Push mode fits around the team: its training and matches come first.
      HomeCard.team: _h, HomeCard.session: _h, HomeCard.focus: _h, HomeCard.week: _h, HomeCard.feedback: _h, //
      HomeCard.progress: _h,
      HomeCard.game: _a, HomeCard.trial: _a, HomeCard.nearby: _a, HomeCard.community: _a, HomeCard.challenge: _a,
      HomeCard.videos: _a,
    },
    primaryOrder: [HomeCard.team, HomeCard.session, HomeCard.game, HomeCard.focus, HomeCard.week, HomeCard.feedback],
    plan: PlanActivation.byDefault,
    features: {
      Feature.feed: _h, Feature.playerCard: _h, Feature.videoLibrary: _h, Feature.videoFeedback: _h, Feature.plan: _h, //
      Feature.tests: _h, Feature.personalProgress: _h, Feature.positionDevelopment: _h, Feature.matchPreparation: _h,
      Feature.health: _h, Feature.privacy: _h,
      Feature.games: _a, Feature.challenges: _a, Feature.trialPreparation: _a, Feature.profilePreparation: _a,
      Feature.portfolio: _a, Feature.cardShare: _a,
    },
  ),
  'better': const GoalConfig(
    id: 'better',
    label: 'Just get better',
    line: 'No big target, steady progress',
    icon: 'target',
    colour: Tk.green,
    mode: 'Steady mode',
    modeText: 'Small, manageable goals each week that fit around your football. Tests and filming are optional.',
    homeDefaults: ['start', 'week', 'progress', 'numbers', 'noticed', 'challenge', 'clips'],
    home: {
      HomeCard.focus: _h, HomeCard.session: _h, HomeCard.progress: _h, //
      HomeCard.week: _a, HomeCard.feedback: _a, HomeCard.game: _a, HomeCard.team: _a, HomeCard.nearby: _a,
      HomeCard.community: _a, HomeCard.challenge: _a, HomeCard.videos: _a,
    },
    primaryOrder: [HomeCard.focus, HomeCard.session, HomeCard.progress, HomeCard.week],
    plan: PlanActivation.byDefault,
    features: {
      Feature.feed: _h, Feature.challenges: _h, Feature.playerCard: _h, Feature.videoLibrary: _h, //
      Feature.videoFeedback: _h, Feature.plan: _h, Feature.personalProgress: _h, Feature.health: _h, Feature.privacy: _h,
      Feature.games: _a, Feature.tests: _a, Feature.positionDevelopment: _a, Feature.matchPreparation: _a,
      Feature.portfolio: _a, Feature.cardShare: _a,
    },
  ),
  'looking': const GoalConfig(
    id: 'looking',
    label: 'Just looking around',
    line: 'See what players are posting',
    icon: 'eye2',
    colour: Tk.pep,
    mode: 'Explore mode',
    modeText: 'Look around Pitchside. Whenever you want a plan, tell me your goal.',
    homeDefaults: ['pitchside', 'challenge', 'games', 'events', 'clips'],
    home: {
      HomeCard.saved: _h, HomeCard.community: _h, HomeCard.challenge: _h, //
      HomeCard.nearby: _a, HomeCard.feedback: _a, HomeCard.pepIntro: _a, HomeCard.videos: _a,
    },
    // Stage 7f (owner): Explore opens on Pitchside, with no big card on
    // top; Saved is a tile in Your game, never the top card.
    primaryOrder: [],
    plan: PlanActivation.off,
    landingTab: 1,
    features: {
      Feature.feed: _h, Feature.games: _h, Feature.challenges: _h, Feature.videoLibrary: _h, Feature.privacy: _h, //
      Feature.playerCard: _a, Feature.videoFeedback: _a, Feature.personalProgress: _a, Feature.health: _a,
    },
  ),
};

/// Every goal the app knows: the six above and the launch goals. Pickers
/// show only the offered ones ([offeredGoals]); every goal here keeps
/// working for the accounts that have it.
final Map<String, GoalConfig> goalConfigs = {
  ..._legacyConfigs,

  // ── Stage 7, launch scope: three experiences for Ghana's street,
  // grassroots and undiscovered players. The six goals above stay as they
  // are for the accounts that have them, and can be offered again
  // (offeredGoals below). These reuse their behaviour through [base].

  // Get discovered: profile first, not training first. A football identity you
  // own and share, with no academy, club, coach or plan needed.
  'discover': const GoalConfig(
    id: 'discover',
    label: 'Get discovered',
    line: 'Build a player profile you can share',
    icon: 'star',
    colour: Tk.gold,
    mode: 'Profile mode',
    modeText: "I'll help you build a player profile you can share with anyone you choose: how you play, your best videos and, if you like, my feedback and timed tests. "
        "It shows who you are as a player. It isn't a rating, and it doesn't promise anyone will see it.",
    homeDefaults: ['road', 'clips', 'noticed', 'challenge', 'pitchside'],
    home: {
      // Round 5: once the profile is finished Home still has something to
      // show: Pep's feedback, what's trending on Pitchside and a challenge.
      HomeCard.pathway: _h, HomeCard.portfolio: _h, HomeCard.videos: _h, //
      HomeCard.feedback: _h, HomeCard.community: _h, HomeCard.challenge: _h, HomeCard.progress: _a, HomeCard.nearby: _a,
      HomeCard.game: _a, HomeCard.session: _a, HomeCard.focus: _a, HomeCard.week: _a, HomeCard.trial: _a, HomeCard.saved: _a,
    },
    // Stage 7f: a review leads only while it's new; after that, what's
    // coming up next (a trial date, a game), then Pitchside.
    primaryOrder: [HomeCard.pathway, HomeCard.feedback, HomeCard.trial, HomeCard.game, HomeCard.community, HomeCard.portfolio],
    plan: PlanActivation.optIn,
    features: {
      Feature.playerCard: _h, Feature.portfolio: _h, Feature.cardShare: _h, Feature.profilePreparation: _h, //
      Feature.videoLibrary: _h, Feature.feed: _h, Feature.privacy: _h,
      Feature.videoFeedback: _a, Feature.tests: _a, Feature.personalProgress: _a, Feature.plan: _a,
      Feature.positionDevelopment: _a, Feature.challenges: _a, Feature.games: _a, Feature.health: _a,
    },
  ),

  // Improve my game: Pep's plan, on by default (0 sessions turns it off). It
  // works as Trial-ready, Push or Steady from how the player plays and any
  // date they set, and changes when those change (see _improve).
  'improve': GoalConfig(
    id: 'improve',
    label: 'Improve my game',
    line: 'A plan from Pep that fits how you play',
    icon: 'target',
    colour: Tk.blue,
    mode: 'Improve mode',
    modeText: "Tell me how you usually play and I'll fit short sessions around it. Got a trial or a big match coming? I'll aim at the date. You can turn the plan off any time.",
    homeDefaults: const ['start', 'week', 'progress', 'numbers', 'noticed', 'challenge', 'clips'],
    home: goalConfigsBase['better']!.home,
    primaryOrder: goalConfigsBase['better']!.primaryOrder,
    plan: PlanActivation.byDefault,
    features: goalConfigsBase['better']!.features,
    variant: _improve,
  ),

  // Find my game: the light, community-first Casual experience under its
  // launch name. Pep is there when wanted; no plan unless asked for.
  'play': _as(
    goalConfigsBase['fun']!,
    id: 'play',
    label: 'Find my game',
    // Stage 7f (owner): this week's challenge is the big card on top, then
    // a game to join.
    primaryOrder: const [HomeCard.challenge, HomeCard.game, HomeCard.nearby, HomeCard.community],
    line: 'Games near you, challenges, Pitchside',
    mode: 'Casual mode',
    modeText: goalConfigsBase['fun']!.modeText,
  ),
};

/// The first six goals, by id: the launch goals are built from them.
Map<String, GoalConfig> get goalConfigsBase => _legacyConfigs;

/// The six goals from before Stage 7. Always valid; offered only when the
/// server's offered list names them.
const legacyGoals = ['fun', 'school', 'academy', 'standout', 'better', 'looking'];

/// The launch goals (Stage 7) the app knows how to show.
const launchGoals = ['discover', 'improve', 'play', 'looking'];

/// Which goals to offer a new player, in order: the server's list (GET
/// /v1/meta offeredGoals) filtered to goals this app knows. An older server
/// that sends no list can't save the launch goals, so the app offers the six
/// it always did (new app, old server). Explore ('looking') is offered as a
/// smaller link wherever the list puts it.
List<String> offeredGoals(List<String>? fromServer) {
  if (fromServer == null) return legacyGoals;
  final known = [for (final g in fromServer) if (goalConfigs.containsKey(g)) g];
  return known.isEmpty ? legacyGoals : known;
}

/// What the variants look at, beyond the goal itself. All optional: a
/// skipped question leaves its value null, and nothing is guessed.
class GoalContext {
  const GoalContext({this.level, this.playsWith, this.hasDate = false});

  final String? level;

  /// How the player usually plays: friends, team, alone or starting.
  final String? playsWith;

  /// A trial or match date still to come (settings.countdown).
  final bool hasDate;
}

/// Improve my game, as it works now: a date ahead → Trial-ready; a team →
/// Push; anything else → Steady. The goal id and label stay 'improve', so
/// the player sees one experience while Pep reuses the logic that fits.
GoalConfig _improve(GoalContext ctx) {
  final g = goalConfigs['improve']!;
  final (base, text) = ctx.hasDate
      ? ('school', "I'll plan your preparation around the date you set, and fit it around how you play.")
      : ctx.playsWith == 'team'
          ? ('standout', 'Your team comes first. I add short sessions on free days and keep match weeks light.')
          : ('better', 'Small, manageable sessions each week that fit around your football. Skip or move any of them.');
  final b = goalConfigsBase[base]!;
  return GoalConfig(
    id: g.id,
    label: g.label,
    line: g.line,
    icon: g.icon,
    colour: g.colour,
    mode: g.mode,
    modeText: text,
    homeDefaults: b.homeDefaults,
    home: b.home,
    primaryOrder: b.primaryOrder,
    plan: PlanActivation.byDefault,
    features: b.features,
    base: base,
  );
}

/// A copy of [b] under another id and name that behaves like [b].
GoalConfig _as(GoalConfig b, {required String id, required String label, required String line, required String mode, required String modeText, List<String>? primaryOrder}) => GoalConfig(
      id: id,
      label: label,
      line: line,
      icon: b.icon,
      colour: b.colour,
      mode: mode,
      modeText: modeText,
      homeDefaults: b.homeDefaults,
      home: b.home,
      primaryOrder: primaryOrder ?? b.primaryOrder,
      plan: b.plan,
      features: b.features,
      landingTab: b.landingTab,
      base: b.id,
    );

/// Academy mode: Pathway for a player already at an academy (spec §3).
final GoalConfig _academyMode = () {
  final p = goalConfigs['academy']!;
  return GoalConfig(
    id: p.id,
    label: p.label,
    line: p.line,
    icon: p.icon,
    colour: p.colour,
    mode: 'Academy mode',
    modeText: "You're already in. I'll work around your academy sessions and track your own progress over time.",
    homeDefaults: p.homeDefaults,
    home: p.home,
    primaryOrder: p.primaryOrder,
    plan: p.plan,
    features: p.features,
  );
}();

/// The config for a goal (and level, for Academy mode). Unknown or missing
/// goal: null, so callers decide what "no goal yet" looks like.
GoalConfig? goalConfig(String? goal, {String? level, String? playsWith, bool hasDate = false}) {
  final c = goalConfigs[goal];
  if (c == null) return null;
  return c.variant?.call(GoalContext(level: level, playsWith: playsWith, hasDate: hasDate)) ?? c;
}
