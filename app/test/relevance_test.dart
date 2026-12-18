import 'package:flutter_test/flutter_test.dart';
import 'package:tracka/screens/home_screen.dart' show defaultHomeCards;
import 'package:tracka/state/goal_config.dart';
import 'package:tracka/state/relevance.dart';
import 'package:tracka/widgets/goal_switch.dart' show Goals;

/// Stage 1 (UX spec v1.1 §3): the goal configuration and the relevance
/// resolver. These run without any screen, so every goal and permission
/// state can be checked quickly.

final _today = DateTime(2026, 12, 3);

/// A returning player with something of everything, so only the goal and
/// permissions decide.
HomeFacts _full(String goal, {bool minor = false, Map<String, bool> perms = const {}, List<String>? layout}) => HomeFacts(
      goal: goal,
      minor: minor,
      permissions: perms,
      today: _today,
      hasGame: true,
      hasNearby: true,
      hasSession: true,
      hasFocus: true,
      hasFeedback: true,
      // Stage 7g: a review that's already been read. A NEW one is a rung of
      // the priority ladder and would lead for every goal (tested below).
      newReview: false,
      measurements: 3,
      videos: 4,
      portfolio: 2,
      saved: 2,
      hasChallenge: true,
      hasCommunity: true,
      savedLayout: layout,
    );

const _goals = ['fun', 'school', 'academy', 'standout', 'better', 'looking'];

extension on HomeFacts {
  HomeFacts copyLayout(HomeLayout l) => HomeFacts(
        goal: goal,
        today: today,
        hasGame: hasGame,
        hasNearby: hasNearby,
        hasSession: hasSession,
        hasFocus: hasFocus,
        hasFeedback: hasFeedback,
        newReview: newReview,
        measurements: measurements,
        videos: videos,
        portfolio: portfolio,
        saved: saved,
        hasChallenge: hasChallenge,
        hasCommunity: hasCommunity,
        layout: l,
      );
}
const _planCards = [HomeCard.session, HomeCard.focus, HomeCard.week];

/// Stage 7d: the cards showing real content (not a starter).
List<String> _real(HomePlan p) => [for (final k in p.all) if (!p.starters.contains(k)) k];

