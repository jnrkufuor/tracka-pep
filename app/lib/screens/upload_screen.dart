import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../util/local_video.dart';
import '../widgets/board.dart' show BCta, BGroup, BSettingRow;
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import '../widgets/profile_fields.dart' show FieldLabel;

/// Upload a clip: pick it, say what it is, tap yourself (and the cones, for a drill), send it to Pep.
class UploadScreen extends StatefulWidget {
  const UploadScreen({super.key, this.drill, this.challenge, this.title, this.review = false});

  /// Came from "Ask Pep about a video": Pep's review starts switched on
  /// (still the player's choice).
  final bool review;

  final String? drill;

  /// A Pitchside challenge id: the clip counts as an attempt (private unless posted).
  final String? challenge;
  final String? title;

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  XFile? _file;
  VideoPlayerController? _video;
  final _title = TextEditingController();
  String _clipType = 'match';

  /// Let Pep watch it (a review). Off by default for a clip you're adding to
  /// your profile; tests and challenges always go to Pep, because Pep counts them.
  bool _pep = false;
  // Stage 7b: what happens once it's uploaded, chosen here, not hidden
  // behind press-and-hold afterwards. Both off: private by default.
  bool _post = false;
  bool _portfolio = false;
  bool get _pepAlways => _clipType == 'drill' || widget.challenge != null;
  String? _drill;
  Offset? _target; // where you are, as a share of the frame (0..1)
  double _targetAt = 0;
  final List<Offset> _cones = [];
  double _conesAt = 0;
  double? _progress;

