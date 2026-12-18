import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/swipe_tabs.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import 'home_screen.dart' show openUpload;
import 'pep_screen.dart' show FilmTip;
import 'training_screens.dart' show WeekScreen;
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
      const SizedBox(height: 16),
      InfoNote(r.source == 'gemini' ? InfoNote.pep : '${InfoNote.pep} These notes were written from your measurements.'),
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

/// Pep › Reviews: clips Pep is watching, then ready reviews, newest first.
class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key});

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

/// Video feedback (UX spec v1.1 §7): the newest review, one related tip,
/// then every review. Tips have their own page; nothing is shown twice.
class _ReviewsScreenState extends State<ReviewsScreen> {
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
      eyebrow: 'Pep',
      title: 'Feedback',
      sub: 'What Pep saw in your videos: what went well and one thing to try next.',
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
        const InfoNote(InfoNote.pep),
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
              const InfoNote(InfoNote.pep),
            ],
          ],
        );
      },
    );
  }
}
