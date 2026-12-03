import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import '../widgets/tour.dart';
import 'games_screens.dart' show CreateGameScreen;
import 'home_screen.dart';
import 'pep_screen.dart';
import 'pitchside_screen.dart';
import 'profile_screen.dart';
import 'training_screens.dart' show WeekScreen;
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
  late int index = (widget.initialTab ?? int.tryParse(AppConfig.param('tab') ?? '') ?? 0).clamp(0, 3);

  @override
  void initState() {
    super.initState();
    final video = AppConfig.param('video'); // screenshot mode only
    if (video != null) {
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoScreen(videoId: video))));
    }
  }

  /// Each tab fades in when you open it (canvas: every screen's content
  /// arrives with a 0.35 s fade).
  late final AnimationController _fade = AnimationController(vsync: this, duration: Motion.enter, value: 1);

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  /// Which way the new tab glides in: from the right when it's to the right.
  int _dir = 1;

  /// One key per tab, so a tab's scroll can be found and reset.
  final _tabKeys = List.generate(4, (_) => GlobalKey());

  /// Opening a tab starts it at the top (feedback: don't come back halfway
  /// down). The tab keeps its data, so it's there at once, just scrolled up.
  void _toTop(int i) {
    final ctx = _tabKeys[i].currentContext;
    if (ctx == null) return;
    void visit(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final p = (e.state as ScrollableState).position;
        if (p.axis == Axis.vertical && p.hasPixels && p.pixels != 0) p.jumpTo(0);
        return; // the first vertical list is the page; leave inner lists alone
      }
      e.visitChildren(visit);
    }

    (ctx as Element).visitChildren(visit);
  }

  void go(int i) {
    if (i == index) return;
    _toTop(i);
    _dir = i > index ? 1 : -1;
    setState(() => index = i);
    if (Motion.reduced(context)) return;
    _fade.forward(from: 0);
  }

  /// The + button (canvas: The + button): what do you want to do?
  void _add() => showPlusSheet(context);

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final scaffold = Scaffold(
      // The tab bar is frosted glass, so the screens scroll on under it.
      extendBody: true,
      body: ClipRect(
        child: SlideTransition(
          // Feedback: tabs glide sideways, no fade. The new tab slides in
          // from the side it sits on in the bar.
          position: Tween(begin: Offset(.18 * _dir, 0), end: Offset.zero).animate(CurvedAnimation(parent: _fade, curve: Curves.easeOutCubic)),
          child: IndexedStack(index: index, children: [
          // TickerMode: hidden tabs stay alive (they keep their scroll) but stop
          // animating, so Pep on a tab you can't see doesn't use the phone's time.
          for (final (i, tab) in [HomeScreen(onOpenTab: go), const PitchsideScreen(), const PepScreen(), const ProfileScreen()].indexed)
            TickerMode(enabled: i == index, child: KeyedSubtree(key: _tabKeys[i], child: tab)),
        ]),
        ),
      ),
      bottomNavigationBar: TabBarT(index: index, onTab: go, onAdd: _add),
    );
    if (!s.tourPending) return scaffold;
    if (index != 0) WidgetsBinding.instance.addPostFrameCallback((_) => go(0));
    return Stack(children: [scaffold, Positioned.fill(child: TourOverlay(onDone: s.endTour))]);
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

  static const _tabs = [('home', 'Home'), ('clip', 'Pitchside'), ('pep', 'Pep'), ('you', 'Me')];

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

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
        child: Container(
          color: const Color(0x8C0C0C0C),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Row(children: [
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
  late final AnimationController _c = AnimationController(vsync: this, value: 1, duration: const Duration(milliseconds: 520));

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
      child: TIcon(widget.name, key: ValueKey(widget.colour), size: 22, color: widget.colour, stroke: widget.on ? 4 : 3.4),
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        // A spring: up fast, settle with a small overshoot (elasticOut).
        final t = Curves.elasticOut.transform(_c.value);
        final bump = math.sin(_c.value * math.pi); // 0 → 1 → 0
        return switch (widget.name) {
          'clip' => Transform.rotate(angle: -0.25 * bump, child: Transform.scale(scale: 0.85 + 0.15 * t, child: child)),
          'you' => Transform.translate(offset: Offset(0, -5 * bump), child: Transform.scale(scale: 0.9 + 0.1 * t, child: child)),
          _ => Transform.translate(offset: Offset(0, -6 * bump), child: Transform.scale(scale: 0.8 + 0.2 * t, child: child)),
        };
      },
      child: icon,
    );
  }
}

/// The + sheet (canvas "The + button"): dark pill rows, each icon in its job colour.
Future<void> showPlusSheet(BuildContext context) {
  final s = context.read<AppState>();
  Widget row(BuildContext ctx, String icon, String title, Future<void> Function() go) => PillRow(
        icon: icon,
        title: title,
        onTap: () async {
          Navigator.of(ctx).pop();
          await go();
        },
      );
  return showEditSheet<void>(
    context,
    title: 'What do you want to do?',
    child: Builder(
      builder: (ctx) => Column(children: [
        row(ctx, 'camera', 'Add a video', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const UploadScreen()))),
        row(ctx, 'trophy', "Try this week's challenge", () async {
          try {
            final c = await s.api.challenges();
            if (context.mounted) {
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChallengeRecordScreen(challenge: c.thisWeek)));
            }
          } catch (_) {}
        }),
        row(ctx, 'calendar', 'Create an event', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreateGameScreen()))),
        row(ctx, 'cone', 'Log a session', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeekScreen()))),
        const SheetClose('Close'),
      ]),
    ),
  );
}
