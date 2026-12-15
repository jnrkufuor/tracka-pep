// Pictures of the app's main screens, with the real fonts, at a 390 x 844
// phone. Not a pass/fail test: CI runs it with --update-goldens and saves the
// PNGs to the `app-shots` branch, so the screens can be put next to their
// boards on the design canvas and compared by eye (.github/workflows/app.yml).
//
// Run locally: flutter test --tags shots --update-goldens test/shots_test.dart
@Tags(['shots'])
library;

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
import 'package:tracka/screens/pep_screen.dart' show FocusScreen, NumberScreen, NumbersScreen, TestScreen;
import 'package:tracka/screens/profile_screen.dart' show EditProfileScreen;
import 'package:tracka/screens/card_screens.dart' show PrivacyScreen, ShareCardScreen;
import 'package:tracka/screens/guardian_screens.dart' show GuardianScreen;
import 'package:tracka/screens/notifications_screen.dart' show NotificationsScreen;
import 'package:tracka/screens/uploads_screen.dart' show UploadsScreen;
import 'package:tracka/widgets/ds.dart';
import 'package:tracka/widgets/skill_areas_view.dart' show AreasScreen, PositionsScreen;
import 'package:tracka/screens/pitchside_screen.dart' show AllChallengesScreen, ChallengeRecordScreen, ChallengeResultScreen;
import 'package:tracka/screens/training_screens.dart';
import 'package:tracka/screens/shell.dart';
import 'package:tracka/screens/home_screen.dart' show CustomiseHomeScreen;
import 'package:tracka/screens/upload_screen.dart' show UploadScreen;
import 'package:tracka/state/app_state.dart';
import 'package:tracka/theme/theme.dart';
import 'package:tracka/widgets/pep.dart';

import 'screens_test.dart' show fixtures, readyState;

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

const goals = ['fun', 'school', 'academy', 'standout', 'better', 'looking'];

Map<String, Object> _withCountdown(String title, String kind) {
  final p = jsonDecode(jsonEncode(fixtures['/v1/progress'])) as Map<String, dynamic>;
  (p['countdown'] as Map<String, dynamic>)
    ..['title'] = title
    ..['kind'] = kind;
  return p.cast<String, Object>();
}

void main() {
  setUpAll(_loadFonts);

  final shots = <String, Widget Function()>{
    '01-welcome': () => const WelcomeScreen(),
    '02-sign-up-phone': () => const PhoneScreen(),
    '03-sign-up-email': () => const AuthScreen(signUp: true),
    '04-log-in': () => const AuthScreen(signUp: false),
    '05-meet-pep': () => const OnboardingScreen(),
    '06-step-1-personal': () => const OnboardingScreen(startPage: 1),
    '07-step-2-location': () => const OnboardingScreen(startPage: 2),
    '08-step-3-journey': () => const OnboardingScreen(startPage: 3),
    '09-step-4-profile': () => const OnboardingScreen(startPage: 4),
    '10-step-5-schedule': () => const OnboardingScreen(startPage: 5),
    '10b-all-set': () => const OnboardingScreen(startPage: 7),
    '11-home': () => const Shell(),
    '12-pitchside': () => const Shell(initialTab: 1),
    '13-pep': () => const Shell(initialTab: 2),
    '14-me': () => const Shell(initialTab: 3),
    '15-settings': () => const SettingsScreen(),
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
    '39-plus-sheet': () => const _SheetOver(sheet: _PlusSheetBody()),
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
    '52-add-a-clip': () => const UploadScreen(),
  };

  // Matched-fixture run: only the tab screens, plus Home and Pep for each
  // goal, fresh and returning, with the same data Stage 6 is pictured with.
  shots.removeWhere((k, _) => !const {'11-home', '12-pitchside', '13-pep', '14-me', '16-home-day-one', '17-pep-day-one', '18-me-day-one'}.contains(k));
  for (final g in goals) {
    shots['g-$g-home-day-one'] = () => const Shell(initialTab: 0);
    shots['g-$g-home-returning'] = () => const Shell(initialTab: 0);
    shots['g-$g-pep-fresh'] = () => const Shell(initialTab: 2);
    shots['g-$g-pep-returning'] = () => const Shell(initialTab: 2);
  }

  for (final MapEntry(key: name, value: make) in shots.entries) {
    testWidgets('picture: $name', (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final goal = name.startsWith('g-') ? goals.where((g) => name.startsWith('g-$g-')).firstOrNull : null;
      final fresh = goal != null && (name.contains('fresh') || name.contains('day-one'));
      final s = (await tester.runAsync(() => readyState(
            dayOne: name.contains('day-one'),
            fresh: fresh,
            goal: goal,
            extra: {if (goal == 'school' && !fresh) '/v1/progress': _withCountdown('School team trials', 'school')},
          )))!;
      await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: s,
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: trackaTheme(), home: make()),
      ));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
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

class _PlusSheetBody extends StatelessWidget {
  const _PlusSheetBody();

  @override
  Widget build(BuildContext context) => const EditSheet(
        title: 'What do you want to do?',
        child: Column(children: [
          PillRow(icon: 'camera', title: 'Add a video', onTap: null),
          PillRow(icon: 'trophy', title: "Try this week's challenge", onTap: null),
          PillRow(icon: 'calendar', title: 'Create an event', onTap: null),
          PillRow(icon: 'cone', title: 'Log a session', onTap: null),
          SheetClose('Close'),
        ]),
      );
}
