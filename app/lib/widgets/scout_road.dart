import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import 'board.dart';
import 'ds.dart';

/// One step of profile preparation: what to do, whether it's done, and
/// where to go to do it.
typedef RoadStep = ({String title, String sub, bool done, VoidCallback? go});

/// Your academy pathway: profile preparation (Home's Pathway card and the
/// Pep tab).
///
/// Concept: a CHECKLIST that guides, not a gate. It lists what a player can
/// prepare and share: the basics, a tested starting point, real match
/// footage, every key skill for the position seen at least once, and steady
/// training. Finishing it does NOT mean "academy ready" (nobody can promise
/// that), and nothing here is compulsory for training or progress: a photo
/// and height are optional extras on the profile, never steps (UX spec
/// v1.1, Stage 2 refinement). Each step is worked out from what the app
/// already knows (no guesses, no scores).
///
/// [onStep] opens the screen for a step (the caller knows the screens).
List<RoadStep> roadSteps(AppState s, {required Map<String, VoidCallback> go}) {
  if (s.goalCfg?.id == 'discover') return profileSteps(s, go: go);
  final p = s.me?.profile;
  final videos = s.videos;
  final areas = s.coach?.skillAreas;
  final key = [for (final g in areas?.groups ?? const <SkillGroup>[]) ...g.items.where((i) => i.key)];
  final keySeen = key.where((i) => i.measured).length;
  final sessionsDone = [
    for (final d in s.week?.days ?? const <WeekDay>[])
      for (final i in d.items)
        if (i.isPep && i.status == 'done') i,
  ].length;
  return [
    (
      title: 'Add your position and foot',
      sub: 'So Pep picks the right skills for you',
      done: (p?.positions.isNotEmpty ?? false) && p?.foot != null,
      go: go['profile'],
    ),
    (
      title: 'Do your first test',
      sub: 'Pep times you, so you know where you start',
      done: videos.any((v) => v.clipType == 'drill' && v.status == 'READY'),
      go: go['test'],
    ),
    (
      title: 'Send Pep a match video',
      sub: 'Short match videos show how you really play',
      done: videos.any((v) => v.clipType == 'match' && v.status == 'READY'),
      go: go['clip'],
    ),
    (
      title: 'Get every key skill seen',
      sub: key.isEmpty ? 'The skills that matter most for your position' : '$keySeen of ${key.length} seen so far',
      done: key.isNotEmpty && keySeen == key.length,
      go: go['skills'],
    ),
    (
      title: 'Train twice this week',
      sub: '$sessionsDone of 2 sessions done',
      done: sessionsDone >= 2,
      go: go['week'],
    ),
    (
      title: 'Have 3 videos Pep has watched',
      sub: '${videos.where((v) => v.status == 'READY').length} so far',
      done: videos.where((v) => v.status == 'READY').length >= 3,
      go: go['clip'],
    ),
  ];
}

/// Get discovered (Stage 7): setting up a player profile you can share.
///
/// Profile first, not training first: no test, no plan and no club in the
/// list. Every step is optional and none of them gates sharing (the card can
/// be shared at any point; under 18 that needs the guardian's yes, decided by
/// the server). "Done" here means "added", never "good enough": the steps
/// don't rate the player. Under 18, the photo never goes on the card, so the
/// step asks only for a few words.
List<RoadStep> profileSteps(AppState s, {required Map<String, VoidCallback> go}) {
  final p = s.me?.profile;
  final minor = (p?.age ?? 99) < 18;
  final hasBio = (p?.bio ?? '').trim().isNotEmpty;
  return [
    (
      title: 'Add your position and foot',
      sub: "Recommended. Skip it if you're not sure yet",
      done: (p?.positions.isNotEmpty ?? false) && p?.foot != null,
      go: go['profile'],
    ),
    (
      title: minor ? 'Add a few words about your game' : 'Add a photo and a few words',
      sub: minor ? 'Optional. Your photo stays off your card while you are under 18' : 'Optional. You choose whether the photo shows on your card',
      done: minor ? hasBio : hasBio || p?.photoUrl != null,
      go: go['about'] ?? go['profile'],
    ),
    (
      title: 'Show how you play',
      sub: 'Street, a kickabout, a match, drills or just you and a ball: it all counts',
      done: s.videos.isNotEmpty,
      go: go['clip'],
    ),
  ];
}

class ScoutRoad extends StatelessWidget {
  const ScoutRoad({super.key, required this.go, this.compact = false});

