import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show SystemNavigator;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../state/app_state.dart';
import '../state/goal_config.dart';
import '../theme/theme.dart';
import '../widgets/swipe_tabs.dart' show TabEdgeSwipe;
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import '../widgets/tour.dart';
import 'games_screens.dart' show CreateGameScreen;
import 'guardian_screens.dart' show GuardianScreen;
import 'home_screen.dart';
import 'pep_screen.dart';
import 'pitchside_screen.dart';
import 'profile_screen.dart';
import 'pep_destinations.dart' show planIsOn;
import 'training_screens.dart' show SessionScreen, WeekScreen;
import 'upload_screen.dart';
import 'video_screen.dart';

/// The tabs: Home, Pitchside, + (add a clip), Pep, Me.
///
/// Each tab keeps its scroll position when you switch away (IndexedStack keeps
/// all four alive). The + in the middle is not a tab: it opens "add a clip"
/// on top of whatever you were doing. The active tab takes the player's main
/// colour (`context.accent`), so it changes with Settings › Main colour.
class Shell extends StatefulWidget {
  const Shell({super.key, this.initialTab});

  /// Which tab to open on (tests and screen pictures); normally Home.
  final int? initialTab;

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  // Where the app opens: the goal's landing tab (UX spec v1.1 §4: Explorers
  // land on Pitchside, everyone else on Home), unless a test asks for another.
  late int index = (widget.initialTab ??
          int.tryParse(AppConfig.param('tab') ?? '') ??
          goalConfig(context.read<AppState>().me?.profile.goal)?.landingTab ??
          0)
      .clamp(0, 3);

