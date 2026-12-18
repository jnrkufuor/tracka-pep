import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/swipe_tabs.dart';
import '../widgets/pep_parts.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import 'home_screen.dart' show openUpload;
import 'pep_screen.dart' show FilmTip, FocusScreen;
import 'training_screens.dart' show SessionScreen, WeekScreen;
import 'video_screen.dart';

/// Pep's reviews (canvas: Pep › Reviews, Match review, Tips, Tip drill).
///
/// A review is a story, not a score sheet: one headline, what went well, what
/// to work on (each with a time you tap to jump the video there), then tips,
/// each tied to a moment and a drill Pep picked for the kit you have. The
/// server builds it (pep/players/review.py); the app only lays it out.

String clipTime(double s) {
  final t = s.round();
  return '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
}

String clipKind(String type) => switch (type) {
      'match' => 'Match review',
      'training' => 'Training',
      'drill' => 'Drill',
      'highlight' => 'Highlight',
      _ => 'Video',
    };

class _TimeTag extends StatelessWidget {
  const _TimeTag(this.seconds, {required this.background, this.ink = Colors.black});

  final double seconds;
  final Color background;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(6)),
        child: Text(clipTime(seconds), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: ink)),
      );
}

/// The review inside a clip's page (VideoScreen), under the video.
class ReviewView extends StatelessWidget {
  const ReviewView({super.key, required this.review, required this.onSeek});

  final Review review;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final r = review;
    final planned = r.tips.where((t) => t.drill != null).map((t) => t.drill!).firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const PepTile(PepMood.proud, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.title, style: const TextStyle(fontFamily: TType.display, fontSize: 18, fontWeight: FontWeight.w600, color: Tk.ink)),
            if (r.text.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(r.text, style: const TextStyle(fontSize: 14, height: 1.45, color: Tk.inkSoft)),
            ],
          ]),
        ),
      ]),
      if (r.wentWell.isNotEmpty) ...[
        const SizedBox(height: 20),
        const BLab('What went well', list: true),
        _Moments(moments: r.wentWell, tag: a.main, tagInk: a.on, onSeek: onSeek),
      ],
      if (r.workOn.isNotEmpty) ...[
        const SizedBox(height: 20),
        const BLab('To work on', list: true),
        _Moments(moments: r.workOn, tag: Tk.gold, tagInk: Colors.black, onSeek: onSeek),
      ],
      if (r.tips.isNotEmpty) ...[
        const SizedBox(height: 20),
        const BLab('Tips', list: true),
        for (final t in r.tips) ...[TipCard(tip: t, onSeek: onSeek), const SizedBox(height: 10)],
      ],
      if (r.areas.isNotEmpty || planned != null) ...[
        const SizedBox(height: 10),
        const BLab('Where this goes', list: true),
        Panel(
          flat: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(children: [
            for (final ar in r.areas)
              _LinkRow(
                icon: 'pep',
                title: ar.name,
                sub: 'On Me, under ${ar.group}',
              ),
            if (planned != null)
              _LinkRow(
                icon: 'calendar',
                title: 'In your plan this week',
                sub: planned.name,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeekScreen())),
              ),
          ]),
        ),
      ],
    ]);
  }
}

class _Moments extends StatelessWidget {
  const _Moments({required this.moments, required this.tag, required this.tagInk, required this.onSeek});

