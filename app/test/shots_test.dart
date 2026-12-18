// Pictures of the app's main screens, with the real fonts, at a 390 x 844
// phone. Not a pass/fail test: CI runs it with --update-goldens and saves the
// PNGs to the `app-shots` branch, so the screens can be put next to their
// boards on the design canvas and compared by eye (.github/workflows/app.yml).
//
// Run locally: flutter test --tags shots --update-goldens test/shots_test.dart
@Tags(['shots'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tracka/screens/auth_screen.dart';
import 'package:tracka/screens/onboarding_screen.dart';
import 'package:tracka/screens/review_screens.dart';
import 'package:tracka/screens/settings_screen.dart';
import 'package:tracka/api/models.dart';
import 'package:tracka/screens/games_screens.dart';
import 'package:tracka/screens/feed_screens.dart' show PlayerScreen, PostLiveScreen, PostScreen, SearchScreen;
import 'package:tracka/screens/pep_destinations.dart' show MyPlanScreen;
import 'package:tracka/screens/pep_screen.dart' show FocusScreen, NumberScreen, NumbersScreen, TestScreen;
import 'package:tracka/screens/profile_screen.dart' show EditProfileScreen, ProfileScreen;
import 'package:tracka/screens/saved_screen.dart';
import 'package:tracka/screens/card_screens.dart' show PlayerCardHero, PrivacyScreen, ShareCardScreen;
import 'package:tracka/screens/guardian_screens.dart' show GuardianScreen;
import 'package:tracka/screens/notifications_screen.dart' show NotificationsScreen;
import 'package:tracka/screens/uploads_screen.dart' show UploadsScreen;
import 'package:tracka/widgets/ds.dart';
import 'package:tracka/widgets/skill_areas_view.dart' show AreasScreen, PositionsScreen, SkillScreen;
import 'package:tracka/screens/pitchside_screen.dart' show AllChallengesScreen, ChallengeRecordScreen, ChallengeResultScreen;
import 'package:tracka/screens/training_screens.dart';
import 'package:tracka/screens/shell.dart';
import 'package:tracka/screens/home_screen.dart' show CustomiseHomeScreen;
import 'package:tracka/screens/upload_screen.dart' show UploadScreen;
import 'package:tracka/state/app_state.dart';
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/pep.dart';
import 'package:tracka/widgets/home_parts.dart' show MiniTile;
import 'package:tracka/widgets/reels_row.dart' show ReelCard;
import 'package:tracka/widgets/tour.dart' show TourKeys;

import 'screens_test.dart' show fixtures, meWith, noReviews, quietWeek, readyState, weekFor;

Map<String, Object> _withCountdown(String title, String kind) {
  final p = jsonDecode(jsonEncode(fixtures['/v1/progress'])) as Map<String, dynamic>;
  (p['countdown'] as Map<String, dynamic>)
    ..['title'] = title
    ..['kind'] = kind;
  return p.cast<String, Object>();
}

Map<String, Object> _meWithSettings(String goal, Map<String, Object> settings, {bool positions = true}) {
  final me = jsonDecode(jsonEncode(meWith(goal: goal, profile: {if (!positions) 'positions': <String>[]}))) as Map<String, dynamic>;
  (me['settings'] as Map<String, dynamic>).addAll(settings);
  return me.cast<String, Object>();
}

/// GET /v1/meta from a Stage 7 server: the launch goals on offer.
Map<String, Object> _launchMeta() {
  final m = jsonDecode(jsonEncode(fixtures['/v1/meta'])) as Map<String, dynamic>;
  m['offeredGoals'] = ['discover', 'improve', 'play', 'looking'];
  return m.cast<String, Object>();
}

Map<String, Object> _weekWith({required int sessions}) {
  final w = jsonDecode(jsonEncode(fixtures['/v1/week'])) as Map<String, dynamic>;
  w['sessionsPerWeek'] = sessions;
  return w.cast<String, Object>();
}

/// Thumbnails for a returning account's videos and posts. In the app they
/// come from storage; here the fake network below answers every
/// `https://example.com/thumbs/<name>.jpg` with one of the bundled photos, so
/// the real Image.network path draws a real picture (fresh accounts have no
/// videos, so they never get one).
const _thumbs = {'v1': 'match', 'p1': 'keepy-ups'};

Map<String, Object> _returningMedia() {
  List<Object> withThumb(Object list) => [
        for (final x in (jsonDecode(jsonEncode(list)) as List).cast<Map<String, dynamic>>())
          {...x, if (_thumbs.containsKey(x['id'])) 'thumbnailUrl': 'https://example.com/thumbs/${x['id']}.jpg'},
      ];
  final feed = jsonDecode(jsonEncode(fixtures['/v1/feed'])) as Map<String, dynamic>;
  final saved = jsonDecode(jsonEncode(fixtures['/v1/saved'])) as Map<String, dynamic>;
  return {
    '/v1/videos': withThumb(fixtures['/v1/videos']!),
    '/v1/feed': {...feed, 'posts': withThumb(feed['posts'] as Object)},
    '/v1/saved': {...saved, 'posts': withThumb(saved['posts'] as Object)},
  };
}

/// Every image request gets the bundled photo named in [_thumbs].
class _ThumbNet extends HttpOverrides {
  _ThumbNet(this.photos);

  final Map<String, List<int>> photos;

  @override
  HttpClient createHttpClient(SecurityContext? context) => _ThumbClient(photos);
}

class _ThumbClient implements HttpClient {
  _ThumbClient(this.photos);

  final Map<String, List<int>> photos;

  @override
  bool autoUncompress = true;

  Future<HttpClientRequest> _open(Uri url) async {
    final id = url.pathSegments.last.split('.').first;
    return _ThumbRequest(photos[_thumbs[id]] ?? const []);
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) => _open(url);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) => _open(url);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ThumbRequest implements HttpClientRequest {
  _ThumbRequest(this.bytes);

  final List<int> bytes;

  @override
  HttpHeaders get headers => _NoHeaders();

  @override
  Future<HttpClientResponse> close() async => _ThumbResponse(bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ThumbResponse extends Stream<List<int>> implements HttpClientResponse {
  _ThumbResponse(this.bytes);

  final List<int> bytes;

  @override
  int get statusCode => bytes.isEmpty ? 404 : 200;

  @override
  int get contentLength => bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState => HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData, {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.fromIterable([bytes]).listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<void> _loadThumbs() async {
  final photos = <String, List<int>>{};
  for (final name in _thumbs.values.toSet()) {
    photos[name] = (await rootBundle.load('assets/photos/$name.jpg')).buffer.asUint8List();
  }
  HttpOverrides.global = _ThumbNet(photos);
}

Future<void> _loadFonts() async {
  for (final (family, files) in [
    ('General Sans', ['GeneralSans-Regular', 'GeneralSans-Medium', 'GeneralSans-Semibold']),
    ('Clash Display', ['ClashDisplay-Semibold']),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(rootBundle.load('assets/fonts/$f.ttf'));
    }
    await loader.load();
  }
}

/// All 20 moods on one page, to compare with "Pep's 20 moods".
class _Moods extends StatelessWidget {
  const _Moods();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: GridView.count(
            crossAxisCount: 4,
            padding: const EdgeInsets.all(16),
            children: [
              for (final m in PepMood.values)
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  PepFace(m, size: 52, breathe: false),
                  const SizedBox(height: 6),
                  Text(m.name, style: const TextStyle(fontSize: 12, color: Tk.muted)),
                ]),
            ],
          ),
        ),
      );
}

void main() {
  setUpAll(() async {
    await _loadFonts();
    await _loadThumbs();
  });

  final shots = <String, Widget Function()>{
    '01-welcome': () => const WelcomeScreen(),
    '02-sign-up-phone': () => const PhoneScreen(),
    '03-sign-up-email': () => const AuthScreen(signUp: true),
    '04-log-in': () => const AuthScreen(signUp: false),
    '05-meet-pep': () => const OnboardingScreen(start: 'meet', goal: 'academy'),
    '06-step-1-personal': () => const OnboardingScreen(start: 'personal'),
    '07-step-2-location': () => const OnboardingScreen(start: 'location'),
    '08-step-3-journey': () => const OnboardingScreen(start: 'journey', goal: 'academy'),
    '09-step-4-profile': () => const OnboardingScreen(start: 'profile', goal: 'academy'),
    '10-step-5-schedule': () => const OnboardingScreen(start: 'schedule', goal: 'academy'),
    '10b-all-set': () => const OnboardingScreen(start: 'ready', goal: 'academy'),
    '11-home': () => const Shell(),
    '12-pitchside': () => const Shell(initialTab: 1),
    '13-pep': () => const Shell(initialTab: 2),
    '14-me': () => const Shell(initialTab: 3),
    '15-settings': () => const SettingsScreen(),
    // PREVIEW ONLY: the six candidate icon packs on the real Home, Settings,
    // Pep and Me (TIcon.pack is set from the name, below).
    for (final p in ['loop', 'duo', 'block', 'solid', 'soft', 'sticker']) ...{
      'pk-$p-home': () => const Shell(),
      'pk-$p-settings': () => const SettingsScreen(),
      'pk-$p-pep': () => const Shell(initialTab: 2),
      'pk-$p-me': () => const Shell(initialTab: 3),
    },
    '16-home-day-one': () => const Shell(),
    '17-pep-day-one': () => const Shell(initialTab: 2),
    '18-me-day-one': () => const Shell(initialTab: 3),
    '20-pep-moods': () => const _Moods(),
    '21-schedule': () => const WeekScreen(),
    '22-sessions': () => const SessionsScreen(),
    '23-health': () => const HealthScreen(),
    '24-reviews': () => const ReviewsScreen(),
    '25-tips': () => const TipsScreen(),
    '26-plan-a-game': () => const CreateGameScreen(),
    '27-game-created': () => GameCreatedScreen(
          game: Game(id: 'g1', title: 'Saturday 5-a-side', kind: 'match', startsAt: DateTime.now().add(const Duration(days: 2)), players: 10),
        ),
    '28-games-at-a-pitch': () => const PitchGamesScreen(pitchId: 'x1'),
    '29-pep-counted-it': () => const ChallengeResultScreen(videoId: 'v2'),
    '30-before-you-try': () => ChallengeRecordScreen(
          challenge: WeeklyChallenge(
            id: 'wall_passes_weak',
            name: 'Weak-foot wall passes',
            group: 'Skills',
            how: '',
            drill: 'wall_passes',
            endsOn: DateTime.now().add(const Duration(days: 3)),
            steps: const ['Stand 2 big steps from a wall', 'Phone 3 to 4 steps back, on its side', 'Pass for 30 seconds, weaker foot only'],
            best: '15',
            tries: 2,
            playersIn: 312,
          ),
        ),
    '31-search': () => const SearchScreen(),
    '32-player': () => const PlayerScreen(id: 'u2'),
    '33-event': () => GameScreen(
          game: Game(
            id: 'g1',
            title: '5-a-side at Asokwa astro',
            kind: 'match',
            startsAt: DateTime.now().add(const Duration(days: 2)),
            players: 10,
            interested: 10,
            hostName: 'Kojo M.',
            pitch: Place(id: 'x1', name: 'Asokwa astro', surface: 'astro', size: '5-a-side', town: 'Kumasi'),
          ),
        ),
    '34-all-challenges': () => const AllChallengesScreen(),
    '35-your-numbers': () => const NumbersScreen(),
    '36-one-number': () => NumberScreen(
          n: NumberSeries(metric: 'sprint_30m_s', label: '30 m sprint', unit: 's', lower: true, area: 'Body', latest: 4.6, best: 4.6, first: 5.1, results: [
            (date: DateTime(2026, 10, 19), value: 5.1, source: 'test'),
            (date: DateTime(2026, 11, 9), value: 4.8, source: 'test'),
            (date: DateTime(2026, 11, 26), value: 4.6, source: 'test'),
          ]),
        ),
    '37-four-areas': () => const AreasScreen(),
    '38-by-position': () => const PositionsScreen(),
    '39-plus-sheet': () => const _SheetOver(sheet: EditSheet(title: 'What do you want to do?', child: PlusMenu())),
    '40-post': () => const PostScreen(videoId: 'v1'),
    '41-its-live': () => const PostLiveScreen(),
    '42-focus': () => const FocusScreen(),
    '43-test': () => const TestScreen(drill: 'sprint_30m', name: '30 m sprint'),
    '44-edit-profile': () => const EditProfileScreen(),
    '45-share-card': () => const ShareCardScreen(),
    '46-privacy': () => const PrivacyScreen(),
    '47-guardian': () => const GuardianScreen(),
    '48-notifications': () => const NotificationsScreen(),
    '49-uploads': () => const UploadsScreen(),
    '50-your-data': () => const DataScreen(),
    '51-customise-home': () => const CustomiseHomeScreen(),
    '55-customise': () => const CustomiseScreen(),
    '52-add-a-clip': () => const UploadScreen(),
    // Round 9: the skill page, measured and not yet (example values).
    '53-skill': () => SkillScreen(
          group: 'Reading the game',
          comparedWith: '',
          item: SkillItem(
            id: 'scanning', name: 'Looking around', key: true, state: 'measured', band: 'above',
            average: '4.2 head checks a minute', confidence: 'medium', trend: 'growing', measurements: 3,
            what: 'Quick looks over your shoulder before the ball arrives, so you already know where everyone is.',
            why: 'Players who look more lose the ball less and pick a pass sooner.',
            howToMeasure: 'Film a match or a rondo from the side.',
          ),
        ),
    '54-skill-not-yet': () => SkillScreen(
          group: 'Skills',
          comparedWith: '',
          onFilm: () {},
          item: SkillItem(
            id: 'weak_foot', name: 'Weaker foot passing', key: false, state: 'not_seen',
            what: 'Passing with your weaker foot.', howToMeasure: 'Film 10 passes against a wall with each foot.',
          ),
        ),
  };

  // Stage 2: onboarding and Home for each of the six goals (UX spec v1.1).
  // g-<goal>-… pictures use that goal; Home is shown day one and returning.
  const goals = ['fun', 'school', 'academy', 'standout', 'better', 'looking'];
  for (final g in goals) {
    shots['g-$g-1-goal'] = () => OnboardingScreen(start: 'goal', goal: g);
    shots['g-$g-2-next'] = () => OnboardingScreen(
          start: switch (g) { 'fun' => 'casual', 'looking' => 'ready', _ => 'journey' },
          goal: g,
        );
    shots['g-$g-3-all-set'] = () => OnboardingScreen(start: 'ready', goal: g);
    shots['g-$g-home-day-one'] = () => const Shell(initialTab: 0);
    shots['g-$g-home-returning'] = () => const Shell(initialTab: 0);
  }
  shots['g-looking-landing'] = () => const Shell();

  // Stage 3: Pep for every goal, fresh and returning; the four destinations;
  // their empty states; and the states that change Pep (pain, a guardian
  // still to answer, Casual with a plan).
  for (final g in goals) {
    shots['g-$g-pep-fresh'] = () => const Shell(initialTab: 2);
    shots['g-$g-pep-returning'] = () => const Shell(initialTab: 2);
  }
  shots['g-standout-pep-plan'] = () => const MyPlanScreen();
  shots['g-academy-pep-focus'] = () => const FocusScreen();
  shots['g-academy-pep-feedback'] = () => const ReviewsScreen();
  shots['g-school-pep-progress'] = () => const NumbersScreen();
  shots['g-fun-pep-plan-fresh'] = () => const MyPlanScreen();
  shots['g-school-pep-focus-fresh'] = () => const FocusScreen();
  shots['g-better-pep-feedback-fresh'] = () => const ReviewsScreen();
  shots['g-better-pep-progress-fresh'] = () => const NumbersScreen();
  shots['g-standout-pep-pain'] = () => const Shell(initialTab: 2);
  shots['g-standout-home-pain'] = () => const Shell(initialTab: 0);

  // Stage 4: Pitchside, Me and the + menu for every goal; saved posts,
  // Activity, the Explorer community profile, uploads and permission states.
  for (final g in goals) {
    shots['g-$g-pitchside'] = () => const Shell(initialTab: 1);
    shots['g-$g-me-returning'] = () => const Shell(initialTab: 3);
    shots['g-$g-plus'] = () => const _SheetOver(sheet: EditSheet(title: 'What do you want to do?', child: PlusMenu()));
  }
  shots['g-looking-me-fresh'] = () => const Shell(initialTab: 3);
  shots['g-fun-me-fresh'] = () => const Shell(initialTab: 3);
  shots['g-looking-me-card'] = () => const Shell(initialTab: 3);
  shots['g-school-me-activity'] = () => const ProfileScreen(initialTab: 'activity');
  shots['g-academy-me-videos'] = () => const ProfileScreen(initialTab: 'clips');
  shots['g-looking-saved'] = () => const SavedScreen();
  shots['g-looking-saved-fresh'] = () => const SavedScreen();
  shots['g-school-upload'] = () => const UploadScreen();
  shots['g-looking-upload-review'] = () => const UploadScreen(review: true);
  shots['g-fun-plus-minor'] = () => const _SheetOver(sheet: EditSheet(title: 'What do you want to do?', child: PlusMenu()));
  shots['g-academy-me-minor-pending'] = () => const Shell(initialTab: 3);
  shots['g-school-home-pain'] = () => const Shell(initialTab: 0);
  shots['g-standout-plan-pain'] = () => const MyPlanScreen();
  shots['g-fun-pep-plan-on'] = () => const Shell(initialTab: 2);
  shots['g-academy-pep-minor-pending'] = () => const Shell(initialTab: 2);
  shots['g-under18-paused'] = () => const OnboardingScreen(start: 'personal');

  // Stage 7, launch scope: the three launch journeys (a server that offers
  // them), fresh and returning, plus the states that matter for them. Explore
  // is the g-looking-… set above. g-fun-1-goal shows what a Stage 6 server
  // (no offered list) still gets: the six goals.
  const launch = ['discover', 'improve', 'play'];
  for (final g in launch) {
    shots['g-$g-1-goal'] = () => OnboardingScreen(start: 'goal', goal: g);
    shots['g-$g-2-next'] = () => OnboardingScreen(start: switch (g) { 'discover' => 'profile', 'improve' => 'plays', _ => 'casual' }, goal: g);
    shots['g-$g-3-all-set'] = () => OnboardingScreen(start: 'ready', goal: g);
    shots['g-$g-home-day-one'] = () => const Shell(initialTab: 0);
    shots['g-$g-home-returning'] = () => const Shell(initialTab: 0);
    shots['g-$g-pep-fresh'] = () => const Shell(initialTab: 2);
    shots['g-$g-pep-returning'] = () => const Shell(initialTab: 2);
    shots['g-$g-me-fresh'] = () => const Shell(initialTab: 3);
    shots['g-$g-me-returning'] = () => const Shell(initialTab: 3);
  }
  shots['g-launch-goal-empty'] = () => const OnboardingScreen(start: 'goal');
  shots['g-improve-home-team'] = () => const Shell(initialTab: 0);
  shots['g-improve-pep-plan'] = () => const MyPlanScreen();
  shots['g-improve-pep-plan-off'] = () => const MyPlanScreen();
  shots['g-discover-me-minor'] = () => const Shell(initialTab: 3);

  // Stage 7d: the whole Home, tall, for each launch goal and Explore: a new
  // account (day one), a returning one, and an existing account that just
  // switched to the goal (its history, but nothing of the new goal's yet).
  for (final g in [...launch, 'looking']) {
    shots['g-$g-home-full-day-one'] = () => const Shell(initialTab: 0);
    shots['g-$g-home-full-returning'] = () => const Shell(initialTab: 0);
    shots['g-$g-home-full-switched'] = () => const Shell(initialTab: 0);
  }

  // Stage 7g: Home's priority ladder, one picture per rung (Improve, tall).
  for (final rung in ['safety', 'match', 'team', 'soon', 'session', 'review', 'goal']) {
    shots['g-improve-home-full-priority-$rung'] = () => const Shell(initialTab: 0);
  }
  // The same rule for Get discovered: a match today beats profile preparation.
  shots['g-discover-home-full-priority-match'] = () => const Shell(initialTab: 0);

  for (final MapEntry(key: name, value: make) in shots.entries) {
    testWidgets('picture: $name', (tester) async {
      TIcon.pack = name.startsWith('pk-') ? name.split('-')[1] : null;
      addTearDown(() => TIcon.pack = null);
      tester.view.physicalSize = Size(390 * 3, (name.contains('home-full') ? 2000 : 844) * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final goal = name.startsWith('g-') ? [...goals, ...launch].where((g) => name.startsWith('g-$g-')).firstOrNull : null;
      final launched = launch.contains(goal) || name.startsWith('g-launch');
      // Onboarding and day one are a genuinely new account (refinement 7).
      final fresh = goal != null && (name.contains('fresh') || name.contains('day-one') || RegExp(r'-[123]-').hasMatch(name) || name == 'g-under18-paused');
      final s = (await tester.runAsync(() => readyState(
            dayOne: name.contains('day-one'),
            fresh: fresh,
            goal: goal,
            extra: {
              if (!fresh && !name.contains('day-one')) ..._returningMedia(),
              // A Stage 7 server offers the launch goals.
              if (launched) '/v1/meta': _launchMeta(),
              if (name == 'g-improve-home-team') '/v1/me': _meWithSettings('improve', {'playsWith': 'team'}),
              // Stage 7g priority pictures: one rung each.
              if (name.contains('-priority-')) ..._priority(goal!, name.split('-priority-').last),
              // Just switched: the account's videos and Pitchside, but no focus
              // or results for this goal yet; Improve's plan freshly on.
              if (name.endsWith('home-full-switched')) '/v1/focus': {'focus': <Object>[]},
              if (name == 'g-improve-home-full-switched') '/v1/week': _weekWith(sessions: 3),
              if (name == 'g-improve-home-team') '/v1/week': weekFor('standout'),
              if (name == 'g-improve-pep-plan-off') '/v1/week': _weekWith(sessions: 0),
              // A 16-year-old whose guardian hasn't said yes to sharing yet.
              if (name == 'g-discover-me-minor')
                '/v1/me': meWith(goal: 'discover', top: {
                  'permissions': {'account': true, 'post': true, 'shareCard': false, 'search': false, 'games': false},
                }),
              if (name == 'g-under18-paused') '/v1/me': meWith(top: {'under18Signup': false}),
              // A Trial-ready player who set their trial date.
              if (name.endsWith('-pain')) '/v1/health': {'status': 'pain'},
              if (name == 'g-fun-pep-plan-on') '/v1/week': _weekWith(sessions: 1),
              if (name == 'g-looking-me-card') '/v1/me': _meWithSettings('looking', {'playerCard': true}, positions: false),
              if (name == 'g-fun-plus-minor')
                '/v1/me': meWith(goal: 'fun', top: {
                  'permissions': {'account': true, 'post': false, 'shareCard': false, 'search': false, 'games': false},
                }),
              if (name == 'g-academy-me-minor-pending')
                '/v1/me': meWith(goal: 'academy', top: {
                  'needsGuardian': true,
                  'guardianStatus': 'pending',
                  'permissions': {'account': false, 'post': false, 'shareCard': false, 'search': false, 'games': false},
                }),
              if (name == 'g-academy-pep-minor-pending') '/v1/me': meWith(goal: 'academy', top: {'needsGuardian': true, 'guardianStatus': 'pending'}),
              if (goal == 'school' && !fresh) '/v1/progress': _withCountdown('School team trials', 'school'),
            },
          )))!;
      await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: s,
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: trackaTheme(), home: make()),
      ));
      // Real time for pictures to load and decode (thumbnails, photos).
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
      await tester.pumpWidget(const SizedBox());
      s.dispose();
    });
  }

  // Stage 7f: motion clips. Each transition is recorded frame by frame on
  // the test clock (33 ms apart, about 30 frames a second) and saved as
  // shots/motion-<clip>-NNN.png; CI's pictures branch keeps them, and they
  // are joined into short videos for review. The clock is exact, so a clip
  // shows the real curves, not how fast this computer happens to draw.
  group('motion', () {
    Future<AppState> open(WidgetTester t, Widget home) async {
      t.view.physicalSize = const Size(390 * 2, 844 * 2);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final s = (await t.runAsync(() => readyState(goal: 'improve', extra: {..._returningMedia(), '/v1/meta': _launchMeta()})))!;
      await t.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: s,
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: trackaTheme(), home: home),
      ));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 250));
      }
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump();
      return s;
    }

    final frame = <String, int>{};
    Future<void> rec(WidgetTester t, String clip, int n) async {
      for (var i = 0; i < n; i++) {
        final f = frame[clip] = (frame[clip] ?? -1) + 1;
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/motion-$clip-${f.toString().padLeft(3, '0')}.png'));
        await t.pump(const Duration(milliseconds: 33));
      }
    }

    Future<void> close(WidgetTester t, AppState s) async {
      await t.pumpWidget(const SizedBox());
      s.dispose();
    }

    Future<void> toTiles(WidgetTester t) async {
      await t.scrollUntilVisible(find.byKey(TourKeys.progress), 300, scrollable: find.byType(Scrollable).first);
      await t.pump(const Duration(milliseconds: 400));
    }

    testWidgets('motion: press', (t) async {
      final s = await open(t, const Shell());
      await toTiles(t);
      final tile = find.descendant(of: find.byKey(TourKeys.progress), matching: find.byType(MiniTile)).first;
      final g = await t.startGesture(t.getCenter(tile));
      await rec(t, 'press', 5);
      await g.cancel();
      await rec(t, 'press', 9);
      await close(t, s);
    });

    testWidgets('motion: card into page and back', (t) async {
      final s = await open(t, const Shell());
      await toTiles(t);
      await t.tap(find.descendant(of: find.byKey(TourKeys.progress), matching: find.byType(MiniTile)).first, warnIfMissed: false);
      await rec(t, 'card-to-page', 15);
      await t.pump(const Duration(milliseconds: 400));
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await rec(t, 'card-to-page', 12);
      await close(t, s);
    });

    testWidgets('motion: tab switch', (t) async {
      final s = await open(t, const Shell());
      await rec(t, 'tabs', 2);
      await t.tap(find.text('Pitchside').last, warnIfMissed: false);
      await rec(t, 'tabs', 10);
      await close(t, s);
    });

    testWidgets('motion: sheet up, dragged down', (t) async {
      final s = await open(t, const Shell());
      await t.tap(find.byKey(TourKeys.plus), warnIfMissed: false);
      await rec(t, 'sheet', 12);
      await t.pump(const Duration(milliseconds: 300));
      final g = await t.startGesture(t.getCenter(find.text('What do you want to do?')));
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(0, 22));
        await rec(t, 'sheet', 1);
      }
      await g.up();
      await rec(t, 'sheet', 12);
      // And now pulled further: it closes from where it is.
      final g2 = await t.startGesture(t.getCenter(find.text('What do you want to do?')));
      for (var i = 0; i < 5; i++) {
        await g2.moveBy(const Offset(0, 40));
        await rec(t, 'sheet', 1);
      }
      await g2.up();
      await rec(t, 'sheet', 10);
      await close(t, s);
    });

    // Stage 7g: tabs follow the finger. Drag halfway, reverse, then flick
    // through; the page and the indicator move with the finger.
    testWidgets('motion: swipe tabs', (t) async {
      final s = await open(t, const Shell(initialTab: 3));
      final pages = find.byType(PageView).first;
      final g = await t.startGesture(t.getCenter(pages));
      await rec(t, 'swipe-tabs', 2);
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(-30, 0));
        await rec(t, 'swipe-tabs', 1);
      }
      for (var i = 0; i < 4; i++) {
        await g.moveBy(const Offset(30, 0));
        await rec(t, 'swipe-tabs', 1);
      }
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(-45, 0));
        await rec(t, 'swipe-tabs', 1);
      }
      await g.up();
      await rec(t, 'swipe-tabs', 14);
      await close(t, s);
    });

    // Stage 7g: back goes to the tab you came from. Home → Pep → Me, then
    // back (Me → Pep), back again (Pep → Home).
    testWidgets('motion: back between tabs', (t) async {
      final s = await open(t, const Shell());
      await rec(t, 'back-tabs', 2);
      await t.tap(find.text('Pep').last, warnIfMissed: false);
      await rec(t, 'back-tabs', 10);
      await t.tap(find.text('Me').last, warnIfMissed: false);
      await rec(t, 'back-tabs', 10);
      await t.binding.handlePopRoute();
      await rec(t, 'back-tabs', 10);
      await t.binding.handlePopRoute();
      await rec(t, 'back-tabs', 10);
      await close(t, s);
    });

    // Stage 7g: a page opened from a tab; back closes it and you're where
    // you were (Pep, same scroll), not on Home.
    testWidgets('motion: back from a page', (t) async {
      final s = await open(t, const Shell(initialTab: 2));
      await t.tap(find.text('My focus').first, warnIfMissed: false);
      await rec(t, 'back-page', 12);
      await t.binding.handlePopRoute();
      await rec(t, 'back-page', 12);
      await close(t, s);
    });

    testWidgets('motion: card flip', (t) async {
      final s = await open(t, const Shell(initialTab: 3));
      await t.tap(find.byType(PlayerCardHero).first, warnIfMissed: false);
      await rec(t, 'card-flip', 26);
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.byType(PlayerCardHero).first, warnIfMissed: false);
      await rec(t, 'card-flip', 26);
      await close(t, s);
    });

    testWidgets('motion: reel into the feed', (t) async {
      final s = await open(t, const Shell());
      await t.scrollUntilVisible(find.byType(ReelCard), 300, scrollable: find.byType(Scrollable).first);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -260));
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.byType(ReelCard).first, warnIfMissed: false);
      await rec(t, 'reel-to-feed', 15);
      await close(t, s);
    });

    testWidgets('motion: photo parallax while scrolling', (t) async {
      final s = await open(t, const Shell());
      final g = await t.startGesture(const Offset(195, 600));
      for (var i = 0; i < 24; i++) {
        await g.moveBy(const Offset(0, -12));
        await rec(t, 'parallax', 1);
      }
      await g.up();
      await rec(t, 'parallax', 6);
      await close(t, s);
    });

    testWidgets('motion: tabs keep their place', (t) async {
      final s = await open(t, const Shell());
      await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await t.pump(const Duration(milliseconds: 600));
      await rec(t, 'tabs-keep', 3);
      await t.tap(find.text('Pitchside').last, warnIfMissed: false);
      await rec(t, 'tabs-keep', 9);
      await t.tap(find.text('Home').last, warnIfMissed: false);
      await rec(t, 'tabs-keep', 10);
      await close(t, s);
    });

    testWidgets('motion: Pep changes mood, then cheers', (t) async {
      final mood = ValueNotifier(PepMood.reading);
      final s = await open(
        t,
        Scaffold(
          body: Center(child: ValueListenableBuilder<PepMood>(valueListenable: mood, builder: (_, m, __) => PepFace(m, size: 140))),
        ),
      );
      await rec(t, 'pep', 3);
      mood.value = PepMood.happy;
      await rec(t, 'pep', 9);
      await t.pump(const Duration(milliseconds: 300));
      PepFace.cheer();
      await rec(t, 'pep', 15);
      await close(t, s);
    });
  });

  tearDownAll(() {
    // A marker so CI knows the pictures were written by this run.
    File('test/shots/.made').writeAsStringSync(DateTime.now().toIso8601String());
  });
}