  @override
  void initState() {
    super.initState();
    final video = AppConfig.param('video'); // screenshot mode only
    if (video != null) {
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoScreen(videoId: video))));
    }
  }

  /// Switching tabs: the old tab slides out and the new one slides in
  /// beside it, like turning a page (0.34 s, fast start and a soft stop).
  late final AnimationController _fade = AnimationController(vsync: this, duration: Motion.component, value: 1)
    ..addStatusListener((st) {
      if (st == AnimationStatus.completed && mounted) setState(() => _prev = null);
    });

  /// The tab sliding out, while it does.
  int? _prev;

  /// Visits per tab: each new visit replays the tab's card entrance.
  final _visits = [0, 0, 0, 0];

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }


  /// One key per tab, so a tab's scroll can be found and reset.
  final _tabKeys = List.generate(4, (_) => GlobalKey());

  /// Back to the top of a tab (tapping the tab you're already on).
  void _toTop(int i, {bool animate = false}) {
    final ctx = _tabKeys[i].currentContext;
    if (ctx == null) return;
    void visit(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final p = (e.state as ScrollableState).position;
        if (p.axis == Axis.vertical && p.hasPixels && p.pixels != 0) {
          animate && !Motion.reduced(context) ? p.animateTo(0, duration: Motion.spatial, curve: Motion.emphasized) : p.jumpTo(0);
        }
        return; // the first vertical list is the page; leave inner lists alone
      }
      e.visitChildren(visit);
    }

    (ctx as Element).visitChildren(visit);
  }

  /// Stage 7g: the main tabs you came through, oldest first, so back goes
  /// to the one you were on before (not always Home).
  final _history = <int>[];

  void go(int i, {bool back = false}) {
    if (!back && i != index) {
      _history
        ..remove(index)
        ..add(index);
      if (_history.length > 8) _history.removeAt(0);
    }
    // Stage 7f (motion brief): each tab keeps its scroll position and state
    // when you switch away and back. Tapping the tab you're already on
    // takes it back to the top, as in most apps.
    if (i == index) {
      _toTop(i, animate: true);
      return;
    }
    Haptic.tick();
    final reduced = Motion.reduced(context);
    setState(() {
      _prev = reduced ? null : index;
      index = i;
      _visits[i]++;
    });
    if (!reduced) _fade.forward(from: 0);
  }

  /// The tab the app opens on for this goal (Home, or Pitchside for Explore).
  int get _landing => (goalConfig(context.read<AppState>().me?.profile.goal)?.landingTab ?? 0).clamp(0, 3);

  /// When back was last pressed on the landing tab (for "press again").
  DateTime? _backAt;

  /// Android back on the tabs (Stage 7f: the app closed far too easily).
  /// Stage 7g: back goes to the main tab you came from (Pep → Me, back →
  /// Pep), then the landing tab, then on the landing tab the first back
  /// only says "Press back again to close Tracka"; a second one within 2
  /// seconds closes the app. One stray swipe never throws you out. Pages
  /// and sheets on top of a tab close first: they're routes above this one,
  /// so back reaches them before it reaches here.
  void _back() {
    while (_history.isNotEmpty) {
      final prev = _history.removeLast();
      if (prev != index) {
        go(prev, back: true);
        return;
      }
    }
    if (index != _landing) {
      go(_landing, back: true);
      return;
    }
    final now = DateTime.now();
    if (_backAt != null && now.difference(_backAt!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _backAt = now;
    Haptic.tick();
    showToast(context, 'Press back again to close Tracka');
  }

  /// Swiping sideways on a tab moves to the tab beside it (Stage 7f, as
  /// in many apps). Only a quick, clear flick counts, and a sideways list
  /// under your finger (a carousel, the clip row) wins first, because the
  /// innermost scroller joins the gesture first and takes the drag.
  void _swipe(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v.abs() < 700) return;
    final next = index + (v < 0 ? 1 : -1);
    if (next < 0 || next > 3) return;
    go(next);
  }

  /// The + button (canvas: The + button): what do you want to do?
  void _add() {
    Haptic.confirm();
    showPlusSheet(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    // Another screen asked for a tab (a goal switch goes back to Home).
    final want = s.tabRequest;
    if (want != null) {
      s.tabRequest = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) go(want);
      });
    }
    final scaffold = Scaffold(
      // The tab bar is frosted glass, so the screens scroll on under it.
      extendBody: true,
      body: NotificationListener<TabEdgeSwipe>(
        // Stage 7g: a swipe past the first or last inner tab (SwipeTabs)
        // moves on to the main tab beside this one.
        onNotification: (n) {
          if (!s.tourPending) {
            final next = index + (n.forward ? 1 : -1);
            if (next >= 0 && next <= 3) go(next);
          }
          return true;
        },
        child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: s.tourPending ? null : _swipe,
        child: ClipRect(
        child: LayoutBuilder(builder: (context, box) {
          final tabs = [HomeScreen(onOpenTab: go), const PitchsideScreen(), const PepScreen(), const ProfileScreen()];
          // The incoming tab paints on top of the one leaving.
          final order = [for (var j = 0; j < 4; j++) if (j != index && j != _prev) j, if (_prev != null) _prev!, index];
          return Stack(children: [
            for (final i in order)
              // Hidden tabs stay alive (Offstage keeps their state and scroll)
              // but don't paint or animate. The open tab and the one leaving
              // are both on screen while they slide.
              Offstage(
                key: ValueKey('tab$i'),
                offstage: i != index && i != _prev,
                child: TickerMode(
                  enabled: i == index,
                  child: AnimatedBuilder(
                    animation: _fade,
                    builder: (_, child) {
                      // Round 5 (motion review): bottom tabs cross-fade in
                      // place, like Airbnb. Nothing slides sideways; only
                      // "back" moves sideways, under your finger.
                      // Stage 7f: the new tab also settles from 98.5% to full
                      // size as it fades in (a hint of depth, nothing moves sideways).
                      final t = Motion.arrive.transform(_fade.value);
                      final o = i == index ? t : (i == _prev ? 1 - t : 0.0);
                      final sc = i == index ? .985 + .015 * t : 1.0;
                      return Opacity(opacity: o, child: Transform.scale(scale: sc, child: child));
                    },
                    child: RepaintBoundary(child: TabVisit(visit: _visits[i], child: KeyedSubtree(key: _tabKeys[i], child: tabs[i]))),
                  ),
                ),
              ),
          ]);
        }),
      ),
      ),
      ),
      bottomNavigationBar: TabBarT(index: index, onTab: go, onAdd: _add),
    );
    final guarded = PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: scaffold,
    );
    if (!s.tourPending) return guarded;
    if (index != 0) WidgetsBinding.instance.addPostFrameCallback((_) => go(0));
    return Stack(children: [guarded, Positioned.fill(child: TourOverlay(onDone: s.endTour))]);
  }
}