  final List<ReviewMoment> moments;
  final Color tag;
  final Color tagInk;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) => Panel(
        flat: true,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Column(children: [
          for (final m in moments)
            Semantics(
              button: true,
              label: 'Play from ${clipTime(m.atSeconds)}',
              child: InkWell(
                onTap: () => onSeek(m.atSeconds),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    // Round 6: no lines in lists
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(padding: const EdgeInsets.only(top: 1), child: _TimeTag(m.atSeconds, background: tag, ink: tagInk)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(m.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Tk.ink)),
                        const SizedBox(height: 2),
                        Text(m.text, style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
                      ]),
                    ),
                    const Padding(padding: EdgeInsets.only(top: 2, left: 8), child: TIcon('play', size: 15, color: Tk.faint)),
                  ]),
                ),
              ),
            ),
        ]),
      );
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.icon, required this.title, required this.sub, this.onTap});

  final String icon;
  final String title;
  final String sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          IconTile(icon: icon, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
              Text(sub, style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// One tip: the moment it came from, what to do, and a drill (or "See the moment").
/// [onSeek] is set inside the clip's page; from Pep › Tips the tip opens the clip.
class TipCard extends StatelessWidget {
  const TipCard({super.key, required this.tip, this.onSeek, this.showClip = false});

  final ReviewTip tip;
  final ValueChanged<double>? onSeek;
  final bool showClip;

  void _seeMoment(BuildContext context) {
    final at = tip.atSeconds;
    if (onSeek != null && at != null) {
      onSeek!(at);
    } else if (tip.videoId != null) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoScreen(videoId: tip.videoId!, startAt: at)));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Canvas "Tips from your clips": a time pill and the area, then the clip
    // it came from (with Watch), the tip, and a lime text link to the drill.
    final drill = tip.drill;
    final a = context.accent;
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (tip.atSeconds != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
              child: Text(_clock(tip.atSeconds!), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.black)),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(child: Text(showClip ? tip.group : tip.areaName, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Tk.inkSoft))),
        ]),
        if (showClip && (tip.videoTitle ?? '').isNotEmpty) ...[
          const SizedBox(height: 12),
          Pressable(
            onTap: () => _seeMoment(context),
            semanticLabel: 'Watch the moment in ${tip.videoTitle}',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(999)),
              child: Row(children: [
                TIcon('play', size: 12, color: a.main),
                const SizedBox(width: 10),
                Expanded(child: Text(tip.videoTitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Tk.inkSoft))),
                const Text('Watch', style: TextStyle(fontSize: 12.5, color: Tk.muted)),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(tip.title, style: TType.rowTitle.copyWith(fontSize: 17, color: Tk.ink)),
        const SizedBox(height: 6),
        Text(tip.text, style: const TextStyle(fontSize: 13.5, height: 1.45, color: Tk.muted)),
        const SizedBox(height: 12),
        Pressable(
          onTap: drill != null ? () => showTipDrill(context, tip) : () => _seeMoment(context),
          semanticLabel: drill != null ? 'Try the drill, ${drill.minutes} minutes' : 'See the moment',
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(drill != null ? 'Try the drill, ${drill.minutes} min' : 'See the moment',
                style: TType.rowTitle.copyWith(fontSize: 14, color: drill != null ? a.main : Tk.ink)),
          ),
        ),
      ]),
    );
  }

  static String _clock(double s) => '${s ~/ 60}:${(s.round() % 60).toString().padLeft(2, '0')}';
}

/// The drill behind a tip (canvas: Tip drill): why, how, kit, and the safety line.
Future<void> showTipDrill(BuildContext context, ReviewTip tip) {
  final d = tip.drill!;
  const kitNames = {'ball': 'a ball', 'wall': 'a wall', 'cones': 'cones', 'friends': 'friends', 'space': 'space to run', 'gym': 'a gym'};
  final needs = [for (final n in d.needs) if (kitNames[n] != null) kitNames[n]!];
  return showEditSheet<void>(
    context,
    title: d.name,
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(['${d.minutes} min', ...needs].join(' · '), style: const TextStyle(fontSize: 13, color: Tk.muted)),
      const SizedBox(height: 14),
      Panel(
        color: Tk.pepTile,
        border: Tk.pepTile,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PepFace(PepMood.cheeky, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Why', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Tk.pep)),
              const SizedBox(height: 2),
              Text(tip.text, style: const TextStyle(fontSize: 14, height: 1.45, color: Tk.ink)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      const BLab('How', list: true),
      Text(d.how, style: const TextStyle(fontSize: 14.5, height: 1.5, color: Tk.ink)),
      const SizedBox(height: 16),
      const SafetyNote(SafetyNote.drill),
      const SizedBox(height: 8),
    ]),
  );
}

/// Pep › Video feedback (Stage 7g, board "Pep v2 · Video feedback"): your
/// footage in the middle. The latest review: the clip, one line from Pep,
/// the moments that mattered (tap one and the video opens at that second),
/// a link from what to work on to your focus and the session that trains
/// it, then earlier reviews in a short row. Sending another video is always
/// the + at the top. Pep watching, a clip he couldn't read, and a clip with
/// too little in it each say so plainly.
class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key});

  @override
  State<ReviewsScreen> createState() => _FeedbackState();
}

