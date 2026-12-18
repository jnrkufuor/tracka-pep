import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../config.dart';
import '../theme/motion.dart' show Moments;
import 'goal_config.dart';
import 'net.dart';
import 'push.dart';
import 'google_login.dart';
import 'upload_queue.dart';

enum Stage { starting, signedOut, onboarding, ready }

/// The whole app's state in one ChangeNotifier (the same pattern YesBut uses).
///
/// Screens read it with `context.watch<AppState>()` and call its methods; it
/// talks to the API and calls `notifyListeners()` so the screens rebuild.
/// One place owns the data, so two screens can never disagree about it.
class AppState extends ChangeNotifier {
  AppState({ApiClient? api, NetCheck? net})
      : api = api ?? ApiClient(),
        net = net ?? DeviceNet() {
    this.api.onLoggedOut = _signedOut;
    this.api.offline.addListener(notifyListeners);
    queue = UploadQueue(
      upload: (file, meta, onProgress) => this.api.upload(file, meta, onProgress: onProgress),
      net: this.net,
      store: this.api.cache,
      wifiOnly: () => settings.uploadOnWifiOnly,
      needsGuardian: () => me?.needsGuardian ?? false,
      onUploaded: (_) => refresh(),
      exists: (path) async {
        try {
          return await XFile(path).length() > 0;
        } catch (_) {
          return false;
        }
      },
    )..addListener(notifyListeners);
    _netSub = this.net.changes.listen((n) {
      if (n != Net.offline && offline && stage == Stage.ready) refresh();
    });
  }

  final ApiClient api;
  final NetCheck net;
  late final UploadQueue queue;
  StreamSubscription<Net>? _netSub;

  /// The last call couldn't reach Tracka: screens are showing saved copies.
  bool get offline => api.offline.value;
  Stage stage = Stage.starting;
  Me? me;
  Meta? meta;
  List<Video> videos = [];

  /// Clips Pep finished while you were in the app: Home shows "ready" until you open one.
  final Set<String> justReady = {};
  Timer? _watchPoll;

  /// While Pep is watching a clip, ask every 20 s how it's going, so the
  /// status card on Home changes by itself when he's done (POLLING: simple,
  /// and fine for a few clips; push notifications also tell you).
  void _pollWhileWatching() {
    _watchPoll?.cancel();
    if (!videos.any((v) => v.processing)) return;
    _watchPoll = Timer(const Duration(seconds: 20), () async {
      try {
        final before = {for (final v in videos) v.id: v.processing};
        videos = await api.videos();
        var arrived = false;
        for (final v in videos) {
          if ((before[v.id] ?? false) && !v.processing) {
            justReady.add(v.id);
            arrived = arrived || v.status == 'READY';
          }
        }
        // Stage 7f: Pep's feedback just arrived: he hops once.
        if (arrived) Moments.cheer();
        notifyListeners();
      } catch (_) {}
      _pollWhileWatching();
    });
  }

  void seenReady(String id) {
    if (justReady.remove(id)) notifyListeners();
  }

  /// Done cards you swiped away on Home (kept on the phone).
  Set<String> dismissedDone = {};

  /// Round 5: the player finished profile preparation (pressed Finish).
  bool get roadFinishPressed => dismissedDone.contains('road:finished');

