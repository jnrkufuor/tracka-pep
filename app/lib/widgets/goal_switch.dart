import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../screens/home_screen.dart' show homeCardName;
import '../screens/profile_screen.dart' show EditProfileScreen;
import '../state/app_state.dart';
import '../state/goal_config.dart';
import '../state/relevance.dart';
import '../theme/theme.dart';
import 'board.dart';
import 'ds.dart';
import 'pep.dart';

/// Goals: what each one is, and how Pep works with you for it. The same words
/// in onboarding, the goal dropdown and the "switch goal?" question, so the
/// player always knows what changing it does (feedback 8). Since Stage 1
/// the words live in one place, the goal configuration
/// (state/goal_config.dart); this class just reads them.
class Goals {
  Goals._();

  /// id -> (name, one line, icon, colour)
  static final all = <String, (String, String, String, Color)>{
    for (final g in goalConfigs.values) g.id: (g.label, g.line, g.icon, g.colour),
  };

  /// The goals the switch lists: the player's own goal first when it isn't
  /// offered any more (it keeps working, and stays theirs), then the offered
  /// ones (GET /v1/meta). Stage 7: a hidden goal never disappears from under
  /// the player who has it.
  static List<String> forPicker(AppState s) {
    final current = s.me?.profile.goal;
    final offered = s.offered;
    return [if (current != null && !offered.contains(current) && goalConfigs.containsKey(current)) current, ...offered];
  }

  /// How Pep works with you for this goal: (mode name, what Pep does).
  static (String, String) mode(String? goal, {String? level}) {
    final c = goalConfig(goal, level: level);
    return c == null ? ('', '') : (c.mode, c.modeText);
  }
}

/// Tap your goal on Home: a dropdown opens under it with every goal. Pick
/// one and Pep asks first ("this changes your Home and how I work with
/// you"), then switches. [anchor] is the goal pill, so the list opens under it.
Future<void> pickGoal(BuildContext context, {required GlobalKey anchor}) async {
  final s = context.read<AppState>();
  final current = s.me?.profile.goal;
  final box = anchor.currentContext?.findRenderObject() as RenderBox?;
  final top = box == null ? 160.0 : box.localToGlobal(Offset(0, box.size.height + 8)).dy;
  final picked = await showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0x66000000),
    transitionDuration: Motion.of(context, Motion.component),
    // Stage 7f: the list grows out of the goal pill (scale from its top-left
    // corner) and folds back into it, quicker on the way out.
    transitionBuilder: (_, a, __, child) {
      final t = CurvedAnimation(parent: a, curve: Motion.emphasized, reverseCurve: Motion.leave);
      return FadeTransition(
        opacity: t,
        child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(t), alignment: Alignment.topLeft, child: child),
      );
    },
    pageBuilder: (ctx, _, __) => Stack(children: [
      Positioned(
        left: 16,
        right: 16,
        top: top,
        child: Material(
          type: MaterialType.transparency,
          // Stage 7f: see-through and blurred (owner), so Home shows softly
          // behind the list.
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xA6161616),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0x1FFFFFFF)),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final (id, g) in [for (final id in Goals.forPicker(s)) (id, Goals.all[id]!)])
                Pressable(
                  onTap: () => Navigator.of(ctx).pop(id),
                  semanticLabel: g.$1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(color: id == current ? const Color(0x1AFFFFFF) : null, borderRadius: BorderRadius.circular(18)),
                    child: Row(children: [
                      IconTile(icon: g.$3, color: g.$4, size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(g.$1, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                          Text(g.$2, style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
                        ]),
                      ),
                      if (id == current) TIcon('check', size: 16, color: ctx.accent.main),
                    ]),
                  ),
                ),
            ]),
          ),
            ),
          ),
        ),
      ),
    ]),
  );
  if (picked == null || picked == current || !context.mounted) return;
  await changeGoal(context, picked);
}

/// Ask first, then switch. Returns true if the goal changed.
///
/// Stage 7g round 3 (owner): the question is Pep's own page, like "Hi, I'm
/// Pep": Pep excited in the middle, what the new goal means in his words,
/// then Switch goal or Keep my goal. Switch asks once more ("Are you
/// sure?") in a sheet, then switches. No tick box.
Future<bool> changeGoal(BuildContext context, String goal) async {
  final s = context.read<AppState>();
  final g = Goals.all[goal]!;
  final cfg = s.goalFor(goal);
  final (mode, how) = cfg == null ? ('', '') : (cfg.mode, cfg.modeText);
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _SwitchGoalPage(name: g.$1, mode: mode, how: how),
  ));
  if (ok != true || !context.mounted) return false;
  await _apply(context, goal);
  return true;
}