class _FeedbackState extends State<ReviewsScreen> {
  Video? latest;
  FocusState? focus;
  String? loadedFor;

  Future<void> _load(String id) async {
    loadedFor = id;
    final api = context.read<AppState>().api;
    try {
      final v = await api.video(id);
      if (mounted) setState(() => latest = v);
    } catch (_) {}
    try {
      final f = await api.focus();
      if (mounted) setState(() => focus = f);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    void go(Widget p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => p));
    final ready = s.videos.where((v) => v.status == 'READY').toList();
    final newestAny = s.videos.where((v) => v.processing || v.status == 'READY' || v.status == 'FAILED').firstOrNull;
    final newest = ready.firstOrNull;
    if (newest != null && loadedFor != newest.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(newest.id);
      });
    }
    final add = BRoundButton(icon: 'plus', label: 'Send Pep a video', onTap: () => openUpload(context, review: true));
    final fmt = DateFormat('d MMM');
    final children = <Widget>[];

    // A clip on its way or one Pep couldn't read: that's the newest news.
    if (newestAny != null && newestAny.processing) {
      children.addAll([
        Text('JUST SENT · ${clipKind(newestAny.clipType).toUpperCase()}', style: TType.eyebrow.copyWith(color: Tk.muted)),
        _Footage(video: newestAny, overlay: const _Overlay(mood: PepMood.watching, title: 'Pep is watching', text: 'Usually a few minutes. You can leave this page.')),
      ]);
    } else if (newestAny != null && newestAny.status == 'FAILED') {
      children.addAll([
        Text('${clipKind(newestAny.clipType).toUpperCase()} · ${fmt.format(newestAny.createdAt).toUpperCase()}', style: TType.eyebrow.copyWith(color: Tk.muted)),
        _Footage(video: newestAny, overlay: _Overlay(mood: PepMood.calm, title: "Pep couldn't read this one", text: newestAny.error ?? 'Film closer, from the side, with your whole body in the picture.')),
        BCta('Try another clip', icon: 'plus', onTap: () => openUpload(context, review: true)),
      ]);
    }

    if (newest == null) {
      if (children.isEmpty) {
        // Day one: one photo card and three short filming tips.
        // Day one: the app's empty state, with three short filming tips.
        children.add(EmptyState(
          icon: 'camera',
          tone: StateKind.pep,
          title: 'Show Pep how you play',
          message: 'Send a clip and Pep tells you what went well, and one thing to work on.',
          actionLabel: 'Send a clip',
          onAction: () => openUpload(context, review: true),
        ));
        children.addAll([
          const BLab('Filming tips', list: true),
          Panel(
            flat: true,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Column(children: [
              for (final (icon, title, sub) in const [('camera', 'Film from the side', 'So Pep sees the whole move'), ('you', 'Whole body in frame', 'Head to feet, and the ball'), ('clock', 'Up to 3 minutes', 'One clip, one moment of play')])
                BRow(icon: icon, title: title, sub: sub),
            ]),
          ),
        ]);
      }
      return BPage(eyebrow: 'Pep', title: 'Video feedback', actions: [add], children: children);
    }

    final v = latest?.id == newest.id ? latest! : newest;
    final r = v.review;
    final focusIds = {for (final f in focus?.focus ?? const <AreaLine>[]) f.id};
    // The moments that matter: what to work on first, then what went well,
    // at most four, in the order they happen in the clip.
    final moments = r == null ? <ReviewMoment>[] : ([...r.workOn.take(2), ...r.wentWell.take(4 - r.workOn.take(2).length)]..sort((a, b) => a.atSeconds.compareTo(b.atSeconds)));
    final linked = moments.where((m) => !m.good && m.area != null && focusIds.contains(m.area)).firstOrNull;
    final w = s.week;
    final session = linked == null || w == null
        ? null
        : [
            for (final d in w.days)
              if (!d.date.isBefore(w.today))
                for (final i in d.items)
                  if (i.kind == 'pep' && i.mode == 'normal' && i.status == 'planned') (d, i),
          ].firstOrNull;
    final earlier = ready.skip(1).take(6).toList();

    children.addAll([
      Text('LATEST · ${v.displayTitle.toUpperCase()} · ${fmt.format(v.createdAt).toUpperCase()}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.eyebrow.copyWith(color: Tk.muted)),
      _Footage(
        video: v,
        times: [for (final m in moments) (m.atSeconds, m.good)],
        onTap: () => go(VideoScreen(videoId: v.id)),
        onTime: (t) => go(VideoScreen(videoId: v.id, startAt: t)),
      ),
      if (r != null)
        PepLine(r.text.isNotEmpty ? r.text : r.title)
      else if (v.reviewNote != null)
        PepLine(v.reviewNote!),
      // Not enough in this clip to say much: say so, never guess.
      if (r != null && moments.isEmpty)
        const Text("Not enough in this clip for Pep to point at moments. He'll look again in your next one before changing anything in your plan.", style: TextStyle(fontSize: 13.5, height: 1.45, color: Tk.muted)),
      if (moments.isNotEmpty)
        Column(children: [
          for (final m in moments)
            _MomentRow(m: m, focus: m == linked, onTap: () => go(VideoScreen(videoId: v.id, startAt: m.atSeconds))),
        ]),
      if (linked != null && session != null) DayItemCard(day: session.$1, item: session.$2, onOpen: () => go(SessionScreen(sessionKey: session.$2.id))),
      if (linked != null && session == null)
        DayCard(icon: 'target', colour: context.accent.main, eyebrow: 'Part of your focus', title: linked.areaName ?? 'My focus', onTap: () => go(const FocusScreen())),
      // Owner (Stage 7g round 2): past reviews are always easy to find. The
      // last few as the app's small cards, and See all for every one.
      BLab('Past reviews', link: 'See all', onLink: () => go(const AllReviewsScreen())),
      if (earlier.isEmpty)
        const DayCard(icon: 'pep', colour: Tk.pep, eyebrow: 'Past reviews', title: 'Only this one so far', sub: 'Every review Pep writes is kept here')
      else
        for (final e in earlier.take(3)) _PastReview(video: e, onTap: () => go(VideoScreen(videoId: e.id))),
      Panel(
        flat: true,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: BRow(icon: 'pep', iconColor: Tk.pep, title: 'All tips', sub: "Everything Pep has told you, by skill", chevron: true, divider: false, onTap: () => go(const TipsScreen())),
      ),
    ]);
    return BPage(eyebrow: 'Pep', title: 'Video feedback', actions: [add], children: children);
  }
}