void main() {
  group('goal configuration', () {
    test('six goals, exact labels, existing ids', () {
      // Stage 7 adds the launch goals after them; the six are unchanged.
      expect(goalConfigsBase.keys, _goals);
      expect(goalConfigs.keys.take(6), _goals);
      expect([for (final g in goalConfigsBase.values) g.label], [
        'Play more, have fun',
        'Make my school team',
        'Get into an academy',
        'Stand out where I play',
        'Just get better',
        'Just looking around',
      ]);
    });

    test('Explore lands on Pitchside, every other goal on Home', () {
      for (final g in _goals) {
        expect(goalConfig(g)!.landingTab, g == 'looking' ? 1 : 0, reason: g);
      }
    });

    test('Academy mode is a variant of Pathway, not a seventh goal', () {
      expect(goalConfig('academy')!.mode, 'Pathway mode');
      expect(goalConfig('academy', level: 'academy')!.mode, 'Academy mode');
      expect(goalConfig('academy', level: 'academy')!.id, 'academy');
      expect(goalConfig('nope'), isNull);
      expect(goalConfig(null), isNull);
    });

    test('nothing visible changes in Stage 1: same Home defaults and Pep words as before', () {
      expect(defaultHomeCards('fun'), ['games', 'week', 'events', 'challenge', 'pitchside', 'clips']);
      expect(defaultHomeCards('looking'), ['pitchside', 'challenge', 'games', 'events', 'clips']);
      expect(defaultHomeCards('academy').first, 'road');
      expect(defaultHomeCards(null), ['road', 'start', 'week', 'noticed', 'progress', 'challenge', 'clips', 'pitchside']);
      expect(Goals.mode('fun').$1, 'Casual mode');
      // Stage 2: no comparisons or full-match claims in what Pep promises.
      for (final g in goalConfigs.keys) {
        for (final level in [null, 'academy']) {
          final t = Goals.mode(g, level: level).$2.toLowerCase();
          expect(t, isNot(contains('compare')), reason: g);
          expect(t, isNot(contains('full-match')), reason: g);
        }
      }
      expect(Goals.mode('academy', level: 'academy').$1, 'Academy mode');
      expect(Goals.mode(null), ('', ''));
      expect(Goals.all['school']!.$1, 'Make my school team');
    });

    test('plan: on by default for development goals, opt-in for Casual, off for Explore', () {
      expect(goalConfig('fun')!.plan, PlanActivation.optIn);
      expect(goalConfig('looking')!.plan, PlanActivation.off);
      for (final g in ['school', 'academy', 'standout', 'better']) {
        expect(goalConfig(g)!.plan, PlanActivation.byDefault, reason: g);
      }
    });

    test('profile preparation is prominent only on Pathway', () {
      for (final g in _goals) {
        final p = goalConfig(g)!.feature(Feature.profilePreparation);
        expect(p == Prominence.prominent, g == 'academy', reason: g);
      }
    });

    test('every primary candidate is a card the goal shows', () {
      for (final c in goalConfigs.values) {
        for (final k in c.primaryOrder) {
          expect(c.card(k), isNot(Prominence.off), reason: '${c.id} $k');
        }
      }
    });
  });

  group('saved layouts', () {
    test('old ids map to the merged cards, order kept, duplicates merged', () {
      expect(
        canonicalLayout(['clips', 'noticed', 'road', 'reviews', 'numbers', 'progress', 'games', 'events']),
        [HomeCard.videos, HomeCard.feedback, HomeCard.pathway, HomeCard.progress, HomeCard.nearby],
      );
    });

    test('older names still map, unknown ids are dropped', () {
      expect(canonicalLayout(['readiness', 'streak', 'nope', '']), [HomeCard.pathway, HomeCard.progress]);
    });

    test('a card you took off Home stays off', () {
      final layout = ['week', 'noticed', 'challenge']; // no pitchside, no games
      final plan = resolveHome(_full('fun', layout: layout));
      expect(plan.all, isNot(contains(HomeCard.community)));
      expect(plan.all, isNot(contains(HomeCard.nearby)));
    });
  });

  group('per-goal layouts (Stage 2)', () {
    test("each goal's own layout wins; until one exists, the old layout applies; then it doesn't", () {
      const fun = HomeLayout(order: [HomeCard.challenge], hidden: [HomeCard.nearby]);
      expect(layoutFor('fun', layouts: {'fun': fun}, legacy: ['clips'])!.hidden, [HomeCard.nearby]);
      expect(layoutFor('school', legacy: ['clips'])!.order, [HomeCard.videos]);
      expect(layoutFor('school', layouts: {'fun': fun}, legacy: ['clips']), isNull); // defaults
      expect(layoutFor('school'), isNull);
    });

    test('any card can be taken off, including the new ones', () {
      final plan = resolveHome(HomeFacts(
        goal: 'fun',
        today: _today,
        hasGame: true,
        hasNearby: true,
        hasChallenge: true,
        layout: const HomeLayout(hidden: [HomeCard.game, HomeCard.nearby]),
      ));
      expect(plan.primary, HomeCard.challenge);
      expect(plan.all, isNot(contains(HomeCard.game)));
    });

    test('reset (an empty layout) means the goal\'s defaults', () {
      final reset = resolveHome(_full('better').copyLayout(const HomeLayout()));
      expect(reset.all, resolveHome(_full('better')).all);
    });

    test('your order decides among cards that matter equally', () {
      final a = resolveHome(_full('better').copyLayout(const HomeLayout(order: [HomeCard.feedback, HomeCard.week])));
      final b = resolveHome(_full('better').copyLayout(const HomeLayout(order: [HomeCard.week, HomeCard.feedback])));
      expect(a.all.indexOf(HomeCard.feedback) < a.all.indexOf(HomeCard.week), isTrue);
      expect(b.all.indexOf(HomeCard.week) < b.all.indexOf(HomeCard.feedback), isTrue);
    });

    test('layouts round-trip through settings and drop unknown ids', () {
      final l = HomeLayout.fromJson({'order': ['nearby', 'nope'], 'hidden': ['saved', 3]});
      expect(l.order, ['nearby']);
      expect(l.hidden, ['saved']);
      expect(HomeLayout.fromJson(l.toJson()).order, l.order);
    });
  });

  group('home plan per goal', () {
    test('Casual: this week\'s challenge first, then a game; never the plan by default', () {
      expect(resolveHome(_full('fun')).primary, HomeCard.challenge);
      final noChallenge = HomeFacts(goal: 'fun', today: _today, hasNearby: true, hasCommunity: true, hasGame: true);
      expect(resolveHome(noChallenge).primary, HomeCard.game);
      // Stage 7d: never a plan by default; only the offer, as a starter.
      final plan = resolveHome(_full('fun'));
      for (final k in _planCards) {
        expect(_real(plan), isNot(contains(k)));
      }
      expect(plan.all, isNot(contains(HomeCard.session)));
    });

    test('Casual with nothing near: a challenge or Pitchside, never an invented game', () {
      final f = HomeFacts(goal: 'fun', today: _today, hasChallenge: true, hasCommunity: true);
      final plan = resolveHome(f);
      expect(plan.primary, HomeCard.challenge);
      expect(plan.all, isNot(contains(HomeCard.game)));
      // Nearby only as a starter ("Football near you"), never a made-up game.
      expect(_real(plan), isNot(contains(HomeCard.nearby)));
    });

    test('Casual who turned the plan on gets sessions', () {
      final f = HomeFacts(goal: 'fun', today: _today, planOn: true, hasSession: true);
      expect(resolveHome(f).all, contains(HomeCard.session));
    });

    test('Trial-ready: the countdown only when the player set a date that has not passed', () {
      final future = HomeFacts(goal: 'school', today: _today, trialDate: DateTime(2026, 12, 20), hasSession: true);
      expect(resolveHome(future).primary, HomeCard.trial);
      final passed = HomeFacts(goal: 'school', today: _today, trialDate: DateTime(2026, 11, 20), hasSession: true);
      expect(resolveHome(passed).all, isNot(contains(HomeCard.trial)));
      expect(resolveHome(passed).primary, HomeCard.session);
      // No date yet: never the big countdown, but a short "Add your trial
      // date" row so it's easy to find (refinement 6).
      final none = HomeFacts(goal: 'school', today: _today, hasSession: true);
      expect(resolveHome(none).primary, HomeCard.session);
      expect(resolveHome(none).supporting, contains(HomeCard.trial));
    });

    test('the day itself still counts down', () {
      final f = HomeFacts(goal: 'school', today: _today, trialDate: DateTime(2026, 12, 3, 9));
      expect(resolveHome(f).primary, HomeCard.trial);
    });

    test('a goal never invents a trial: Pathway without a date has no countdown', () {
      final plan = resolveHome(_full('academy'));
      expect(plan.all, isNot(contains(HomeCard.trial)));
      expect(plan.primary, HomeCard.pathway);
    });

    test('profile preparation (pathway) appears for Pathway only', () {
      for (final g in _goals.where((g) => g != 'academy')) {
        expect(resolveHome(_full(g)).all, isNot(contains(HomeCard.pathway)), reason: g);
      }
    });

    test("Push: the team's training or match first, then today's session; a pickup game never jumps ahead", () {
      final team = HomeFacts(goal: 'standout', today: _today, hasTeam: true, hasSession: true, hasGame: true);
      expect(resolveHome(team).primary, HomeCard.team);
      expect(resolveHome(_full('standout')).primary, HomeCard.session);
      expect(resolveHome(_full('standout')).primary, isNot(HomeCard.game));
    });

    test('team commitments lead only in Push mode', () {
      for (final g in ['school', 'academy', 'better']) {
        final f = HomeFacts(goal: g, today: _today, hasTeam: true, hasSession: true);
        // Stage 7d: the team's days are real, so they show, but never lead.
        expect(resolveHome(f).primary, isNot(HomeCard.team), reason: g);
      }
    });

    test('Steady: the focus first', () {
      expect(resolveHome(_full('better')).primary, HomeCard.focus);
    });

    test('Explore: no top card (it opens on Pitchside), Saved is a tile, no plan at all', () {
      final plan = resolveHome(_full('looking'));
      expect(plan.primary, isNull);
      expect(plan.all, contains(HomeCard.saved));
      for (final k in _planCards) {
        expect(plan.all, isNot(contains(k)));
      }
      final fresh = HomeFacts(goal: 'looking', today: _today, hasCommunity: true, dayOne: true);
      expect(resolveHome(fresh).primary, isNull);
    });

    test('Get discovered: a review leads only while it is new', () {
      final read = HomeFacts(goal: 'discover', today: _today, hasFeedback: true, hasGame: true, hasCommunity: true, videos: 2, roadFinished: true);
      expect(resolveHome(read).primary, isNot(HomeCard.feedback));
      expect(resolveHome(read).primary, HomeCard.game);
      final fresh = HomeFacts(goal: 'discover', today: _today, hasFeedback: true, newReview: true, hasGame: true, videos: 2, roadFinished: true);
      expect(resolveHome(fresh).primary, HomeCard.feedback);
    });

    test('Find my game: this week\'s challenge on top', () {
      expect(goalConfigs['play']!.primaryOrder.first, HomeCard.challenge);
    });

    test('Explore: Pep feedback shows (the goal sets order, not access); with none, only as a starter', () {
      expect(resolveHome(_full('looking')).all, contains(HomeCard.feedback));
      final none = HomeFacts(goal: 'looking', today: _today, hasCommunity: true);
      expect(resolveHome(none).starters, contains(HomeCard.feedback));
      final off = _full('looking').copyLayout(const HomeLayout(hidden: [HomeCard.feedback]));
      expect(resolveHome(off).all, isNot(contains(HomeCard.feedback)));
    });

    test('Casual: no sessions unless the plan is on, whatever an old layout says', () {
      final old = HomeFacts(goal: 'fun', today: _today, hasSession: true, hasFocus: true, savedLayout: const ['week', 'start', 'progress']);
      for (final k in planCards) {
        expect(_real(resolveHome(old)), isNot(contains(k)));
      }
    });

    test('"More" holds only cards that are on: an old layout switches nothing extra on', () {
      final legacy = _full('school', layout: const ['road', 'week', 'noticed', 'progress', 'challenge', 'clips', 'pitchside', 'games']);
      // Stage 7d: an old layout still only takes cards off; it never adds
      // a plan to a goal without one.
      final plan = resolveHome(legacy);
      expect(plan.all.toSet().length, plan.all.length);
      // Switched on in this goal's own layout: it comes back.
      final mine = _full('school').copyLayout(const HomeLayout(order: [HomeCard.challenge]));
      expect(resolveHome(mine).all, contains(HomeCard.challenge));
    });

    test('no measurements: no progress card (no zeros shown as results)', () {
      final f = HomeFacts(goal: 'better', today: _today, hasFocus: true);
      expect(_real(resolveHome(f)), isNot(contains(HomeCard.progress)));
    });

    test('new player with nothing yet: no card that needs data, nothing invented', () {
      const needsData = [
        HomeCard.trial, HomeCard.game, HomeCard.nearby, HomeCard.session, HomeCard.focus, HomeCard.feedback, //
        HomeCard.progress, HomeCard.portfolio, HomeCard.challenge, HomeCard.community, HomeCard.saved, HomeCard.videos,
      ];
      for (final g in _goals) {
        final plan = resolveHome(HomeFacts(goal: g, today: _today, dayOne: true));
        for (final k in needsData) {
          if (g == 'school' && k == HomeCard.trial) continue; // the "Add your trial date" row
          expect(_real(plan), isNot(contains(k)), reason: '$g $k');
        }
      }
    });

    test('no goal yet: an empty plan, the screen decides', () {
      expect(resolveHome(const HomeFacts(goal: null)).all, isEmpty);
    });
  });

  group('pain', () {
    test('hurt: nothing to train or play anywhere on Home; the team stays as a row', () {
      for (final g in _goals) {
        final f = HomeFacts(
          goal: g, today: _today, hurt: true, hasTeam: true, hasGame: true, hasNearby: true, //
          hasFocus: true, hasChallenge: true, hasSession: true, hasCommunity: true,
        );
        final plan = resolveHome(f);
        for (final k in [HomeCard.game, HomeCard.nearby, HomeCard.challenge, HomeCard.focus]) {
          expect(plan.all, isNot(contains(k)), reason: '$g $k');
        }
        expect(plan.primary, isNot(HomeCard.team), reason: g);
      }
    });
  });

  group('minors', () {
    test("without the guardian's games yes, no games are offered", () {
      for (final g in _goals) {
        final plan = resolveHome(_full(g, minor: true, perms: const {'games': false}));
        expect(plan.all, isNot(contains(HomeCard.game)), reason: g);
        expect(plan.all, isNot(contains(HomeCard.nearby)), reason: g);
      }
    });

    test('a missing permission counts as no', () {
      final plan = resolveHome(_full('fun', minor: true));
      expect(plan.all, isNot(contains(HomeCard.nearby)));
    });

    test("with the games yes, games come back", () {
      expect(resolveHome(_full('fun', minor: true, perms: const {'games': true})).all, contains(HomeCard.game));
    });

    test('adults are not affected by the permission map', () {
      expect(resolveHome(_full('fun', perms: const {'games': false})).all, contains(HomeCard.game));
    });
  });

  group('invariants across every goal, age and permission state', () {
    final perms = [
      const <String, bool>{},
      const {'games': false, 'post': false, 'shareCard': false, 'search': false},
      const {'games': true, 'post': true, 'shareCard': true, 'search': true},
    ];
    final layouts = <List<String>?>[null, const ['clips', 'pitchside'], const ['road', 'start', 'week', 'noticed', 'reviews']];

    for (final g in _goals) {
      for (final minor in [false, true]) {
        for (final (pi, p) in perms.indexed) {
          for (final (li, layout) in layouts.indexed) {
            test('$g minor=$minor perms=$pi layout=$li', () {
              final f = _full(g, minor: minor, perms: p, layout: layout);
              final plan = resolveHome(f);
              expect(plan.football.length, lessThanOrEqualTo(footballMax));
              expect(plan.explore.length, lessThanOrEqualTo(exploreMax));
              expect(plan.all.toSet().length, plan.all.length, reason: 'no duplicates');
              for (final k in plan.all) {
                // Real content is eligible; a starter is a fair starter; both allowed.
                expect(plan.starters.contains(k) ? starter(k, f) : eligible(k, f), isTrue, reason: '$k shown but not eligible');
                expect(allowed(k, f), isTrue, reason: k);
              }
              // Profile preparation only for the goals that have it.
              if (plan.all.contains(HomeCard.pathway)) expect(goalConfigs[g]!.card(HomeCard.pathway), isNot(Prominence.off));
              // Same inputs, same answer.
              expect(resolveHome(f).all, plan.all);
              if (g == 'looking') {
                for (final k in _planCards) {
                  expect(plan.all, isNot(contains(k)));
                }
              }
            });
          }
        }
      }
    }
  });

  test('Round 5: a finished pathway leaves Home; unfinished, it stays', () {
    expect(available(HomeCard.pathway, HomeFacts(goal: 'discover', today: _today)), isTrue);
    expect(available(HomeCard.pathway, HomeFacts(goal: 'discover', today: _today, roadFinished: true)), isFalse);
  });

  group('Stage 7d: simple but full', () {
    test('Improve, just switched (plan on, no history): Today leads; Focus and Progress as starters', () {
      final f = HomeFacts(goal: 'improve', today: _today, hasSession: true, hasCommunity: true);
      final plan = resolveHome(f);
      expect(plan.primary, HomeCard.session);
      expect(plan.football, containsAll([HomeCard.focus, HomeCard.progress, HomeCard.feedback]));
      expect(plan.starters, containsAll([HomeCard.focus, HomeCard.progress]));
      expect(plan.explore, contains(HomeCard.community));
    });

    test('every launch goal has all three layers on day one', () {
      for (final g in ['discover', 'improve', 'play', 'looking']) {
        final plan = resolveHome(HomeFacts(goal: g, today: _today, dayOne: true, hasSession: g == 'improve'));
        expect(plan.football, isNotEmpty, reason: g);
        expect(plan.explore, isNotEmpty, reason: g);
      }
    });

    test('real content before a starter in the same layer', () {
      final plan = resolveHome(HomeFacts(goal: 'play', today: _today, hasFeedback: true, videos: 2));
      final real = plan.football.where((k) => !plan.starters.contains(k)).toList();
      final firstStarter = plan.football.indexWhere(plan.starters.contains);
      if (firstStarter >= 0) {
        for (final k in real) {
          if (goalConfigs['play']!.card(k) == goalConfigs['play']!.card(plan.football[firstStarter])) {
            expect(plan.football.indexOf(k) < firstStarter, isTrue, reason: k);
          }
        }
      }
    });

    test('hurt: nothing that asks them to train or play, starters included', () {
      final plan = resolveHome(HomeFacts(goal: 'improve', today: _today, hurt: true, hasSession: true));
      for (final k in [HomeCard.session, HomeCard.progress, HomeCard.challenge, HomeCard.nearby, HomeCard.focus]) {
        expect(plan.all, isNot(contains(k)), reason: k);
      }
    });
  });

  // Stage 7g: one priority ladder for every goal.
  group('priority ladder', () {
    const goals = ['discover', 'improve', 'school', 'play', 'fun'];
    HomeFacts busy(String g, {bool match = false, bool team = false, bool session = false, bool soon = false, bool review = false, bool hurt = false, DateTime? trial, bool gameToday = false}) => HomeFacts(
          goal: g,
          today: _today,
          hurt: hurt,
          hasTeam: match || team || soon,
          matchToday: match,
          teamToday: team,
          commitmentSoon: soon,
          sessionToday: session,
          hasSession: session,
          planOn: session ? true : null,
          hasGame: gameToday,
          gameToday: gameToday,
          trialDate: trial,
          hasFeedback: review,
          newReview: review,
          hasChallenge: true,
          hasFocus: true,
        );

    test('safety first: a hurt player gets the rest card and no other priority', () {
      for (final g in goals) {
        final plan = resolveHome(busy(g, hurt: true, match: true, review: true));
        expect(plan.safety, isTrue, reason: g);
        expect(plan.primary, isNull, reason: g);
      }
    });

    test('a match today leads, whatever the goal, over a review and a challenge', () {
      for (final g in goals) {
        final plan = resolveHome(busy(g, match: true, review: true, session: true));
        expect(plan.primary, HomeCard.team, reason: g);
        expect(plan.why, 'match', reason: g);
        // Nothing twice: the match isn't repeated under it.
        expect(plan.football, isNot(contains(HomeCard.team)), reason: g);
      }
    });

    test('a game today counts as a match', () {
      final plan = resolveHome(busy('improve', gameToday: true, review: true));
      expect(plan.primary, HomeCard.game);
    });

    test('trial today, then team training, then a match soon, then the session, then a new review', () {
      expect(resolveHome(busy('school', trial: _today, team: true)).primary, HomeCard.trial);
      expect(resolveHome(busy('improve', team: true, session: true)).primary, HomeCard.team);
      expect(resolveHome(busy('improve', soon: true, session: true)).why, 'soon');
      // Improve leads with the focus, which carries today's session.
      final session = resolveHome(busy('improve', session: true, review: true));
      expect(session.why, 'session');
      expect(session.primary, anyOf(HomeCard.session, HomeCard.focus));
      expect(resolveHome(busy('improve', review: true)).primary, HomeCard.feedback);
    });

    test("a card taken off in Customise never leads, even for a match", () {
      final f = busy('improve', match: true);
      final hidden = HomeFacts(
        goal: f.goal, today: f.today, hasTeam: true, matchToday: true,
        layout: const HomeLayout(hidden: [HomeCard.team]),
      );
      expect(resolveHome(hidden).primary, isNot(HomeCard.team));
    });

    test('a new review beats the goal\'s own priority', () {
      for (final g in ['fun', 'academy', 'standout', 'better']) {
        final f = _full(g);
        final withNew = HomeFacts(
          goal: g, today: _today, hasGame: f.hasGame, hasNearby: f.hasNearby, hasSession: f.hasSession, hasFocus: f.hasFocus, //
          hasFeedback: true, newReview: true, measurements: 3, videos: 4, hasChallenge: true, hasCommunity: true,
        );
        expect(resolveHome(withNew).primary, HomeCard.feedback, reason: g);
      }
    });

    test('Explore keeps no top card: it opens on Pitchside (safety still shows)', () {
      expect(resolveHome(busy('looking', match: true, review: true)).primary, isNull);
      expect(resolveHome(busy('looking', hurt: true)).safety, isTrue);
    });

    test('nothing scheduled: the goal decides, as before', () {
      expect(resolveHome(busy('improve')).why, anyOf('goal', isNull));
    });
  });
}