class _SwitchGoalPage extends StatelessWidget {
  const _SwitchGoalPage({required this.name, required this.mode, required this.how});

  final String name;
  final String mode;
  final String how;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: BRoundButton(icon: 'close', label: 'Keep my goal', onTap: () => Navigator.of(context).pop(false)),
              ),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(24, 24, 24, 24), children: [
                const Center(child: PepFace(PepMood.excited, size: 96)),
                const SizedBox(height: 20),
                Text('PEP', textAlign: TextAlign.center, style: TType.eyebrow.copyWith(color: Tk.pep)),
                const SizedBox(height: 6),
                Text('Switch your goal to $name?', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineLarge),
                const SizedBox(height: 12),
                if (mode.isNotEmpty)
                  Text('This is $mode.', textAlign: TextAlign.center, style: TType.rowTitle.copyWith(fontSize: 16, color: Tk.pep)),
                const SizedBox(height: 6),
                Text(how, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.5, color: Tk.inkSoft)),
                const SizedBox(height: 10),
                const Text('Your videos, results and card stay as they are.', textAlign: TextAlign.center, style: bNote),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                BCta('Switch goal', onTap: () async {
                  final sure = await confirmSheet(context,
                      title: 'Are you sure?', text: 'Home and Pep change to "$name". You can switch back any time.', action: 'Yes, switch', keep: 'Not now');
                  if (sure && context.mounted) Navigator.of(context).pop(true);
                }),
                const SizedBox(height: 4),
                TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep my goal')),
              ]),
            ),
          ]),
        ),
      );
}

/// Pick a goal from a sheet (Pep with no goal: "Choose a goal"), then the
/// same question as everywhere else ([changeGoal]).
Future<void> pickGoalSheet(BuildContext context) async {
  final s = context.read<AppState>();
  final current = s.me?.profile.goal;
  final picked = await showEditSheet<String>(
    context,
    title: 'Choose a goal',
    sub: 'A goal gives you a plan, a focus and your progress.',
    child: Builder(
      builder: (ctx) => Column(children: [
        for (final id in Goals.forPicker(s))
          if (id != current)
            BRow(
              icon: Goals.all[id]!.$3,
              iconColor: Goals.all[id]!.$4,
              title: Goals.all[id]!.$1,
              sub: Goals.all[id]!.$2,
              chevron: true,
              onTap: () => Navigator.of(ctx).pop(id),
            ),
      ]),
    ),
  );
  if (picked == null || !context.mounted) return;
  await changeGoal(context, picked);
}

/// The switch itself: everything behind blurs while Pep rearranges; then
/// you're taken to Home, where Pep says what changed.
Future<void> _apply(BuildContext context, String goal) async {
  final s = context.read<AppState>();
  final nav = Navigator.of(context, rootNavigator: true);
  // Only the goal changes. Each goal keeps its own Home layout
  // (settings.homeLayouts), so nothing the player set up is overwritten. The
  // one-time move: a layout saved before Stage 2 becomes the old goal's own.
  final old = s.me?.profile.goal;
  final legacy = s.settings.homeCards;
  // Stage 7d fix: after the goal is saved, load the week and library again.
  // Before, the old goal's week stayed (an opt-in goal's 0 sessions), so
  // Improve my game thought its plan was off and Home lost Focus and Today.
  Future<void> save() async {
    await s.saveProfile({'goal': goal});
    await s.refresh();
    await s.loadWeek();
  }

  final work = Future.wait([
    save(),
    if (old != null && legacy != null && s.homeLayouts.isEmpty)
      s.saveSettings({
        // What was taken off carries over; nothing extra is switched on
        // (old lists were often set automatically: relevance decides).
        'homeLayouts': {old: HomeLayout(hidden: HomeLayout.fromLegacy(legacy).hidden).toJson()},
      }),
  ]).catchError((_) => <void>[]);
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.transparent,
    transitionDuration: Motion.of(context, const Duration(milliseconds: 300)),
    transitionBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    pageBuilder: (ctx, _, __) => _Rearranging(label: Goals.all[goal]!.$1, done: work),
  );
  // Back to Home, where the new layout is.
  nav.popUntil((r) => r.isFirst);
  s.openTab(0);
  await Future<void>.delayed(const Duration(milliseconds: 450));
  if (!nav.mounted) return;
  await _whatChanged(nav.context, goal, s.goalFor(goal), missingLevel: s.me?.profile.level == null);
}

class _Rearranging extends StatefulWidget {
  const _Rearranging({required this.label, required this.done});

