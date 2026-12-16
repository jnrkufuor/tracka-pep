import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import '../widgets/board.dart' show BCta, BPepNote, bNote;
import 'feed_screens.dart' show showPostSheet;
import 'pitchside_screen.dart' show ChallengeResultScreen;
import 'home_screen.dart' show openUpload;
import 'review_screens.dart' show ReviewView;

/// One clip: the video (yours, or "what Pep saw"), key moments, and Pep's analysis.
class VideoScreen extends StatefulWidget {
  const VideoScreen({super.key, required this.videoId, this.startAt});

  final String videoId;
  final double? startAt;

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  Video? _v;
  String? _error;

  /// The details loaded but the video itself wouldn't play (missing file,
  /// expired link, slow network). Stage 6: say so, keep the rest of the page.
  bool _playFailed = false;
  VideoPlayerController? _player;
  bool _overlay = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    // Opening a video means its review isn't new any more (dots go away).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AppState>().markVideoSeen(widget.videoId);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _player?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final v = await context.read<AppState>().api.video(widget.videoId);
      if (!mounted) return;
      setState(() {
        _v = v;
        _error = null;
      });
      if (_player == null && v.videoUrl != null) {
        try {
          await _play(v.videoUrl!, seekTo: widget.startAt);
          if (mounted && _playFailed) setState(() => _playFailed = false);
        } catch (_) {
          if (mounted) setState(() => _playFailed = true);
        }
      }
      _poll?.cancel();
      if (v.processing) _poll = Timer(const Duration(seconds: 5), _load);
      if (!v.processing && mounted) context.read<AppState>().refresh();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _play(String url, {double? seekTo}) async {
    final old = _player;
    final c = VideoPlayerController.networkUrl(Uri.parse(url));
    await c.initialize();
    if (seekTo != null) await c.seekTo(Duration(milliseconds: (seekTo * 1000).round()));
    if (!mounted) {
      await c.dispose();
      return;
    }
    setState(() => _player = c);
    await old?.dispose();
  }

  Future<void> _toggleOverlay() async {
    final v = _v;
    if (v?.overlayUrl == null) return;
    final at = _player?.value.position.inMilliseconds;
    setState(() => _overlay = !_overlay);
    await _play(_overlay ? v!.overlayUrl! : v!.videoUrl!, seekTo: at == null ? null : at / 1000);
  }

  void _seek(double seconds) {
    _player?.seekTo(Duration(milliseconds: (seconds * 1000).round()));
    _player?.play();
  }

  /// Rename: a sheet that saves as you go (no Save button).
  Future<void> _rename() async {
    final s = context.read<AppState>();
    var title = _v?.title ?? '';
    await showEditSheet<void>(
      context,
      title: 'Rename video',
      child: TextFormField(
        initialValue: title,
        autofocus: true,
        maxLength: 120,
        decoration: const InputDecoration(labelText: 'Title', hintText: 'Sunday match, 2nd half'),
        onChanged: (v) => title = v,
      ),
    );
    if (title.trim() != (_v?.title ?? '')) {
      await s.renameVideo(widget.videoId, title.trim());
      await _load();
    }
  }

