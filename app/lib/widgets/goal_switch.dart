import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../screens/home_screen.dart' show defaultHomeCards, homeCardInfo;
import '../state/app_state.dart';
import '../theme/theme.dart';
import 'ds.dart';
import 'pep.dart';

/// Goals: what each one is, and how Pep works with you for it. The same words
/// in onboarding, the goal dropdown and the "switch goal?" question, so the
/// player always knows what changing it does (feedback 8).
class Goals {
  Goals._();

  /// id -> (name, one line, icon, colour)
  static const all = <String, (String, String, String, Color)>{
    'fun': ('Play more, have fun', 'Find games, stay fit, enjoy it', 'users', Tk.green),
    'school': ('Make my school team', 'Get picked when trials come round', 'flag', Tk.blue),
    'academy': ('Get into an academy', 'Build a profile academies trust', 'trophy', Tk.red),
    'standout': ('Stand out where I play', 'More minutes, move up a level', 'up', Tk.gold),
    'better': ('Just get better', 'No big target, steady progress', 'target', Tk.green),
    'looking': ('Just looking around', 'See what players are posting', 'eye2', Tk.pep),
  };

  /// How Pep works with you for this goal: (mode name, what Pep does).
  static (String, String) mode(String? goal, {String? level}) => switch (goal) {
        'fun' => ('Casual mode', "I'll find pitches and games near you and keep you fit for your next match. No filming needed unless you want to."),
        'school' => ('Trial-ready', 'I learn what school coaches pick for in your position and build a plan around it.'),
        'academy' when level == 'academy' => ('Academy mode', "You're already in. I go deep on your position and compare you with your age group, honestly."),
        'academy' => ('Pathway mode', 'I help you build a profile academies can trust: timed tests and full-match videos.'),
        'standout' => ('Push mode', 'I compare you with players at your level and tell you straight what will get you more minutes.'),
        'better' => ('Steady mode', 'Small goals each week that fit around your football.'),
        'looking' => ('Explore mode', 'Look around Pitchside. Whenever you want a plan, tell me your goal.'),
        _ => ('', ''),
      };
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
    transitionDuration: Motion.of(context, const Duration(milliseconds: 220)),
    transitionBuilder: (_, a, __, child) {
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: t,
        child: SlideTransition(position: Tween(begin: const Offset(0, -.03), end: Offset.zero).animate(t), child: child),
      );
    },
    pageBuilder: (ctx, _, __) => Stack(children: [
      Positioned(
        left: 16,
        right: 16,
        top: top,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFF161616),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0x14FFFFFF)),
              boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 30, offset: Offset(0, 12))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final MapEntry(key: id, value: g) in Goals.all.entries)
                Pressable(
                  onTap: () => Navigator.of(ctx).pop(id),
                  semanticLabel: g.$1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(color: id == current ? Tk.field : null, borderRadius: BorderRadius.circular(18)),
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
    ]),
  );
  if (picked == null || picked == current || !context.mounted) return;
  await changeGoal(context, picked);
}

/// Ask first, then switch. Returns true if the goal changed.
Future<bool> changeGoal(BuildContext context, String goal) async {
  final s = context.read<AppState>();
  final g = Goals.all[goal]!;
  final (mode, how) = Goals.mode(goal, level: s.me?.profile.level);
  final ok = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Keep my goal',
    barrierColor: const Color(0xB3000000),
    transitionDuration: Motion.of(context, const Duration(milliseconds: 240)),
    transitionBuilder: (_, a, __, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: child),
    ),
    pageBuilder: (ctx, _, __) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 16),
            decoration: BoxDecoration(color: const Color(0xFF141414), borderRadius: BorderRadius.circular(28)),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Center(child: PepFace(PepMood.asking, size: 56)),
              const SizedBox(height: 14),
              Text('Switch to "${g.$1}"?', textAlign: TextAlign.center, style: const TextStyle(fontFamily: TType.display, fontSize: 21, fontWeight: FontWeight.w600, color: Tk.ink)),
              const SizedBox(height: 8),
              const Text('This changes what you see on Home and how I work with you.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.45, color: Tk.inkSoft)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Tk.pepTile, borderRadius: BorderRadius.circular(18)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(mode.toUpperCase(), style: TType.eyebrow.copyWith(color: Tk.pep)),
                  const SizedBox(height: 4),
                  Text(how, style: const TextStyle(fontSize: 14, height: 1.45, color: Tk.ink)),
                ]),
              ),
              const SizedBox(height: 18),
              FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Switch goal')),
              const SizedBox(height: 4),
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Keep my goal')),
            ]),
          ),
        ),
      ),
    ),
  );
  if (ok != true || !context.mounted) return false;
  await _apply(context, goal);
  return true;
}

/// The switch itself: everything behind blurs while Pep rearranges; then
/// you're taken to Home, where Pep says what changed.
Future<void> _apply(BuildContext context, String goal) async {
  final s = context.read<AppState>();
  final nav = Navigator.of(context, rootNavigator: true);
  final work = Future.wait([
    s.saveProfile({'goal': goal}),
    s.saveSettings({'homeCards': defaultHomeCards(goal)}),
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
  await _whatChanged(nav.context, goal, s.me?.profile.level);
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
Future<void> _whatChanged(BuildContext context, String goal, String? level) {
  final (mode, how) = Goals.mode(goal, level: level);
  final cards = [for (final c in defaultHomeCards(goal).take(3)) homeCardInfo[c]?.$1].whereType<String>().toList();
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
    transitionDuration: Motion.of(context, const Duration(milliseconds: 320)),
    transitionBuilder: (_, a, __, child) {
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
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
                if (cards.isNotEmpty) line('home', 'Your Home now starts with ${cards.join(', ')}. Hold a card to move it.'),
                line('pep', how),
                line('calendar', 'Your week is tuned to the new goal. You can still move anything.'),
                const SizedBox(height: 14),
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
