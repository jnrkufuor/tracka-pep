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
  /// for someone already at an academy, not a seventh goal).
  final GoalConfig Function(String? level)? variant;

  Prominence feature(Feature f) => features[f] ?? Prominence.off;
  Prominence card(String c) => home[c] ?? Prominence.off;
}

const _h = Prominence.prominent;
const _a = Prominence.available;

/// The six goals (spec §5, §6, §7, §11). Order = the order pickers show.
final Map<String, GoalConfig> goalConfigs = {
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
    primaryOrder: [HomeCard.game, HomeCard.nearby, HomeCard.challenge, HomeCard.community],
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
    variant: (level) => level == 'academy' ? _academyMode : goalConfigs['academy']!,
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
    primaryOrder: [HomeCard.saved, HomeCard.community, HomeCard.challenge],
    plan: PlanActivation.off,
    landingTab: 1,
    features: {
      Feature.feed: _h, Feature.games: _h, Feature.challenges: _h, Feature.videoLibrary: _h, Feature.privacy: _h, //
      Feature.playerCard: _a, Feature.videoFeedback: _a, Feature.personalProgress: _a, Feature.health: _a,
    },
  ),
};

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
GoalConfig? goalConfig(String? goal, {String? level}) {
  final c = goalConfigs[goal];
  if (c == null) return null;
  return c.variant?.call(level) ?? c;
}