/// The bottom bar (canvas "Navbar"): full width, fixed, frosted glass with
/// the screen showing through. Four labelled tabs and a round + in the middle.
/// The open tab and the + are white; Pep's tab is white too when open, and he
/// wakes up (asleep with a drifting z while you're elsewhere).
class TabBarT extends StatelessWidget {
  const TabBarT({super.key, required this.index, required this.onTab, required this.onAdd});

  final int index;
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;

  static const _tabs = [('home', 'Home'), ('pitch', 'Pitchside'), ('pep', 'Pep'), ('you', 'Me')];

  /// Tabs not open: the canvas's #A7AC9C.
  static const _off = Tk.muted;

  @override
  Widget build(BuildContext context) {
    Widget tab(int i) {
      final on = index == i;
      final colour = on ? Colors.white : _off;
      return Expanded(
        child: KeyedSubtree(
          key: i == 2 ? TourKeys.pepTab : null,
          child: Semantics(
            selected: on,
            button: true,
            label: _tabs[i].$2,
            excludeSemantics: true,
            child: Pressable(
              onTap: () => onTab(i),
              child: ConstrainedBox(
                // At least 52 tall for the thumb; taller when the text is big, so labels never get cut.
                constraints: const BoxConstraints(minHeight: 60),
                child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (i == 2)
                    PepFace(on ? PepMood.justHere : PepMood.asleep, key: ValueKey(on), size: 22, color: colour, wake: on)
                  else
                    _TabIcon(name: _tabs[i].$1, on: on, colour: colour),
                  const SizedBox(height: 5),
                  AnimatedDefaultTextStyle(
                    duration: Motion.of(context, Motion.select),
                    style: TextStyle(fontFamily: TType.text, fontSize: 11, fontWeight: FontWeight.w400, color: colour),
                    child: Text(_tabs[i].$2, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    // Frosted glass (canvas "Navbar"): what scrolls under it shows through,
    // blurred, on every tab. No box behind the open tab: its icon fills in.
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: DecoratedBox(
        decoration: const BoxDecoration(color: Color(0xB80C0C0C), border: Border(top: BorderSide(color: Color(0x14FFFFFF)))),
        child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Stack(children: [
                Row(children: [
                tab(0),
                tab(1),
                Expanded(
                  // heightFactor 1: as tall as the button, not the whole screen.
                  child: Center(
                    heightFactor: 1,
                    child: Semantics(
                      button: true,
                      label: 'Add',
                      excludeSemantics: true,
                      child: Pressable(
                        key: TourKeys.plus,
                        onTap: onAdd,
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          alignment: Alignment.center,
                          child: const TIcon('plus', size: 22, color: Tk.bg, stroke: 6),
                        ),
                      ),
                    ),
                  ),
                ),
                tab(2),
                tab(3),
              ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A tab's icon that springs when you switch to it: Home hops, Pitchside's
/// screen tilts like a play button being pressed, Me bobs. Pep has his own
/// waking-up face. Off when motion is reduced.
class _TabIcon extends StatefulWidget {
  const _TabIcon({required this.name, required this.on, required this.colour});

  final String name;
  final bool on;
  final Color colour;

  @override
  State<_TabIcon> createState() => _TabIconState();
}

class _TabIconState extends State<_TabIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, value: 1, duration: Motion.spatial);

  @override
  void didUpdateWidget(_TabIcon old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on && !Motion.reduced(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = AnimatedSwitcher(
      duration: Motion.of(context, Motion.select),
      // The open tab's icon is the filled version (home-on, pitch-on, you-on).
      child: TIcon(widget.on ? '${widget.name}-on' : widget.name, key: ValueKey(widget.on), size: 22, color: widget.colour, stroke: 3.4),
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        // Stage 7f: up fast and settle softly, no wobble (was elasticOut).
        final t = Motion.emphasized.transform(_c.value);
        final bump = math.sin(_c.value * math.pi); // 0 → 1 → 0
        return switch (widget.name) {
          'pitch' => Transform.rotate(angle: -0.25 * bump, child: Transform.scale(scale: 0.85 + 0.15 * t, child: child)),
          'you' => Transform.translate(offset: Offset(0, -5 * bump), child: Transform.scale(scale: 0.9 + 0.1 * t, child: child)),
          _ => Transform.translate(offset: Offset(0, -6 * bump), child: Transform.scale(scale: 0.8 + 0.2 * t, child: child)),
        };
      },
      child: icon,
    );
  }
}

/// The + sheet (UX spec v1.1 §10): the same four actions in the same order
/// for every goal (Add a video, Try a challenge, Plan a game, Log an
/// activity), plus at most ONE suggestion. A suggestion that is one of the four
/// is marked on that row instead of being shown twice. Actions the player
/// isn't allowed to do say why instead of failing later. Explorers don't get
/// "Log an activity" (no plan to log against).
Future<void> showPlusSheet(BuildContext context) =>
    showEditSheet<void>(context, title: 'What do you want to do?', child: const PlusMenu());

class PlusMenu extends StatelessWidget {
  const PlusMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final goal = s.goalCfg?.behaviour;
    final hurt = const ['pain', 'injured'].contains(s.health?.status ?? s.week?.health);
    final today = s.week?.todayDay;
    final session = today?.items.where((i) => i.kind == 'pep' && i.mode != 'rest' && i.status == 'planned').firstOrNull;
    final test = today?.items.where((i) => i.kind == 'test' && i.status == 'planned').firstOrNull;
    final plan = planIsOn(s);
    final games = s.me?.can('games') ?? true;
    // Under-18s may join games (with a yes) but not put them on (Stage 6).
    final minor = s.me?.profile.age != null && s.me!.profile.age! < 18;

    // Pop the sheet (if this is one), then open [page] where the + was tapped.
    void go(Widget page) {
      final nav = Navigator.of(context);
      if (nav.canPop()) nav.pop();
      nav.push(MaterialPageRoute(builder: (_) => page));
    }

    Future<void> challenge() async {
      final nav = Navigator.of(context);
      if (nav.canPop()) nav.pop();
      try {
        final c = await s.api.challenges();
        await nav.push(MaterialPageRoute(builder: (_) => ChallengeRecordScreen(challenge: c.thisWeek)));
      } catch (_) {}
    }

    // The one suggestion (none while hurt).
    final (String, String, String, VoidCallback)? extra = hurt
        ? null
        : plan && test != null
            ? ('target', "Today's test: ${test.title}", 'Measures a skill you are working on', () => go(UploadScreen(drill: test.drill, title: test.title)))
            : plan && session != null
                ? ('cone', "Today's session: ${session.title}", '${session.durationMin ?? 30} min, from your plan', () => go(SessionScreen(sessionKey: session.id)))
                : null;
    final String? mark = hurt || extra != null
        ? null
        : switch (goal) {
            'fun' || 'looking' => 'challenge',
            'academy' || 'discover' => 'video',
            _ => null,
          };

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Pep's suggestion: no label or badge, just a very thin glass edge in
      // Pep's gradient around the row he suggests (Stage 7c).
      if (extra != null) PillRow(icon: extra.$1, title: extra.$2, sub: extra.$3, suggested: true, onTap: extra.$4),
      PillRow(icon: 'camera', title: 'Add a video', sub: 'Private until you share it', suggested: mark == 'video', onTap: () => go(const UploadScreen())),
      PillRow(icon: 'trophy', title: 'Try a challenge', suggested: mark == 'challenge', onTap: challenge),
      PillRow(
        icon: 'calendar',
        title: 'Plan a game',
        sub: minor
            ? games
                ? 'Under 18: you can join games, not put them on'
                : "Under 18: you can join games with your guardian's OK, not put them on"
            : games
                ? null
                : "Needs your guardian's OK first. Ask them from Settings.",
        onTap: minor
            ? games
                ? null // joining is from Games near you on Pitchside
                : () => go(const GuardianScreen())
            : games
                ? () => go(const CreateGameScreen())
                : () => go(const GuardianScreen()),
      ),
      if (goal != 'looking') PillRow(icon: 'cone', title: 'Log an activity', sub: 'A game, training or match you played', onTap: () => go(const WeekScreen())),
      const SheetClose('Close'),
    ]);
  }
}