  final String label;
  final Future<void> done;

  @override
  State<_Rearranging> createState() => _RearrangingState();
}

class _RearrangingState extends State<_Rearranging> {
  static const _lines = ['Reading your new goal…', 'Choosing your Home cards…', 'Putting them in order…', 'Tuning your week…'];
  int i = 0;
  bool ready = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 700), (t) {
      if (!mounted) return;
      if (i < _lines.length - 1) {
        setState(() => i++);
      } else {
        t.cancel();
        widget.done.whenComplete(() {
          if (!mounted) return;
          setState(() => ready = true);
          Future.delayed(const Duration(milliseconds: 700), () {
            if (mounted) Navigator.of(context).pop();
          });
        });
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BackdropFilter(
        // The whole screen behind blurs while Pep works.
        filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: ColoredBox(
          color: const Color(0x99000000),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                PepFace(ready ? PepMood.happy : PepMood.analysing, size: 96),
                const SizedBox(height: 24),
                Text(widget.label, textAlign: TextAlign.center, style: const TextStyle(fontFamily: TType.display, fontSize: 24, fontWeight: FontWeight.w600, color: Tk.ink, decoration: TextDecoration.none)),
                const SizedBox(height: 10),
                AnimatedSwitcher(
                  duration: Motion.of(context, const Duration(milliseconds: 260)),
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(position: Tween(begin: const Offset(0, .4), end: Offset.zero).animate(a), child: c),
                  ),
                  child: Text(
                    ready ? 'Done. Taking you Home.' : _lines[i],
                    key: ValueKey(ready ? -1 : i),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: ready ? context.accent.main : Tk.inkSoft, decoration: TextDecoration.none, fontWeight: FontWeight.w500),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Pep, over the new Home: what changed and what he'll do now.
///
/// Only true things: the Home cards come from the goal configuration, and the
/// plan line says what the goal does with Pep's plan. If the new goal needs
/// something the player never told Pep (their level), Pep asks for just that.
Future<void> _whatChanged(BuildContext context, String goal, GoalConfig? found, {bool missingLevel = false}) {
  final cfg = found ?? goalConfig(goal)!;
  final (mode, how) = (cfg.mode, cfg.modeText);
  final cards = [for (final c in cfg.primaryOrder.take(3)) homeCardName(c, cfg)?.$1].whereType<String>().toList();
  final plan = switch (cfg.plan) {
    PlanActivation.byDefault => 'Pep plans sessions around your own football each week. Your results and videos are all kept.',
    PlanActivation.optIn => "There's no plan unless you want one: turn it on any time in Pep. Your results and videos are all kept.",
    PlanActivation.off => 'No plan, just look around. Your results and videos are all kept.',
  };
  // The launch goals never ask for a level (Improve asks how you play instead).
  final askLevel = missingLevel && cfg.plan == PlanActivation.byDefault && legacyGoals.contains(cfg.id);
  Widget line(String icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: TIcon(icon, size: 15, color: Tk.pep)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14, height: 1.45, color: Tk.ink))),
        ]),
      );
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0x99000000),
    transitionDuration: Motion.of(context, Motion.screen),
    transitionBuilder: (_, a, __, child) {
      final t = CurvedAnimation(parent: a, curve: Motion.emphasized, reverseCurve: Motion.leave);
      return FadeTransition(
        opacity: t,
        child: SlideTransition(position: Tween(begin: const Offset(0, .15), end: Offset.zero).animate(t), child: child),
      );
    },
    pageBuilder: (ctx, _, __) => Align(
      alignment: Alignment.bottomCenter,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF6436E0), Color(0xFF33197D)]),
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const PepFace(PepMood.happy, size: 40, color: Colors.white),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(mode.toUpperCase(), style: TType.eyebrow.copyWith(color: const Color(0xCCFFFFFF))),
                      const Text("Here's what changed", style: TextStyle(fontFamily: TType.display, fontSize: 20, fontWeight: FontWeight.w600, color: Colors.white)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 6),
                if (cards.isNotEmpty) line('home', 'Home now puts first: ${cards.join(', ')}. Change it any time in Customise.'),
                line('pep', how),
                line('calendar', plan),
                const SizedBox(height: 14),
                if (askLevel) ...[
                  Pressable(
                    onTap: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EditProfileScreen(tab: 'where')));
                    },
                    semanticLabel: 'Tell Pep your level',
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(999)),
                      child: const Text('One thing: tell Pep your level', style: TextStyle(fontFamily: TType.display, fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Tk.bg),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Got it'),
                ),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
}