  @override
  void initState() {
    super.initState();
    if (widget.title != null) _title.text = widget.title!;
    _pep = widget.review;
    if (widget.challenge != null && widget.drill == null) _clipType = 'highlight';
    if (widget.drill != null) {
      _clipType = 'drill';
      _drill = widget.drill;
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    _title.dispose();
    super.dispose();
  }

  Drill? get _drillInfo => context.read<AppState>().meta?.drills[_drill];
  bool get _needsCones => _clipType == 'drill' && (_drillInfo?.needsCalibration ?? false);
  int get _conesNeeded => _drillInfo?.cones.length ?? 0;

  Future<void> _pick(ImageSource source) async {
    final file = await ImagePicker().pickVideo(source: source, maxDuration: const Duration(minutes: 3));
    if (file == null) return;
    final old = _video;
    final controller = localVideoController(file.path);
    await controller.initialize();
    await controller.setLooping(true);
    setState(() {
      _file = file;
      _video = controller;
      _target = null;
      _cones.clear();
    });
    await old?.dispose();
  }

  void _tap(TapUpDetails d, Size size) {
    final v = _video;
    if (v == null) return;
    if (!_pep && !_pepAlways) {
      // No marker needed when Pep isn't watching: a tap just plays or pauses.
      v.value.isPlaying ? v.pause() : v.play();
      return;
    }
    v.pause();
    final p = Offset((d.localPosition.dx / size.width).clamp(0, 1), (d.localPosition.dy / size.height).clamp(0, 1));
    final seconds = v.value.position.inMilliseconds / 1000;
    setState(() {
      if (_needsCones && _cones.length < _conesNeeded) {
        _cones.add(p);
        _conesAt = seconds;
      } else {
        _target = p;
        _targetAt = seconds;
      }
    });
  }

  String get _hint {
    if (_needsCones && _cones.length < _conesNeeded) {
      final c = _drillInfo!.cones[_cones.length];
      return 'Pause on a clear frame, then tap cone ${_cones.length + 1} of $_conesNeeded: '
          '${c[0].toStringAsFixed(0)} m along, ${c[1].toStringAsFixed(0)} m across.';
    }
    if (!_pep && !_pepAlways) return '';
    return _target == null
        ? 'Pause where you\'re clearly in shot and tap yourself, so Pep follows the right player.'
        : 'Got you. Tap again to move the marker.';
  }

  bool get _ready => _file != null && (!_needsCones || _cones.length == _conesNeeded) && (_clipType != 'drill' || _drill != null);

  Future<void> _upload() async {
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    final meta = <String, dynamic>{
      'title': _title.text.trim(),
      'clipType': _clipType,
      'review': _pep || _pepAlways,
      if (_post) 'post': true,
      if (_portfolio) 'portfolio': true,
      if (_clipType == 'drill') 'drill': _drill,
      if (widget.challenge != null) 'challenge': widget.challenge,
      if (_target != null) 'target': {'x': _target!.dx, 'y': _target!.dy},
      if (_target != null) 'targetAtSeconds': _targetAt,
      if (_needsCones)
        'calibration': {
          'atSeconds': _conesAt,
          'imagePoints': [for (final c in _cones) {'x': c.dx, 'y': c.dy}],
          'worldPointsM': _drillInfo!.cones,
        },
    };
    setState(() => _progress = 0);
    _video?.pause();
    try {
      // Saved to the queue first; it sends now, on Wi-Fi, or when you're back online.
      await s.upload(_file!, meta);
      // Back to where you were: the upload carries on, and Home shows it.
      nav.popUntil((r) => r.isFirst);
      if (mounted) showToast(context, 'Uploading your video', detail: 'You can keep using the app.', aboveTabs: true);
    } catch (e) {
      if (mounted) {
        setState(() => _progress = null);
        showToast(context, "Couldn't save the video", detail: '$e', ok: false, aboveTabs: false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = context.watch<AppState>().meta;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 28), children: [
          if (_video == null) ...[
            Text('Add a video', style: t.headlineLarge),
            const SizedBox(height: 4),
            const Text('Up to 3 minutes.', style: TextStyle(fontSize: 13.5, color: Tk.muted)),
            const SizedBox(height: 16),
            // Two pills side by side, like Warm-up / Plan a game on Home:
            // Film now is the main action (lime), From your phone is black and lime.
            if (kIsWeb)
              BCta('Choose a video', icon: 'clip', onTap: () => _pick(ImageSource.gallery))
            else
              ActionPills(
                first: ('camera', 'Film now', () => _pick(ImageSource.camera)),
                second: ('clip', 'Upload', () => _pick(ImageSource.gallery)),
              ),
          ] else ...[
            _Preview(video: _video!, target: _target, cones: _cones, hint: _hint, onTap: _tap),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => _pick(ImageSource.gallery), child: const Text('Choose another')),
            ),
          ],
          const SizedBox(height: 12),
          const FieldLabel('What kind of video'),
          SingleChips<String>(
            options: const {'match': 'Match', 'training': 'Training', 'drill': 'Test or drill', 'highlight': 'Highlight'},
            value: _clipType,
            scroll: false,
            onChanged: (v) => setState(() {
              _clipType = v;
              _cones.clear();
              if (v == 'drill') _drill ??= meta?.drills.keys.first;
            }),
          ),
          if (_clipType == 'highlight')
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Highlights are great to keep, but they only show your best moments, so Pep trusts them less.',
                  style: TextStyle(color: Tk.faint, fontSize: 12.5)),
            ),
          if (_clipType == 'drill' && meta != null) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _drill,
              isExpanded: true,
              dropdownColor: Tk.card2,
              decoration: const InputDecoration(labelText: 'Which drill'),
              items: [for (final d in meta.drills.values) DropdownMenuItem(value: d.id, child: Text(d.label))],
              onChanged: (v) => setState(() {
                _drill = v;
                _cones.clear();
              }),
            ),
            if (_drillInfo != null) ...[
              const SizedBox(height: 10),
              Panel(
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  TIcon('cone', color: context.accent.main, size: 22),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_drillInfo!.how, style: const TextStyle(fontSize: 13.5, color: Tk.ink))),
                ]),
              ),
              const SizedBox(height: 8),
              const SafetyNote(SafetyNote.drill),
            ],
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _title,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Title (optional)', hintText: 'e.g. Sunday league vs Hearts U17'),
          ),
          const SizedBox(height: 8),
          // Pep is optional: a clip can just go on your profile.
          if (_pepAlways)
            const Panel(
              child: Row(children: [
                PepFace(PepMood.counting, size: 26),
                SizedBox(width: 12),
                Expanded(child: Text('Pep will watch this and count it.', style: TextStyle(fontSize: 14, color: Tk.ink))),
              ]),
            )
          else
            BGroup([
              BSettingRow(
                title: 'Let Pep watch it',
                sub: 'Get tips on what went well and what to work on',
                toggle: _pep,
                onToggle: (v) => setState(() => _pep = v),
                divider: false,
              ),
            ]),
          const SizedBox(height: 10),
          // One video, private by default (UX spec v1.1 §10). Reviews, the
          // portfolio and Pitchside are separate choices on the same video.
          BGroup([
            BSettingRow(
              title: 'Add to your portfolio',
              sub: 'Shows on your player card',
              toggle: _portfolio,
              onToggle: (v) => setState(() => _portfolio = v),
            ),
            if (context.watch<AppState>().me?.can('post') ?? false)
              BSettingRow(
                title: 'Post on Pitchside',
                sub: 'Everyone on Tracka can watch it',
                toggle: _post,
                onToggle: (v) => setState(() => _post = v),
                divider: false,
              )
            else
              const BSettingRow(
                title: 'Post on Pitchside',
                sub: 'Under 18: your guardian says yes first',
                divider: false,
              ),
          ]),
          const SizedBox(height: 10),
          InfoNote(_post ? 'It goes on Pitchside once it has uploaded.' : 'Only you can see it unless you post it.'),
          const SizedBox(height: 12),
          if (_progress != null) ...[
            const Text('Saving your video…', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            const LinearProgressIndicator(minHeight: 4),
            const SizedBox(height: 12),
          ],
          FilledButton(
            onPressed: _ready && _progress == null ? _upload : null,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            child: Text(_pep || _pepAlways ? 'Add & Send To Pep' : 'Add Video'),
          ),
          const SizedBox(height: 10),
        ]),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.video, required this.target, required this.cones, required this.hint, required this.onTap});

  final VideoPlayerController video;
  final Offset? target;
  final List<Offset> cones;
  final String hint;
  final void Function(TapUpDetails, Size) onTap;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(Tk.rCard),
        child: AspectRatio(
          aspectRatio: video.value.aspectRatio,
          child: LayoutBuilder(builder: (context, box) {
            final size = Size(box.maxWidth, box.maxHeight);
            Widget pin(Offset p, {String? label}) => Positioned(
                  left: p.dx * size.width - 13,
                  top: p.dy * size.height - 13,
                  child: Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: label == null ? Colors.transparent : context.accent.main,
                      border: Border.all(color: context.accent.main, width: 3),
                      
                    ),
                    child: label == null
                        ? null
                        : Text(label, style: TextStyle(color: context.accent.on, fontWeight: FontWeight.w600, fontSize: 11)),
                  ),
                );
            return GestureDetector(
              onTapUp: (d) => onTap(d, size),
              child: Stack(children: [
                Positioned.fill(child: VideoPlayer(video)),
                for (var i = 0; i < cones.length; i++) pin(cones[i], label: '${i + 1}'),
                if (target != null) pin(target!),
              ]),
            );
          }),
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        ValueListenableBuilder(
          valueListenable: video,
          builder: (_, v, __) => IconButton(
            onPressed: () => v.isPlaying ? video.pause() : video.play(),
            icon: TIcon(v.isPlaying ? 'slowmo' : 'play', size: 20, color: context.accent.main),
          ),
        ),
        Expanded(
          child: VideoProgressIndicator(
            video,
            allowScrubbing: true,
            colors: VideoProgressColors(playedColor: context.accent.main, bufferedColor: Tk.lineStrong, backgroundColor: Tk.field),
          ),
        ),
      ]),
      if (hint.isNotEmpty)
      Panel(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          TIcon('target', size: 20, color: context.accent.main),
          const SizedBox(width: 10),
          Expanded(child: Text(hint, style: const TextStyle(fontSize: 13.5, color: Tk.ink))),
        ]),
      ),
    ]);
  }
}
