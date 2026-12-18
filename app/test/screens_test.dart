// Every main screen at every phone width the design is checked at (360, 390,
// 412, 430 px), with normal and extra-large text, and with higher contrast.
// A layout that doesn't fit throws "A RenderFlex overflowed", which fails here,
// so a screen that breaks on a small phone is caught before a player sees it.
//
// The API is faked with fixtures (MockClient), so these run in milliseconds.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tracka/api/api_client.dart';
import 'package:tracka/api/cache.dart';
import 'package:tracka/main.dart' show highContrastFilter;
import 'package:tracka/screens/auth_screen.dart';
import 'package:tracka/screens/card_screens.dart';
import 'package:tracka/screens/feed_screens.dart';
import 'package:tracka/screens/guardian_screens.dart';
import 'package:tracka/screens/home_screen.dart';
import 'package:tracka/screens/notifications_screen.dart';
import 'package:tracka/screens/pep_screen.dart';
import 'package:tracka/screens/review_screens.dart';
import 'package:tracka/screens/settings_screen.dart';
import 'package:tracka/screens/shell.dart';
import 'package:tracka/screens/training_screens.dart';
import 'package:tracka/screens/uploads_screen.dart';
import 'package:tracka/screens/videos_screen.dart';
import 'package:tracka/state/app_state.dart';
import 'package:tracka/state/net.dart';
import 'package:tracka/theme/theme.dart';

final _today = DateTime.now();
final _matchDay = _today.weekday - 1 >= 3 ? _today.weekday - 4 : _today.weekday + 2;
String _d(int add) => _today.add(Duration(days: add)).toIso8601String().substring(0, 10);