/// A sheet over a dimmed screen, to picture half-screen sheets.
class _SheetOver extends StatelessWidget {
  const _SheetOver({required this.sheet});

  final Widget sheet;

  @override
  Widget build(BuildContext context) => Stack(children: [
        const Shell(),
        const Positioned.fill(child: ColoredBox(color: Color(0xB8000000))),
        Align(alignment: Alignment.bottomCenter, child: sheet),
      ]);
}



/// Stage 7g: the fixtures for one rung of Home's priority ladder.
Map<String, Object> _priority(String goal, String rung) {
  final week = quietWeek(goal);
  final today = ((week['days'] as List).cast<Map<String, dynamic>>()).firstWhere((d) => d['isToday'] == true);
  final items = today['items'] as List;
  final tomorrow = ((week['days'] as List).cast<Map<String, dynamic>>()).where((d) => d['isToday'] != true && DateTime.parse(d['date'] as String).isAfter(DateTime.now())).firstOrNull;
  switch (rung) {
    case 'match':
      items.add({'id': 'm-today', 'kind': 'match', 'title': 'League match vs Kotoko U17', 'status': 'planned', 'time': '15:00'});
      items.add({'id': 'pep-today', 'kind': 'pep', 'title': 'Scanning rondo and turns', 'status': 'planned', 'durationMin': 20, 'mode': 'light'});
    case 'team':
      items.add({'id': 't-today', 'kind': 'team', 'title': 'Team training', 'status': 'planned', 'time': '17:00'});
    case 'soon':
      (tomorrow?['items'] as List?)?.add({'id': 'm-soon', 'kind': 'match', 'title': 'League match vs Kotoko U17', 'status': 'planned', 'time': '15:00'});
    case 'session':
      items.add({'id': 'pep-today', 'kind': 'pep', 'title': 'Scanning rondo and turns', 'status': 'planned', 'durationMin': 30, 'mode': 'normal'});
  }
  return {
    '/v1/week': week,
    if (rung != 'review') ...noReviews,
    if (rung == 'safety') '/v1/health': {'status': 'pain'},
  };
}