  Future<void> finishRoad([bool done = true]) async {
    done ? dismissedDone.add('road:finished') : dismissedDone.remove('road:finished');
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('dismissedDone', dismissedDone.toList());
    } catch (_) {}
  }

  /// The clip whose result card stays on Home until you swipe it away: the
  /// newest one Pep finished (or couldn't read) in the last day.
  Video? get doneToShow => videos
      .where((v) => (v.status == 'READY' || v.status == 'FAILED') && !dismissedDone.contains(v.id))
      .where((v) => justReady.contains(v.id) || DateTime.now().difference(v.createdAt) < const Duration(hours: 24))
      .firstOrNull;

  Future<void> dismissDone(String id) async {
    dismissedDone.add(id);
    justReady.remove(id);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('dismissedDone', dismissedDone.toList());
    } catch (_) {}
  }

  Future<void> _loadDismissed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      dismissedDone = {...?prefs.getStringList('dismissedDone')};
      seenVideos = {...?prefs.getStringList('seenVideos')};
    } catch (_) {}
  }

  /// Videos whose review the player has opened (Stage 7b). A review is "new"
  /// (the dot, Pep excited) only until it's opened; kept on the phone.
  Set<String> seenVideos = {};

  /// Is there a review the player hasn't opened yet?
  bool isNewReview(Video v) => v.status == 'READY' && v.reviewNote != null && !seenVideos.contains(v.id);

  Future<void> markVideoSeen(String id) async {
    if (!seenVideos.add(id)) return;
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setStringList('seenVideos', seenVideos.toList());
    } catch (_) {}
  }
  CoachSummary? coach;

  /// This week's plan (football + Pep sessions + tests) and how the body feels.
  Week? week;
  HealthState? health;

  /// Can Tracka text guardians yet (an SMS provider is on)? While not, the
  /// app never says a text was sent (Stage 5: no simulated verification).
  bool get guardianTextsLive => meta?.textsLive ?? false;
  bool loadingVideos = false;

  /// Pep's tour ("Show me around") is showing over Home.
  bool tourPending = false;

  /// A tab the shell should open next (0 Home … 3 Me), e.g. after a goal switch.
  int? tabRequest;

  void openTab(int i) {
    tabRequest = i;
    notifyListeners();
  }

  void startTour() {
    tourPending = true;
    notifyListeners();
  }

  void endTour() {
    tourPending = false;
    notifyListeners();
    saveSettings({'tourSeen': true}).catchError((_) {});
  }

  /// Unread notifications (the dot on the bell).
  int unread = 0;
  String? error;

  Timer? _poll;

  AppSettings get settings => me?.settings ?? AppSettings();

  /// Home layouts per goal (Customise). The server's copy wins; until a
  /// server knows this setting (it was added in Stage 2), the live API drops
  /// it silently, so the app keeps the player's choice on the phone too and
  /// uses it for any goal the server has nothing for. Concept: GRACEFUL
  /// DEGRADATION across versions (handbook chapter 09, exercise 36).
  Map<String, Map<String, dynamic>> localHomeLayouts = {};

  /// The player's goal configuration as it works right now: the goal, plus
  /// what its variant looks at (Academy mode's level; Improve my game's
  /// "how you play" and any date ahead). Screens use this, so a launch goal
  /// behaves like the goal it reuses ([GoalConfig.behaviour]).
  GoalConfig? get goalCfg => goalFor(me?.profile.goal);

  /// [goalCfg] for another goal (the goal switch's preview).
  GoalConfig? goalFor(String? goal) => goalConfig(goal, level: me?.profile.level, playsWith: settings.playsWith, hasDate: dateAhead);

  /// The player set a trial or match date that's still to come.
  bool get dateAhead {
    final d = settings.countdownDate;
    final now = DateTime.now();
    return d != null && !DateTime(d.year, d.month, d.day).isBefore(DateTime(now.year, now.month, now.day));
  }

  /// The goals a new player is offered (GET /v1/meta; the six from before
  /// Stage 7 when the server doesn't say).
  List<String> get offered => offeredGoals(meta?.offeredGoals);

  Map<String, Map<String, dynamic>> get homeLayouts => {...localHomeLayouts, ...settings.homeLayouts};

  Future<void> _loadLocalLayouts() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString('homeLayouts');
      if (raw != null) {
        localHomeLayouts = {for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries) e.key: (e.value as Map).cast<String, dynamic>()};
      }
    } catch (_) {}
  }

  Future<void> _keepLayoutsLocally(Map<String, dynamic> layouts) async {
    // Only what the server didn't keep; what it kept is its to own.
    final kept = settings.homeLayouts;
    for (final e in layouts.entries) {
      if (kept.containsKey(e.key)) {
        localHomeLayouts.remove(e.key);
      } else {
        localHomeLayouts[e.key] = (e.value as Map).cast<String, dynamic>();
      }
    }
    try {
      await (await SharedPreferences.getInstance()).setString('homeLayouts', jsonEncode(localHomeLayouts));
    } catch (_) {}
  }

  Future<void> start() async {
    try {
      meta = await api.meta();
    } catch (e) {
      error = '$e';
    }
    await api.loadTokens();
    if (!api.loggedIn && AppConfig.demo && AppConfig.param('welcome') == null) {
      try {
        await api.logIn(AppConfig.demoEmail, AppConfig.demoPassword);
      } catch (_) {}
    }
    if (!api.loggedIn) {
      stage = Stage.signedOut;
      notifyListeners();
      return;
    }
    try {
      await _afterLogin();
    } catch (_) {
      stage = Stage.signedOut;
      notifyListeners();
    }
  }

  Future<void> _afterLogin() async {
    me = await api.me();
    meta ??= await api.meta();
    stage = me!.profileComplete ? Stage.ready : Stage.onboarding;
    notifyListeners();
    await queue.load();
    await _loadDismissed();
    await _loadLocalLayouts();
    if (stage == Stage.ready) await refresh();
    unawaited(api.warmUp());
    unawaited(Push.start(api, onOpen: (data) => onPushOpened?.call(data), onMessage: loadUnread));
  }

  Future<void> signUp(String email, String password) async {
    await api.signUp(email, password);
    await _afterLogin();
  }

  /// Google sign-in. False when the player closed Google's account picker.
  Future<bool> logInWithGoogle() async {
    final token = await googleIdToken();
    if (token == null) return false;
    await api.logInWithGoogle(token);
    await _afterLogin();
    return true;
  }

  Future<void> logIn(String email, String password) async {
    await api.logIn(email, password);
    await _afterLogin();
  }

  /// Set by the app: open the screen a tapped push is about.
  void Function(Map<String, dynamic>)? onPushOpened;

  Future<void> logOut() async {
    await Push.stop(api);
    await api.logOut();
    _signedOut();
  }

  Future<void> deleteAccount() async {
    await api.deleteAccount();
    _signedOut();
  }

  /// Stage 7g RULE "what you add shows at once": goes up by one whenever the
  /// player changes their schedule (an event, a trial date, the plan). Pages
  /// that keep their own copies (Home, the schedule, the month) compare it
  /// with the one they loaded for and fetch again in the background, keeping
  /// what they show until the new data arrives (no blank, no going back
  /// and in again). Concept: a VERSION COUNTER as a cheap change signal.
  int scheduleVersion = 0;

  /// After any schedule change: the week again, then tell every page.
  Future<void> scheduleEdited() async {
    await loadWeek();
    scheduleVersion++;
    notifyListeners();
  }

  /// Reload the week and health. Never fatal: an older server without these
  /// routes just leaves them empty, and the rest of the app keeps working.
  Future<void> loadWeek() async {
    try {
      final r = await Future.wait([api.week(), api.health()]);
      week = r[0] as Week;
      health = r[1] as HealthState;
    } catch (_) {
      // keep whatever we had
    }
    notifyListeners();
  }

  Future<void> loadUnread() async {
    try {
      unread = (await api.notifications()).unread;
      notifyListeners();
    } catch (_) {}
  }

  /// Apply a change the server answered with a new week (move, skip, restore).
  void setWeek(Week w) {
    week = w;
    notifyListeners();
  }

  /// Stage 7b: the choice shows at once (an optimistic update), the week is
  /// reloaded in the background, and a failed save puts the old one back.
  Future<void> setHealth(String status, {String? area}) async {
    final before = health;
    health = HealthState(status: status, area: area, advice: before?.advice ?? '');
    notifyListeners();
    try {
      health = await api.setHealth(status, area: area);
      notifyListeners();
    } catch (_) {
      health = before;
      notifyListeners();
      rethrow;
    }
    unawaited(loadWeek());
  }

  void _signedOut() {
    _poll?.cancel();
    queue.items.clear();
    week = null;
    health = null;
    me = null;
    videos = [];
    coach = null;
    stage = Stage.signedOut;
    notifyListeners();
  }

  /// Save profile changes. During onboarding, [finish] false keeps the player
  /// on the onboarding screens (for the "All set" page); call [finishOnboarding] after.
  Future<void> saveProfile(Map<String, dynamic> changes, {bool finish = true}) async {
    me = await api.updateMe(changes);
    if (stage == Stage.onboarding && me!.profileComplete && finish) {
      stage = Stage.ready;
      notifyListeners();
      await refresh();
    }
    notifyListeners();
  }

  Future<void> finishOnboarding() async {
    if (stage != Stage.onboarding || me?.profileComplete != true) return;
    stage = Stage.ready;
    notifyListeners();
    await refresh();
  }

  Future<void> saveSettings(Map<String, dynamic> changes) async {
    me = await api.updateMe({'settings': changes});
    final layouts = changes['homeLayouts'];
    if (layouts is Map<String, dynamic>) await _keepLayoutsLocally(layouts);
    notifyListeners();
    // Stage 7e: a new countdown day changes the week (the day shows on the
    // calendar, the days before it go light), so fetch the week again.
    if (changes.containsKey('countdown')) await scheduleEdited();
  }

  /// Reload the library and the coach summary.
  Future<void> refresh() async {
    api.forget();
    loadingVideos = true;
    notifyListeners();
    try {
      final results = await Future.wait([api.videos(), api.coach(), api.me()]);
      videos = results[0] as List<Video>;
      _pollWhileWatching();
      coach = results[1] as CoachSummary;
      me = results[2] as Me;
      error = null;
      await loadWeek();
      unawaited(queue.pump(retryFailed: true)); // e.g. the guardian just said yes
      unawaited(loadUnread());
    } catch (e) {
      error = '$e';
    } finally {
      loadingVideos = false;
      notifyListeners();
      _schedulePoll();
    }
  }

  /// While a clip is being analysed, check every 6 seconds; stop when nothing is processing.
  void _schedulePoll() {
    _poll?.cancel();
    if (videos.any((v) => v.processing)) {
      _poll = Timer(const Duration(seconds: 6), refresh);
    }
  }

  /// Add a clip to the upload queue (it goes now, or when it can).
  Future<String> upload(XFile file, Map<String, dynamic> meta) => queue.add(file, meta);

  Future<void> deleteVideo(String id) async {
    await api.deleteVideo(id);
    videos.removeWhere((v) => v.id == id);
    notifyListeners();
    await refresh();
  }

  Future<void> renameVideo(String id, String title) async {
    await api.renameVideo(id, title);
    await refresh();
  }

  @override
  void dispose() {
    _netSub?.cancel();
    queue.dispose();
    _poll?.cancel();
    super.dispose();
  }
}