  Future<void> _delete() async {
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    final ok = await showEditSheet<bool>(
      context,
      title: 'Delete this video?',
      child: Builder(
        builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text("The video and Pep's notes on it are deleted for good.", style: TextStyle(fontSize: 14.5, color: Tk.inkSoft)),
          const SizedBox(height: 16),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Tk.gold, side: const BorderSide(color: Color(0x66FFC21A))),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete it'),
          ),
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Keep it')),
        ]),
      ),
    );
    if (ok == true) {
      await s.deleteVideo(widget.videoId);
      nav.pop();
    }
  }

  Future<void> _more(Video v) => showEditSheet<void>(
        context,
        title: v.displayTitle,
        child: Builder(
          // Dark pill rows with coloured icons, like every sheet of choices.
          builder: (ctx) => Column(children: [
            if (v.status == 'READY')
              PillRow(
                icon: 'share',
                color: context.accent.main,
                title: 'Post on Pitchside',
                onTap: () {
                  Navigator.of(ctx).pop();
                  showPostSheet(context, widget.videoId);
                },
              ),
            PillRow(
              icon: 'pencil',
              title: 'Rename',
              onTap: () {
                Navigator.of(ctx).pop();
                _rename();
              },
            ),
            PillRow(
              icon: 'trash',
              color: Tk.gold,
              titleColor: Tk.gold,
              title: 'Delete',
              onTap: () {
                Navigator.of(ctx).pop();
                _delete();
              },
            ),
          ]),
        ),
      );

  static const _kinds = {'match': 'Match', 'training': 'Training', 'drill': 'Test or drill', 'highlight': 'Highlight'};

  @override
  Widget build(BuildContext context) {
    final v = _v;
    final settings = context.watch<AppState>().settings;
    return Scaffold(
      appBar: AppBar(
        title: Text(v?.displayTitle ?? ''),
        actions: [
          if (v != null) IconButton(tooltip: 'More', onPressed: () => _more(v), icon: const TIcon('settings', size: 21, color: Tk.ink)),
        ],
      ),
      body: v == null
          ? (_error == null ? const Center(child: CircularProgressIndicator()) : StateView.error(onRetry: _load))
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
              if (_player != null) _Player(controller: _player!, moments: v.analysis?.moments ?? const [], onSeek: _seek),
              if (_player == null && _playFailed) ...[
                const InfoNote("This video won't play right now. Your notes and scores are still here."),
                Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: _load, child: const Text('Try again'))),
              ],
              if (v.overlayUrl != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _toggleOverlay,
                    icon: TIcon('eye2', size: 18, color: context.accent.main),
                    label: Text(_overlay ? 'Show my video' : 'Show what Pep saw'),
                  ),
                ),
              const SizedBox(height: 6),
              Text('${_kinds[v.clipType] ?? 'Video'} · ${DateFormat.yMMMd().add_jm().format(v.createdAt)}',
                  style: const TextStyle(fontSize: 13, color: Tk.faint)),
              const SizedBox(height: 14),
              // A challenge try: "Pep counted it" shows how it compares.
              if (v.challengeId != null) ...[
                BCta('See how it compares', icon: 'trophy', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChallengeResultScreen(videoId: v.id)))),
                const SizedBox(height: 14),
              ],
              if (v.processing) _Watching(v: v),
              // Saved to your profile only: Pep watches it if you ask.
              if (v.saved)
                BPepNote(
                  mood: PepMood.asking,
                  title: 'Want me to watch this?',
                  text: "I'll tell you what went well and what to work on.",
                  chip: 'Let Pep watch it',
                  onTap: () async {
                    try {
                      await context.read<AppState>().api.askPep(v.id);
                      await _load();
                    } catch (e) {
                      if (context.mounted) showToast(context, "Couldn't send it to Pep", detail: '$e', ok: false, aboveTabs: false);
                    }
                  },
                ),
              // Pep couldn't read it: say why, and offer to try again.
              if (v.status == 'FAILED')
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      const PepFace(PepMood.sorry, size: 30),
                      const SizedBox(width: 12),
                      Expanded(child: Text("Pep couldn't read this video", style: TType.rowTitle.copyWith(fontSize: 16, color: Tk.ink))),
                    ]),
                    const SizedBox(height: 8),
                    Text('Something went wrong on our side. Ask Pep again, or upload it again.', style: bNote.copyWith(fontSize: 13.5, color: Tk.inkSoft)),
                    // The technical reason, small, for reporting a problem.
                    if (v.error != null) ...[
                      const SizedBox(height: 6),
                      Text(v.error!, maxLines: 3, overflow: TextOverflow.ellipsis, style: bNote.copyWith(fontSize: 11, color: Tk.faint)),
                    ],
                    const SizedBox(height: 14),
                    BCta('Ask Pep Again', onTap: () async {
                      try {
                        await context.read<AppState>().api.askPep(v.id);
                        await _load();
                      } catch (e) {
                        if (context.mounted) showToast(context, "Couldn't send it to Pep", detail: '$e', ok: false, aboveTabs: false);
                      }
                    }),
                    const SizedBox(height: 8),
                    BCta('Upload Again', ghost: true, onTap: () => openUpload(context)),
                  ]),
                ),
              if (v.review != null) ...[
                ReviewView(review: v.review!, onSeek: _seek),
                const SizedBox(height: 22),
              ] else if (v.analysis?.summary != null) ...[
                Text(v.analysis!.summary!, style: const TextStyle(fontSize: 15, height: 1.45, color: Tk.ink)),
                const SizedBox(height: 16),
              ],
              if (v.analysis != null) _Measured(a: v.analysis!, settings: settings),
            ]),
    );
  }
}

class _Player extends StatelessWidget {
  const _Player({required this.controller, required this.moments, required this.onSeek});