  /// Where each step's button goes: profile, test, clip, skills, week.
  final Map<String, VoidCallback> go;

  /// Home shows the next step only; the Pep tab shows every step.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final a = context.accent;
    final steps = roadSteps(s, go: go);
    final done = steps.where((x) => x.done).length;
    final next = steps.where((x) => !x.done).firstOrNull;
    final profile = s.goalCfg?.id == 'discover';
    final (String title, String line) = profile
        ? done == steps.length
            ? ('Your profile is set up', 'Add videos whenever you like. It shows who you are, not a rating.')
            : ('Your player profile', "Set it up your way. Share it whenever you're ready.")
        : done == steps.length
            ? ('Your profile is prepared', 'Keep training and adding videos. Preparation, not a promise of a place.')
            : ('Your academy pathway', 'Profile preparation, one step at a time.');
    // The pathway is the most important card where it shows: a subtle
    // glow of the main colour (Stage 7b), blended onto the
    // card colour first so it never fades through to the black page.
    return Panel(
      // The subtle glow from the top-left corner, in the main colour only.
      gradient: RadialGradient(
        center: Alignment.topLeft,
        radius: 1.3,
        colors: [Color.alphaBlend(a.main.withValues(alpha: .12), Tk.card), Color.alphaBlend(a.main.withValues(alpha: .04), Tk.card), Tk.card],
        stops: const [0, .45, .85],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _Ring(value: done / steps.length, colour: a.main, label: '$done/${steps.length}'),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TType.rowTitle.copyWith(fontSize: 17, color: Tk.ink)),
              const SizedBox(height: 2),
              Text(line, style: bNote.copyWith(fontSize: 13)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        // Expands in place (Stage 7b), no new page.
        AnimatedSize(
          duration: Motion.of(context, const Duration(milliseconds: 260)),
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: Column(children: [
            if (compact && next != null)
              _StepRow(step: next, next: true)
            else
              for (final x in steps) _StepRow(step: x, next: identical(x, next)),
          ]),
        ),
        // Get discovered: preview and share are always there, whatever is
        // done (sharing never waits for the steps).
        if (profile && (go['preview'] != null || go['share'] != null)) ...[
          const SizedBox(height: 12),
          Row(children: [
            if (go['preview'] != null)
              Expanded(child: OutlinedButton(onPressed: go['preview'], child: const Text('Preview my card'))),
            if (go['preview'] != null && go['share'] != null) const SizedBox(width: 10),
            if (go['share'] != null) Expanded(child: FilledButton(onPressed: go['share'], child: const Text('Share my card'))),
          ]),
        ],
      ]),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, required this.next});

  final RoadStep step;
  final bool next;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    return Pressable(
      onTap: step.done ? null : step.go,
      semanticLabel: '${step.title}${step.done ? ', done' : ''}',
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: next ? Tk.card2 : Colors.transparent, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: step.done ? a.main : Colors.transparent,
              border: step.done ? null : Border.all(color: next ? a.main : const Color(0xFF3A3A3A), width: 2),
            ),
            child: step.done ? TIcon('check', size: 12, color: a.on, stroke: 6) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(step.title,
                  style: TType.rowTitle.copyWith(
                    fontSize: 14.5,
                    color: step.done ? Tk.muted : Tk.ink,
                    decoration: step.done ? TextDecoration.lineThrough : null,
                    decorationColor: Tk.muted,
                  )),
              if (!step.done) Text(step.sub, style: bNote),
            ]),
          ),
          if (next)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: a.main, borderRadius: BorderRadius.circular(999)),
              child: Text('Go', style: TextStyle(fontFamily: TType.display, fontSize: 13.5, fontWeight: FontWeight.w600, color: a.on)),
            ),
        ]),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.value, required this.colour, required this.label});

  final double value;
  final Color colour;
  final String label;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 54,
        height: 54,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value),
          duration: Motion.of(context, const Duration(milliseconds: 700)),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => CustomPaint(
            painter: _RingPaint(v, colour),
            child: Center(child: Text(label, style: TType.rowTitle.copyWith(fontSize: 13, color: Tk.ink))),
          ),
        ),
      );
}

class _RingPaint extends CustomPainter {
  _RingPaint(this.v, this.c);

  final double v;
  final Color c;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(3);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()..color = c.withValues(alpha: .18)..style = PaintingStyle.stroke..strokeWidth = 5);
    if (v > 0) {
      canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false,
          Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_RingPaint o) => o.v != v || o.c != c;
}