final Map<String, Object> fixtures = {
  '/v1/me': {
    'id': 'u1',
    'email': 'kwame@example.com',
    'profile': {
      'displayName': 'Kwame Asante',
      'birthDate': '2010-03-14',
      'age': 16,
      'sex': 'male',
      'positions': ['CM', 'CDM'],
      'region': 'Ashanti',
      'foot': 'right',
      'heightM': 1.74,
      'shirtName': 'K. ASANTE',
      'shirtNumber': 8,
      'level': 'club',
      'goal': 'academy',
      'style': 'Playmaker',
      'weakFoot': 3,
      'town': 'Kumasi',
      'guardianConsent': true,
    },
    'settings': {'mainColour': 'volt'},
    'profileComplete': true,
    'needsGuardian': false,
    'guardianStatus': 'approved',
  },
  '/v1/meta': {
    'positions': ['GK', 'CB', 'CM', 'ST'],
    'regions': ['Ashanti', 'Greater Accra'],
    'drills': {
      'sprint_30m': {'label': '30 m sprint', 'how': 'Flat out from a standing start.', 'needs_calibration': true, 'cones_m': [[0, 0], [30, 0]]},
    },
    'textsLive': false,
    'guardianSelfConfirm': true,
  },
  '/v1/videos': [
    {'id': 'v1', 'title': 'Sunday match, 2nd half', 'clipType': 'match', 'createdAt': '2026-11-22T15:00:00Z', 'status': 'READY', 'reviewNote': 'You looked around more. 3 tips inside.'},
    {'id': 'v2', 'title': 'Weak-foot wall passes', 'clipType': 'drill', 'createdAt': '2026-11-20T15:00:00Z', 'status': 'FAILED'},
  ],
  '/v1/coach': {
    'clipsUploaded': 2,
    'clipsAnalysed': 1,
    'skillAreas': {
      'ageGroup': 'U17',
      'comparedWith': 'U17 players',
      'measured': 1,
      'groups': [
        {
          'name': 'Reading the game',
          'items': [
            {'id': 'scanning', 'name': 'Looking around before the ball comes', 'key': true, 'state': 'measured', 'band': 'strong', 'average': '4.2 head checks a minute', 'confidence': 'high', 'trend': 'growing', 'measurements': 4},
            {'id': 'finding_space', 'name': 'Finding space between the lines', 'key': true, 'state': 'coming_later'},
          ],
        },
      ],
    },
  },
  '/v1/week': {
    'start': _d(-_today.weekday + 1),
    'today': _d(0),
    'sessionsPerWeek': 3,
    'days': [
      for (var i = 0; i < 7; i++)
        {
          'date': _d(i - _today.weekday + 1),
          'weekday': const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][i],
          'isToday': i == _today.weekday - 1,
          // Stage 7g: the match is always 3 days away from today (before or
          // after), so a match "today" or "soon" never depends on which
          // weekday the tests run (the priority ladder reacts to both).
          'matchDay': i == _matchDay,
          'items': [
            if (i == _today.weekday - 1) {'id': 'pep-x', 'kind': 'pep', 'title': 'Scanning rondo and turns', 'status': 'planned', 'durationMin': 30, 'mode': 'normal'},
            if (i == _matchDay) {'id': 'e1', 'kind': 'match', 'title': 'Saturday 5-a-side', 'status': 'planned', 'time': '16:00'},
          ],
        },
    ],
  },
  '/v1/health': {'status': 'fine'},
  '/v1/progress': {
    'rings': [
      {'kind': 'train', 'label': 'Train', 'planned': 3, 'done': 2},
      {'kind': 'tests', 'label': 'Pep tests', 'planned': 1, 'done': 1},
      {'kind': 'matches', 'label': 'Matches', 'planned': 1, 'done': 0},
    ],
    // A date the player set themselves (never inferred from the goal).
    'countdown': {
      'title': 'Academy open day',
      'kind': 'academy',
      'date': _d(12),
      'daysLeft': 12,
      'days': [for (var i = 0; i <= 12; i++) {'date': _d(i), 'plan': i == 12 ? 'day' : i >= 10 ? 'easy' : 'train', 'isToday': i == 0}],
    },
    'numbers': [
      {
        'metric': 'sprint_30m_s', 'conditions': 'test', 'conditionsNote': 'Pep test: same drill, same set-up each time',
        'label': '30 m sprint', 'unit': 's', 'lower': true, 'area': 'Body', 'latest': 4.6, 'best': 4.6, 'first': 5.1,
        'results': [
          {'date': '2026-10-19', 'value': 5.1, 'source': 'test'},
          {'date': '2026-11-09', 'value': 4.8, 'source': 'test'}, {'date': '2026-11-16', 'value': 4.7, 'source': 'test'},
          {'date': '2026-11-26', 'value': 4.6, 'source': 'test'},
        ],
      },
      {
        'metric': 'juggles_best', 'conditions': 'video', 'conditionsNote': 'From match and training videos: conditions vary',
        'label': 'Juggling, weaker foot', 'unit': '', 'lower': false, 'area': 'Skills', 'latest': 14, 'best': 14, 'first': 6,
        'results': [{'date': '2026-11-01', 'value': 6, 'source': 'clip'}, {'date': '2026-11-12', 'value': 10, 'source': 'clip'}, {'date': '2026-11-24', 'value': 14, 'source': 'clip'}],
      },
    ],
    'tests': [
      {'label': '30 m sprint', 'unit': 's', 'first': 4.9, 'latest': 4.6, 'change': 0.3, 'better': true, 'weeks': 4, 'line': 'Over a 30 m race, that puts you about 2 metres ahead of where you were.'},
    ],
    'streak': {'weeks': 6, 'best': 9, 'thisWeek': {'done': 1, 'planned': 3}},
    'readiness': {'done': 3, 'total': 5, 'next': 'A full-match video', 'steps': [for (var i = 0; i < 5; i++) {'name': 'Step $i', 'done': i < 3}]},
  },
  '/v1/challenges': {
    'thisWeek': {
      'id': 'wall_passes_weak',
      'name': 'Weak-foot wall passes in 30 seconds',
      'group': 'Skills',
      'how': 'Weaker foot only. Every clean pass back to you counts.',
      'drill': 'wall_passes',
      'endsOn': _d(3),
      'steps': ['Stand 2 big steps from a wall', 'Phone 3 to 4 steps back, on its side', 'Go when the timer beeps'],
      'best': '19',
      'band': 'Above average',
      'tries': 2,
      'playersIn': 312,
    },
    'fun': [
      {'id': 'crossbar', 'name': 'Crossbar challenge', 'how': 'Hit the bar from the edge of the box.', 'playersIn': 1400},
    ],
    'past': [
      {'id': 'shuttle', 'name': '5-10-5 shuttle', 'group': 'Body', 'best': '5.3 s', 'band': 'Above average'},
    ],
    'comparedWith': 'U17 players',
  },
  '/v1/feed': {
    'posts': [
      {
        'id': 'p1',
        'author': {'id': 'u2', 'shirtName': 'A. MENSAH', 'initials': 'AM', 'position': 'CM', 'ageGroup': 'U17', 'region': 'Greater Accra'},
        'videoUrl': 'https://example.com/clip.mp4',
        'caption': 'Weak-foot volley at the end of training. Took me weeks.',
        'challenge': 'Crossbar challenge',
        'respect': 214,
      },
    ],
    'canPost': true,
  },
  '/v1/saved': {
    'posts': [
      {
        'id': 'p1',
        'author': {'id': 'u2', 'shirtName': 'A. MENSAH', 'initials': 'AM', 'position': 'CM', 'ageGroup': 'U17', 'region': 'Greater Accra'},
        'videoUrl': 'https://example.com/clip.mp4',
        'caption': 'Weak-foot volley at the end of training. Took me weeks.',
        'respect': 214,
        'saved': true,
      },
    ],
  },
  '/v1/focus': {
    'focus': [
      {'id': 'scanning', 'name': 'Looking around before the ball comes', 'group': 'Reading the game', 'band': 'strong', 'trend': 'growing', 'state': 'measured', 'reason': 'review',
       'what': 'Quick looks over your shoulder before the ball arrives.', 'why': 'You know your next move before the ball gets to you.'},
      {'id': 'weak_foot', 'name': 'Weak foot', 'group': 'Skills', 'trend': 'new', 'state': 'not_seen', 'reason': 'position'},
    ],
    'chosen': false,
    'max': 2,
    'choices': [
      {'id': 'scanning', 'name': 'Looking around before the ball comes', 'group': 'Reading the game'},
      {'id': 'weak_foot', 'name': 'Weak foot', 'group': 'Skills'},
      {'id': 'passing_forward', 'name': 'Passing forward', 'group': 'Skills'},
    ],
    'growing': [
      {'id': 'scanning', 'name': 'Looking around before the ball comes', 'group': 'Reading the game', 'band': 'strong', 'trend': 'growing', 'state': 'measured'},
    ],
    'nextTest': {'drill': 'sprint_30m', 'name': 'Speed test: 30 m sprint', 'date': _d(2), 'purpose': 'A starting point: one result now, so you can see real change when you test again.'},
    'bests': [
      {'metric': 'sprint_30m_s', 'label': '30 m sprint', 'value': '4.60', 'unit': 's'},
    ],
  },
  '/v1/tips': [
    {
      'area': 'scanning',
      'areaName': 'Looking around before the ball comes',
      'group': 'Reading the game',
      'title': 'Look before you get the ball',
      'text': "Twice you turned into a player you hadn't seen. A quick look over your shoulder shows you where the space is.",
      'atSeconds': 760,
      'drill': {'id': 'scanning_rondo', 'name': 'Scanning rondo', 'minutes': 12, 'how': '3 against 1.', 'needs': ['ball', 'friends']},
      'videoId': 'v1',
      'videoTitle': 'Sunday match, 2nd half',
    },
  ],
  '/v1/card': {
    'link': {'on': true, 'url': 'https://tracka.app/c/abc123def4'},
    'show': {'bests': true, 'skills': true, 'clips': true},
    'portfolio': ['v1'],
    'canShare': true,
    'card': {
      'shirtName': 'K. ASANTE',
      'shirtNumber': 8,
      'initials': 'KA',
      'positions': ['CM'],
      'positionName': 'Central midfielder',
      'foot': 'right',
      'region': 'Ashanti',
      'level': 'Local club',
      'ageGroup': 'U17',
      'style': 'Playmaker',
      'pepSees': ['Looking around before the ball comes', 'Passing forward'],
      'bests': [
        {'label': '30 m sprint', 'value': '4.60', 'unit': 's'},
        {'label': 'Juggles in a row', 'value': '20', 'unit': ''},
        {'label': '5-10-5 shuttle', 'value': '5.30', 'unit': 's'},
      ],
      'skills': [
        {'name': 'Looking around before the ball comes', 'band': 'Strong', 'average': '4.2 head checks a minute', 'confidence': 'high', 'trend': 'growing'},
      ],
      'comparedWith': 'U17 players',
      'clips': <Object>[],
      'under18': true,
    },
  },
  '/v1/pitches': {
    'region': 'Ashanti',
    'pitches': [
      {'id': 'x1', 'name': 'Bantama community field', 'surface': 'grass', 'size': 'full size', 'town': 'Kumasi', 'confirmations': 6, 'confirmed': true},
      {'id': 'x2', 'name': 'Suame park pitch', 'surface': 'dirt', 'size': '7-a-side', 'town': 'Kumasi', 'needs': 2},
    ],
  },
  '/v1/games': {
    'canJoin': true,
    'canHost': false, // the fixture player is 16
    'games': [
      {
        'id': 'g1',
        'title': 'Saturday 5-a-side',
        'kind': 'match',
        'startsAt': '${_d(2)}T16:00:00Z',
        'players': 10,
        'interested': 7,
        'pitch': {'id': 'x1', 'name': 'Bantama community field', 'surface': 'grass', 'size': '5-a-side', 'town': 'Kumasi'},
        'host': {'shirtName': 'A. MENSAH', 'line': 'CM · U17 · Ashanti'},
      },
    ],
    'places': [
      {'id': 'x1', 'name': 'Bantama community field', 'surface': 'grass', 'size': '5-a-side', 'town': 'Kumasi', 'games': 3, 'comingUp': 1},
    ],
  },
  '/v1/pitches/x1/games': {
    'pitch': {'id': 'x1', 'name': 'Bantama community field', 'surface': 'grass', 'size': '5-a-side', 'town': 'Kumasi'},
    'games': [
      {
        'id': 'g1',
        'title': 'Saturday 5-a-side',
        'kind': 'match',
        'startsAt': '${_d(2)}T16:00:00Z',
        'players': 10,
        'interested': 7,
        'pitch': {'id': 'x1', 'name': 'Bantama community field', 'surface': 'grass', 'size': '5-a-side', 'town': 'Kumasi'},
        'host': {'shirtName': 'A. MENSAH', 'line': 'CM · U17 · Ashanti'},
      },
    ],
    'canJoin': true,
  },
  '/v1/challenges/tries/v2': {
    'challengeId': 'wall_passes_weak',
    'name': 'Weak-foot wall passes',
    'videoId': 'v2',
    'counting': false,
    'unit': '',
    'lower': false,
    'thisTry': 19,
    'lastBest': 15,
    'newBest': true,
    'average': 14,
    'best': 24,
    'players': 312,
  },
  '/v1/players': {
    'players': <Object>[],
    'nearYou': [
      {'id': 'u2', 'shirtName': 'Kojo M.', 'initials': 'KM', 'position': 'CM', 'ageGroup': 'U17', 'region': 'Ashanti'},
      {'id': 'u3', 'shirtName': 'Kwesi B.', 'initials': 'KB', 'position': 'CB', 'ageGroup': 'U17', 'region': 'Ashanti', 'following': true},
      {'id': 'u4', 'shirtName': 'Nana A.', 'initials': 'NA', 'position': 'RW', 'ageGroup': 'U17', 'region': 'Ashanti'},
    ],
  },
  '/v1/players/u2': {
    'player': {'id': 'u2', 'shirtName': 'Kojo Mensah', 'initials': 'KM', 'position': 'CM', 'ageGroup': 'U17', 'region': 'Ashanti', 'under18': true,
      'style': 'Box-to-box', 'level': 'Academy', 'foot': 'left', 'positions': ['CM', 'DM'], 'shirtNumber': 6},
    'clips': 18,
    'respect': 1200,
    'followers': 340,
    'posts': <Object>[],
  },
  '/v1/notifications': {
    'items': [
      {'id': 'n1', 'kind': 'reviews', 'group': 'pep', 'title': "Pep's read on Sunday match, 2nd half is ready", 'body': '3 tips, starting at 12:40', 'createdAt': DateTime.now().toUtc().toIso8601String()},
      {'id': 'n2', 'kind': 'respect', 'group': 'activity', 'title': 'Ama and 3 others gave you respect', 'body': 'On your video', 'createdAt': '2026-11-20T10:00:00Z', 'read': true},
    ],
    'unread': 1,
  },
  '/v1/guardian': {
    'needed': true,
    'status': 'approved',
    'name': 'Ama',
    'phone': '+233 24 ••• 4567',
    'permissions': {'account': true, 'post': true, 'shareCard': true, 'search': false, 'games': false},
    'statuses': {'post': 'granted', 'shareCard': 'granted', 'search': 'revoked', 'games': 'pending'},
    'requests': <Object>[],
  },
};