  final VideoPlayerController controller;
  final List<Moment> moments;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    final total = controller.value.duration.inMilliseconds / 1000;
    return Column(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(Tk.rCard),
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          child: GestureDetector(
            onTap: () => controller.value.isPlaying ? controller.pause() : controller.play(),
            child: Stack(fit: StackFit.expand, children: [
              VideoPlayer(controller),
              ValueListenableBuilder(
                valueListenable: controller,
                builder: (_, v, __) => v.isPlaying
                    ? const SizedBox.shrink()
                    : Center(
                        child: const Glass(strong: true, child: SizedBox(width: 62, height: 62, child: Center(child: TIcon('play', size: 22, color: Colors.white)))),
                      ),
              ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 10),
      // Timeline: the playhead plus a dot for every moment (neon = good, cherry = work on).
      SizedBox(
        height: 28,
        child: LayoutBuilder(builder: (context, box) {
          return ValueListenableBuilder(
            valueListenable: controller,
            builder: (_, v, __) {
              final at = total == 0 ? 0.0 : (v.position.inMilliseconds / 1000) / total;
              return Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(999)),
                  ),
                ),
                Positioned(
                  left: (box.maxWidth * at).clamp(0, box.maxWidth - 2),
                  top: 4,
                  bottom: 4,
                  child: Container(width: 2, color: Tk.ink),
                ),
                for (final m in moments)
                  if (total > 0)
                    Positioned(
                      left: (box.maxWidth * (m.atSeconds / total)).clamp(0, box.maxWidth - 16),
                      top: 6,
                      child: GestureDetector(
                        onTap: () => onSeek(m.atSeconds),
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: m.good ? context.accent.main : Tk.gold,
                            shape: BoxShape.circle,
                            border: Border.all(color: Tk.bg, width: 3),
                          ),
                        ),
                      ),
                    ),
              ]);
            },
          );
        }),
      ),
    ]);
  }
}

/// Pep's status for this clip, in plain words, with how long it's been. If
/// it's been a long time, say so and what usually causes it, so a stuck clip
/// is easy to spot (and to report).
class _Watching extends StatelessWidget {
  const _Watching({required this.v});

  final Video v;

  @override
  Widget build(BuildContext context) {
    final mins = DateTime.now().difference(v.createdAt).inMinutes;
    final waiting = v.status == 'QUEUED';
    final slow = mins >= 10;
    final line = waiting
        ? (mins < 1 ? 'In the queue. Pep starts on it soon.' : 'In the queue for $mins min. Pep hasn\'t started it yet.')
        : (mins < 1 ? 'Pep is watching it now.' : 'Pep has been watching for $mins min.');
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: Tk.pep)),
          const SizedBox(width: 14),
          Expanded(child: Text(line, style: const TextStyle(fontSize: 14.5, color: Tk.ink))),
        ]),
        const SizedBox(height: 8),
        Text(
          slow
              ? (waiting
                  ? "That's longer than usual: Pep's worker may be asleep or can't reach the video. You can leave this screen; you'll get a message when it's done."
                  : "That's longer than usual. Long videos take more time. You'll get a message when it's done.")
              : 'Usually a few minutes. You can leave this screen.',
          style: bNote.copyWith(color: slow ? Tk.gold : null),
        ),
      ]),
    );
  }
}

class _Measured extends StatelessWidget {
  const _Measured({required this.a, required this.settings});

  final Analysis a;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final m = a.metrics;
    final tiles = <(String, String, String)>[
      if (m['top_speed_ms'] != null) ('Top speed', settings.speed(m['top_speed_ms']), settings.speedUnit),
      if (m['distance_m'] != null) ('Distance', m['distance_m']!.toStringAsFixed(0), 'm'),
      if (m['high_speed_runs'] != null) ('Sprints', m['high_speed_runs']!.toStringAsFixed(0), ''),
      if (m['touches_per_min'] != null) ('Touches a minute', m['touches_per_min']!.toStringAsFixed(0), ''),
      if (m['sprint_30m_s'] != null) ('30 m sprint', m['sprint_30m_s']!.toStringAsFixed(2), 's'),
      if (m['split_10m_s'] != null) ('10 m split', m['split_10m_s']!.toStringAsFixed(2), 's'),
      if (m['agility_5105_s'] != null) ('5-10-5', m['agility_5105_s']!.toStringAsFixed(2), 's'),
      if (m['juggles_best'] != null) ('Keepy-ups', m['juggles_best']!.toStringAsFixed(0), ''),
      if (m['dives'] != null) ('Dives', m['dives']!.toStringAsFixed(0), ''),
    ];
    if (tiles.isEmpty) return const SizedBox.shrink();
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('What Pep measured', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Tk.ink)),
        children: [
          for (final (label, value, unit) in tiles)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Expanded(child: Text(label, style: const TextStyle(fontSize: 14, color: Tk.muted))),
                Text('$value${unit.isEmpty ? '' : ' $unit'}',
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Tk.ink)),
              ]),
            ),
          const SizedBox(height: 8),
          const InfoNote(InfoNote.measured),
        ],
      ),
    );
  }
}