/// A past review as the app's small card: the clip's picture, when, the
/// title and Pep's one line.
class _PastReview extends StatelessWidget {
  const _PastReview({required this.video, required this.onTap});

  final Video video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Review: ${video.displayTitle}',
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
            decoration: BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(Tk.rTile)),
            child: Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox(width: 56, height: 56, child: BThumb(url: video.thumbnailUrl, height: 56, radius: 0))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${clipKind(video.clipType)} · ${DateFormat('d MMM').format(video.createdAt)}'.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.eyebrow.copyWith(color: Tk.muted, fontSize: 10)),
                  const SizedBox(height: 2),
                  Text(video.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                  if (video.reviewNote != null) Text(video.reviewNote!, maxLines: 1, overflow: TextOverflow.ellipsis, style: bNote),
                ]),
              ),
              const SizedBox(width: 8),
              const TIcon('chevron', size: 12, color: Tk.faint),
            ]),
          ),
        ),
      );
}

/// The clip itself, big: its picture, a play button, and the times of the
/// moments Pep picked (tap one to open the video at that second).
class _Footage extends StatelessWidget {
  const _Footage({required this.video, this.times = const [], this.onTap, this.onTime, this.overlay});

  final Video video;
  final List<(double, bool)> times;
  final VoidCallback? onTap;
  final ValueChanged<double>? onTime;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) => Semantics(
        button: onTap != null,
        label: 'Play ${video.displayTitle}',
        child: Pressable(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Tk.rCard),
            child: SizedBox(
              height: 220,
              child: Stack(fit: StackFit.expand, children: [
                BThumb(url: video.thumbnailUrl, height: 220, radius: 0),
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [.5, 1], colors: [Color(0x00000000), Color(0xB3000000)]))),
                if (overlay != null)
                  Container(color: const Color(0x99000000), child: overlay)
                else
                  const Center(child: GlassButton(icon: 'play', label: 'Play', size: 56)),
                if (times.isNotEmpty && overlay == null)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final (t, good) in times)
                        Pressable(
                          onTap: () => onTime?.call(t),
                          semanticLabel: 'Open at ${clock(t)}',
                          child: BChip(clock(t), color: good ? Tk.green : Tk.gold, background: const Color(0xB3000000)),
                        ),
                    ]),
                  ),
              ]),
            ),
          ),
        ),
      );
}