/// A brand-new player: no clips, no tests yet (the canvas's "day one" boards).
const dayOneFixtures = <String, Object>{
  '/v1/videos': <Object>[],
  '/v1/progress': <String, Object>{},
  // What the server really gives a new account with no position (Stage 3
  // refinement 1): a starter focus and a test tied to it, no video needed.
  '/v1/focus': {
    'focus': [
      {'id': 'passing_forward', 'name': 'Passing forward', 'group': 'Skills', 'trend': 'new', 'state': 'not_seen', 'reason': 'starter',
       'what': 'Passes that move the ball up the pitch.', 'why': 'Forward passes are how a team gets near the goal.'},
      {'id': 'ball_mastery', 'name': 'Ball mastery', 'group': 'Skills', 'trend': 'new', 'state': 'not_seen', 'reason': 'starter'},
    ],
    'nextTest': {'drill': 'wall_passes', 'name': 'Wall-pass test', 'date': null, 'purpose': "Measures passing forward, one of the skills you're working on."},
  },
  '/v1/saved': {'posts': <Object>[]},
};

/// The sample player with another goal (and any other profile fields), for
/// the per-goal tests and pictures (UX spec v1.1 Stage 2).
Map<String, Object> meWith({String? goal, Map<String, Object?> profile = const {}, Map<String, Object?> top = const {}}) {
  final me = jsonDecode(jsonEncode(fixtures['/v1/me'])) as Map<String, dynamic>;
  final p = me['profile'] as Map<String, dynamic>;
  if (goal != null) p['goal'] = goal;
  p.addAll(profile);
  me.addAll(top);
  return me.cast<String, Object>();
}

/// A genuinely new account for [goal] (Stage 2 refinement 7): only what the
/// person typed on the first page (name, date of birth, shirt name). No club,
/// position, level, foot, height, measurements, videos, saved posts or team
/// days, and the plan the server would really make for that goal.
Map<String, Object> freshMe(String goal) => meWith(goal: goal, profile: {
      'birthDate': '2006-05-02',
      'age': 20,
      'sex': null,
      'positions': <String>[],
      'region': null,
      'town': null,
      'foot': null,
      'heightM': null,
      'level': null,
      'style': null,
      'weakFoot': null,
      'guardianConsent': false,
    }, top: {
      'needsGuardian': false,
      'guardianStatus': 'none',
    });

/// The card a new adult account gets back (GET /v1/card).
Map<String, Object> freshCard() {
  final c = jsonDecode(jsonEncode(fixtures['/v1/card'])) as Map<String, dynamic>;
  c['link'] = {'on': false, 'url': 'https://tracka.app/c/abc123def4'};
  c['portfolio'] = <String>[];
  (c['card'] as Map<String, dynamic>)
    ..['ageGroup'] = 'Adult'
    ..['positions'] = <String>[]
    ..['positionName'] = null
    ..['foot'] = null
    ..['level'] = null
    ..['style'] = null
    ..['pepSees'] = <String>[]
    ..['bests'] = <Object>[]
    ..['skills'] = <Object>[]
    ..['comparedWith'] = ''
    ..['clips'] = <Object>[];
  return c.cast<String, Object>();
}