/// mm:ss for a moment's time.
String clock(double seconds) {
  final t = seconds.round();
  return '${t ~/ 60}:${(t % 60).toString().padLeft(2, '0')}';
}

class _Overlay extends StatelessWidget {
  const _Overlay({required this.mood, required this.title, required this.text});

  final PepMood mood;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          PepFace(mood, size: 48),
          const SizedBox(height: 10),
          Text(title, textAlign: TextAlign.center, style: TType.rowTitle.copyWith(fontSize: 17, color: Colors.white)),
          const SizedBox(height: 4),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, height: 1.4, color: Color(0xCCFFFFFF))),
        ]),
      );
}

/// One moment from the clip: its time (green went well, gold to work on),
/// what happened, and a "Your focus" tag when it's about your focus.
class _MomentRow extends StatelessWidget {
  const _MomentRow({required this.m, required this.onTap, this.focus = false});

  final ReviewMoment m;
  final bool focus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = m.good ? Tk.green : Tk.gold;
    return Semantics(
      button: true,
      label: '${clock(m.atSeconds)}, ${m.good ? 'went well' : 'to work on'}: ${m.title}${focus ? ', your focus' : ''}. Opens the video there.',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Container(
              width: 50,
              padding: const EdgeInsets.symmetric(vertical: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.withValues(alpha: .14), borderRadius: BorderRadius.circular(10)),
              child: Text(clock(m.atSeconds), style: TType.rowTitle.copyWith(fontSize: 13, color: c)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.title.isNotEmpty ? m.title : m.text, style: const TextStyle(fontSize: 14.5, height: 1.35, color: Tk.ink)),
                if (focus) ...[
                  const SizedBox(height: 3),
                  Row(children: [
                    TIcon('target', size: 12, color: context.accent.main),
                    const SizedBox(width: 5),
                    Text('Your focus', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.accent.main)),
                  ]),
                ],
              ]),
            ),
            const TIcon('play', size: 13, color: Tk.muted),
          ]),
        ),
      ),
    );
  }
}