/// The week as the server sends it for [goal]: Casual (not opted in) and
/// Explorer get no Pep sessions (store.plan_sessions); a fresh account has
/// no team days; a returning Push player has team training today.
Map<String, Object> weekFor(String goal, {bool fresh = false}) {
  final w = jsonDecode(jsonEncode(fixtures['/v1/week'])) as Map<String, dynamic>;
  final noPlan = const ['fun', 'looking', 'discover', 'play'].contains(goal);
  if (noPlan) w['sessionsPerWeek'] = 0;
  for (final d in (w['days'] as List).cast<Map<String, dynamic>>()) {
    final items = (d['items'] as List).cast<Map<String, dynamic>>();
    items.removeWhere((i) => (noPlan && i['kind'] == 'pep') || (fresh && i['kind'] == 'match'));
    if (fresh) d['matchDay'] = false;
    // Push, returning: team training today. As on the server, Pep's session
    // isn't on a team day, so today's session moves to tomorrow.
    if (goal == 'standout' && !fresh && d['isToday'] == true) {
      items.removeWhere((i) => i['kind'] == 'pep');
      items.add({'id': 'team-1', 'kind': 'team', 'title': 'Team training', 'status': 'planned', 'time': '17:00'});
    }
    if (goal == 'standout' && !fresh && d['date'] == _d(1)) {
      items.add({'id': 'pep-y', 'kind': 'pep', 'title': 'Scanning rondo and turns', 'status': 'planned', 'durationMin': 30, 'mode': 'normal'});
    }
  }
  return w.cast<String, Object>();
}

/// Every request the fake server got: (method, path, body). Tests read it
/// to check what the app saved.
final sentRequests = <(String, String, String)>[];

http.Client fakeServer({Map<String, Object> overrides = const {}}) => MockClient((req) async {
      final path = req.url.path;
      sentRequests.add((req.method, path, req.body));
      // A new event comes back as the server would send it (an id added).
      if (req.method == 'POST' && path == '/v1/events') {
        return http.Response(jsonEncode({'id': 'e-new', ...jsonDecode(req.body) as Map<String, dynamic>}), 200, headers: {'content-type': 'application/json'});
      }
      final body = overrides[path] ?? fixtures[path] ?? (path.startsWith('/v1/') ? <String, Object>{} : null);
      if (body == null) return http.Response('not found', 404);
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });

Future<AppState> readyState({bool dayOne = false, bool fresh = false, String? goal, Map<String, Object> extra = const {}}) async {
  final overrides = <String, Object>{
    if (dayOne || fresh) ...dayOneFixtures,
    if (goal != null) '/v1/me': fresh ? freshMe(goal) : meWith(goal: goal),
    if (goal != null) '/v1/week': weekFor(goal, fresh: fresh),
    // A new account has no reviews, tips or measured skills either.
    if (fresh) '/v1/tips': <Object>[],
    if (fresh) '/v1/coach': {'clipsUploaded': 0, 'clipsAnalysed': 0},
    // ...and a card that matches them: adult, no position, nothing measured
    // (the old fixture said U17 next to age 20: Stage 5 carry-over).
    if (fresh) '/v1/card': freshCard(),
    ...extra,
  };
  final api = ApiClient(client: fakeServer(overrides: overrides), cache: MemoryCache());
  final s = AppState(api: api, net: FakeNet());
  s.me = await api.me();
  s.meta = await api.meta();
  s.stage = Stage.ready;
  await s.refresh();
  return s;
}