/// Every review, in tabs: New, Reviewed, Saved (Stage 7g: opened from
/// Video feedback's "All"; the main page is now the latest review).
class AllReviewsScreen extends StatefulWidget {
  const AllReviewsScreen({super.key});

  @override
  State<AllReviewsScreen> createState() => _ReviewsScreenState();
}

/// Video feedback (UX spec v1.1 §7): the newest review, one related tip,
/// then every review. Tips have their own page; nothing is shown twice.
class _ReviewsScreenState extends State<AllReviewsScreen> {
  List<ReviewTip>? tips;

  /// The open tab; null until you pick one (then New if there's anything new).
  String? tab;

  @override
  void initState() {
    super.initState();
    context.read<AppState>().api.tips().then((t) {
      if (mounted) setState(() => tips = t);
    }).catchError((_) {
      if (mounted) setState(() => tips = const []);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final watching = s.videos.where((v) => v.processing).toList();
    final ready = s.videos.where((v) => v.status == 'READY').toList();
    final newest = ready.firstOrNull;
    final fresh = [for (final v in ready) if (s.isNewReview(v)) v];
    final seen = [for (final v in ready) if (!s.isNewReview(v)) v];
    final saved = [for (final v in ready) if (v.reviewSaved) v];
    final shownTab = tab ?? (fresh.isNotEmpty ? 'new' : 'seen');
    // The tip from the newest review if there is one, else the newest tip.
    final tip = tips?.where((t) => t.videoId == newest?.id).firstOrNull ?? tips?.firstOrNull;
    void go(Widget p) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => p));
    return BPage(
      eyebrow: 'Video feedback',
      title: 'All reviews',
      // Stage 7b: the main action stays at the bottom of the screen.
      bottom: BCta('Send Pep a video', onTap: () => openUpload(context, review: true)),
      children: [
        for (final v in watching)
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              const PepFace(PepMood.watching, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Pep is watching ${v.displayTitle}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Tk.ink)),
                  const SizedBox(height: 2),
                  const Text("Usually ready in a few minutes. I'll let you know.", style: bNote),
                ]),
              ),
            ]),
          ),
        if (ready.isEmpty && watching.isEmpty)
          const BDashed(
            padding: EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("No feedback yet. Send me a video like this and I'll show you one thing you do well and one to try.",
                  style: TextStyle(fontSize: 13, height: 1.45, color: Tk.muted)),
              SizedBox(height: 14),
              FilmTip('camera', 'Film from the side', 'Halfway line or touchline, phone sideways'),
              SizedBox(height: 14),
              FilmTip('you', 'Keep your whole body in frame', 'Head to boots, the whole video'),
              SizedBox(height: 14),
              FilmTip('clock', 'Up to 3 minutes', 'One drill, or a short passage of a match'),
            ]),
          ),
        // Stage 7f: three tabs. New until you've opened it; then Reviewed;
        // Saved is the ones you bookmarked on the review.
        if (ready.isNotEmpty) ...[
          // Stage 7g: swipeable tabs (widgets/swipe_tabs.dart).
          SwipeTabs<String>(
            initial: shownTab,
            onChanged: (t) => tab = t,
            tabs: {
              'new': fresh.isEmpty ? 'New' : 'New (${fresh.length})',
              'seen': 'Reviewed',
              'saved': 'Saved',
            },
            page: (context, t) => SwipeTabs.stack(switch (t) {
              'new' => [
                  if (fresh.isEmpty)
                    const EmptyState(compact: true, tone: StateKind.pep, icon: 'pep', title: "You're up to date", message: "You've opened every review. New ones show here first."),
                  for (final v in fresh) _ReviewRow(v, fresh: true),
                  if (tip != null) ...[
                    BLab('One thing to try', link: 'All tips', onLink: () => go(const TipsScreen())),
                    TipCard(tip: tip, showClip: true),
                  ],
                ],
              'seen' => [
                  if (seen.isEmpty)
                    const EmptyState(compact: true, tone: StateKind.pep, icon: 'clip', title: 'Nothing reviewed yet', message: "Reviews you've opened move here, newest first."),
                  for (final v in seen) _ReviewRow(v),
                ],
              _ => [
                  if (saved.isEmpty)
                    const EmptyState(compact: true, tone: StateKind.pep, icon: 'bookmark', title: 'No saved reviews', message: 'Open a review and tap the bookmark to keep it here.'),
                  for (final v in saved) _ReviewRow(v),
                ],
            }),
          ),
        ],
      ],
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow(this.v, {this.fresh = false});

  final Video v;
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    // Canvas "Reviews": a violet card per review (violet = Pep), a round
    // thumbnail, the kind, the title and what Pep found.
    final kind = clipKind(v.clipType).toUpperCase();
    return Pressable(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoScreen(videoId: v.id))),
      semanticLabel: 'Review: ${v.displayTitle}',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Tk.rCard),
          gradient: const LinearGradient(colors: [Color(0xFF6A3BF5), Color(0xFF8B5CF6)], begin: Alignment.centerLeft, end: Alignment.centerRight),
        ),
        child: Row(children: [
          ClipOval(child: SizedBox(width: 58, height: 58, child: BThumb(url: v.thumbnailUrl, height: 58, radius: 0))),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fresh ? '$kind, NEW' : kind, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xCCFFFFFF), letterSpacing: 0.8)),
              const SizedBox(height: 2),
              Text(v.displayTitle, style: TType.rowTitle.copyWith(fontSize: 18, color: Colors.white)),
              if (v.reviewNote != null) ...[
                const SizedBox(height: 4),
                Text(v.reviewNote!, style: const TextStyle(fontSize: 12.5, color: Color(0xE6FFFFFF))),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Pep › Tips: every tip from your clips, newest first, filtered by skill group.
class TipsScreen extends StatefulWidget {
  const TipsScreen({super.key});

  @override
  State<TipsScreen> createState() => _TipsScreenState();
}

class _TipsScreenState extends State<TipsScreen> {
  late Future<List<ReviewTip>> _tips = context.read<AppState>().api.tips();
  String _group = 'All';

  void _reload() => setState(() => _tips = context.read<AppState>().api.tips());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ReviewTip>>(
      future: _tips,
      builder: (context, snap) {
        final all = snap.data ?? const <ReviewTip>[];
        final groups = ['All', ...{for (final t in all) t.group}];
        final shown = _group == 'All' ? all : all.where((t) => t.group == _group).toList();
        return BPage(
          eyebrow: 'Pep',
          title: 'Tips from your videos',
          sub: 'Things to try next time, each from a real moment in your videos.',
          gap: 14,
          children: [
            if (snap.hasError)
              StateView.error(onRetry: _reload)
            else if (!snap.hasData) ...[
              const Skeleton(height: 220),
              const Skeleton(height: 220),
            ] else if (all.isEmpty)
              EmptyState(
                tone: StateKind.pep,
                icon: 'pep',
                title: 'No tips yet',
                message: "Send Pep a video. He'll find one thing you do well and one thing to try next.",
                actionLabel: 'Send Pep a video',
                onAction: () => openUpload(context, review: true),
              )
            else ...[
              if (groups.length > 3)
                DropdownField<String>(label: 'Show', options: {for (final g in groups) g: g}, value: _group, onChanged: (g) => setState(() => _group = g))
              else if (groups.length > 2)
                SingleChips<String>(options: {for (final g in groups) g: g}, value: _group, onChanged: (g) => setState(() => _group = g)),
              for (final t in shown) TipCard(tip: t, showClip: true),
            ],
          ],
        );
      },
    );
  }
}