final screens = <String, Widget Function()>{
  'Welcome': () => const WelcomeScreen(),
  'Sign up: phone': () => const PhoneScreen(),
  'Sign up: email': () => const AuthScreen(signUp: true),
  'Log in': () => const AuthScreen(signUp: false),
  'Tabs: Home': () => const Shell(),
  'Tabs: Pitchside': () => const Shell(initialTab: 1),
  'Tabs: Pep': () => const Shell(initialTab: 2),
  'Tabs: Me': () => const Shell(initialTab: 3),
  'Customise home': () => const CustomiseHomeScreen(),
  'Customise': () => const CustomiseScreen(),
  'Focus and tests': () => const FocusScreen(),
  'Reviews': () => const ReviewsScreen(),
  'Tips': () => const TipsScreen(),
  'Share your card': () => const ShareCardScreen(),
  'Privacy': () => const PrivacyScreen(),
  'Settings': () => const SettingsScreen(),
  'Accessibility': () => const AccessibilityScreen(),
  'Your data': () => const DataScreen(),
  'Help': () => const HelpScreen(),
  'Notifications': () => const NotificationsScreen(),
  'Notification settings': () => const NotificationSettingsScreen(),
  'Your guardian': () => const GuardianScreen(),
  'Uploads': () => const UploadsScreen(),
  'Your videos': () => const VideosScreen(),
  'Search players': () => const SearchScreen(),
  'Schedule': () => const WeekScreen(),
  'Sessions': () => const SessionsScreen(),
  'Health': () => const HealthScreen(),
};

void main() {
  for (final width in [360.0, 390.0, 412.0, 430.0]) {
    for (final (label, textScale, contrast) in [('normal text', 1.0, false), ('XL text', 1.3, false), ('higher contrast', 1.0, true)]) {
      testWidgets('every main screen fits at $width px, $label', (tester) async {
        tester.view.physicalSize = Size(width * 3, 800 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final s = await tester.runAsync(readyState);
        for (final MapEntry(key: name, value: make) in screens.entries) {
          // Keep the full report of the first layout error, so a failure names the
          // widget and the file:line that overflowed.
          final errors = <FlutterErrorDetails>[];
          final previous = FlutterError.onError;
          FlutterError.onError = errors.add;
          await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
            value: s!,
            child: MaterialApp(
              theme: trackaTheme(),
              builder: (context, child) {
                Widget app = MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: child!);
                if (contrast) app = ColorFiltered(colorFilter: highContrastFilter, child: app);
                return app;
              },
              home: make(),
            ),
          ));
          // Let the fake API answer and the fades finish (pumpAndSettle would wait
          // forever on the loading skeleton's pulse).
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 200));
          }
          FlutterError.onError = previous;
          expect(errors.isEmpty ? null : errors.first.toString(), isNull, reason: '$name at $width px, $label');
          expect(tester.takeException(), isNull, reason: '$name at $width px, $label');
          // Fitting isn't enough: a part that grows too big hides the rest without
          // any error. The tab bar must stay a bar at the bottom of the screen.
          if (name.startsWith('Tabs')) {
            final bar = tester.getRect(find.byType(TabBarT));
            expect(bar.height, lessThan(140), reason: 'tab bar height at $width px, $label');
            expect(bar.bottom, closeTo(800, 1), reason: 'tab bar sits at the bottom');
          }
        }
        await tester.pumpWidget(const SizedBox());
        s!.dispose();
      });
    }
  }
}


/// Stage 7g: a week with nothing today (no Pep session, no team, no match),
/// for tests about what a goal puts first when nothing is scheduled.
Map<String, Object> quietWeek(String goal) {
  final w = weekFor(goal);
  for (final d in ((w['days'] as List).cast<Map<String, dynamic>>())) {
    if (d['isToday'] == true) (d['items'] as List).clear();
  }
  return w;
}

/// No videos, so no new review leads Home.
const noReviews = <String, Object>{'/v1/videos': <Object>[]};
