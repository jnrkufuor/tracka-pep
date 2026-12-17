import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../state/upload_queue.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import 'guardian_screens.dart';
import 'video_screen.dart';

/// Uploads (canvas: Failsafe › Uploads): every clip waiting, going or done,
/// with one clear action each. Clips stay on the phone until they finish,
/// so closing the app loses nothing (lib/state/upload_queue.dart).
class UploadsScreen extends StatelessWidget {
  const UploadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final items = s.queue.items.reversed.toList();
    return BPage(
      title: 'Uploads',
      children: [
        if (s.offline) const OfflineBanner(),
        if (items.isEmpty) const EmptyState(compact: true, icon: 'upload', title: 'Nothing uploading', message: "Videos you add wait here until they're up, even when you're offline."),
        for (final it in items) UploadRow(item: it),
        BGroup([
          BSettingRow(
            title: 'Upload on Wi-Fi only',
            sub: 'Saves your data',
            toggle: s.settings.uploadOnWifiOnly,
            onToggle: (v) async {
              await s.saveSettings({'uploadOnWifiOnly': v});
              await s.queue.pump(retryFailed: true);
            },
            divider: false,
          ),
        ]),
        const InfoNote('Videos stay on your phone until they finish uploading. Nothing is lost if you close the app.'),
      ],
    );
  }
}

class UploadRow extends StatelessWidget {
  const UploadRow({super.key, required this.item});

  final UploadItem item;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final a = context.accent;
    final it = item;
    final (sub, tag, colour) = switch (it.status) {
      UploadStatus.uploading when it.progress >= 0.99 => ('Sent. Saving it now…', 'Saving', a.main),
      UploadStatus.uploading => ('${(it.progress * 100).round()}% · ${(it.bytes * it.progress / 1e6).round()} of ${it.size}', 'Uploading', a.main),
      UploadStatus.waitingWifi => ('${it.size} · waiting for Wi-Fi', 'Waiting', Tk.stone),
      UploadStatus.waitingOnline => ("${it.size} · goes when you're back online", 'Waiting', Tk.stone),
      UploadStatus.waitingGuardian => ('${it.size} · goes once your guardian says yes', 'Waiting', Tk.stone),
      UploadStatus.failed => (it.error ?? "It stopped, and we don't know why.", 'Stopped', Tk.gold),
      UploadStatus.done => ('Uploaded', 'Done', a.main),
    };
    Widget? action = switch (it.status) {
      UploadStatus.waitingWifi => TextButton(onPressed: () => s.queue.useMobileData(it.id), child: const Text('Use mobile data instead')),
      // A stopped upload: one big obvious button, and a quiet way to give up.
      UploadStatus.failed when it.retryable => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 12),
          BCta('Try again', onTap: () => s.queue.retry(it.id)),
          TextButton(onPressed: () => s.queue.remove(it.id), child: const Text('Remove', style: TextStyle(color: Tk.muted))),
        ]),
      UploadStatus.failed => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 12),
          BCta('Remove', ghost: true, onTap: () => s.queue.remove(it.id)),
        ]),
      UploadStatus.waitingGuardian => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuardianScreen())),
          child: const Text('Your guardian'),
        ),
      UploadStatus.done when it.videoId != null => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoScreen(videoId: it.videoId!))),
          child: const Text('See it'),
        ),
      _ => null,
    };
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(it.title, style: TType.rowTitle.copyWith(fontSize: 15.5, color: Tk.ink))),
          Text(tag, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: colour)),
        ]),
        const SizedBox(height: 4),
        Text(sub, style: const TextStyle(fontSize: 13, color: Tk.muted)),
        if (it.status == UploadStatus.uploading) ...[
          const SizedBox(height: 10),
          ClipRRect(borderRadius: BorderRadius.circular(999), child: LinearProgressIndicator(value: it.progress, minHeight: 4)),
        ],
        if (action is Column) action else if (action != null) Align(alignment: Alignment.centerLeft, child: action),
      ]),
    );
  }
}

/// The small card on Home while clips are waiting or going.
class UploadsCard extends StatelessWidget {
  const UploadsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = s.queue;
    final active = q.active;
    if (active.isEmpty) return _PepStatusCard(state: s);
    final going = active.where((i) => i.status == UploadStatus.uploading).firstOrNull;
    final stopped = active.where((i) => i.status == UploadStatus.failed).length;
    final title = going != null
        ? 'Uploading ${going.title} · ${(going.progress * 100).round()}%'
        : stopped > 0
            ? '$stopped upload${stopped == 1 ? '' : 's'} stopped'
            : '${active.length} video${active.length == 1 ? '' : 's'} waiting to upload';
    final failed = active.where((i) => i.status == UploadStatus.failed).firstOrNull;
    // Canvas: sits under Pep's card on Home. A stopped upload says why and
    // has a big Try again right there.
    if (going == null && failed != null) return _StoppedCard(item: failed);
    return Panel(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const UploadsScreen())),
      child: Row(children: [
        const IconTile(icon: 'upload', size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(going != null && going.progress >= 0.99 ? 'Saving ${going.title}…' : title, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
            if (going != null) ...[
              const SizedBox(height: 8),
              ClipRRect(borderRadius: BorderRadius.circular(999), child: LinearProgressIndicator(value: going.progress, minHeight: 4)),
            ] else
              const Text('Tap to see them', style: TextStyle(fontSize: 13, color: Tk.muted)),
          ]),
        ),
      ]),
    );
  }
}


/// Home's card for a stopped upload: what stopped, and one button on the right.
class _StoppedCard extends StatelessWidget {
  const _StoppedCard({required this.item});

  final UploadItem item;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final a = context.accent;
    final it = item;
    final canRetry = it.retryable;
    return Panel(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const UploadsScreen())),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(children: [
        const IconTile(icon: 'upload', color: Tk.gold, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${it.title} stopped', style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
            Text(canRetry ? "It's still on your phone" : 'Tap to see why', style: bNote),
          ]),
        ),
        const SizedBox(width: 8),
        Pressable(
          onTap: canRetry ? () => s.queue.retry(it.id) : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const UploadsScreen())),
          semanticLabel: canRetry ? 'Try again' : 'View video',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(color: a.main, borderRadius: BorderRadius.circular(999)),
            child: Text(canRetry ? 'Try again' : 'View', style: TextStyle(fontFamily: TType.display, fontSize: 14, fontWeight: FontWeight.w600, color: a.on)),
          ),
        ),
      ]),
    );
  }
}


/// After the upload: Pep watching (with how long), then "ready" with a
/// button to the clip. It changes by itself (AppState polls while Pep works).
class _PepStatusCard extends StatelessWidget {
  const _PepStatusCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final a = context.accent;
    final watching = s.videos.where((v) => v.processing).firstOrNull;
    final ready = s.doneToShow;
    if (watching == null && ready == null) return const SizedBox.shrink();
    // Tapping opens the clip; the card stays until you swipe it away.
    void open(String id) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VideoScreen(videoId: id)));

    if (watching != null) {
      final mins = DateTime.now().difference(watching.createdAt).inMinutes;
      final waiting = watching.status == 'QUEUED';
      return Panel(
        onTap: () => open(watching.id),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const PepFace(PepMood.watching, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(waiting ? 'Pep will watch ${watching.displayTitle} next' : 'Pep is watching ${watching.displayTitle}',
                    style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                Text(mins < 1 ? 'Just started' : 'For $mins min. Usually a few minutes.', style: bNote),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          // An indeterminate bar: Pep doesn't report a percentage.
          ClipRRect(borderRadius: BorderRadius.circular(999), child: const LinearProgressIndicator(minHeight: 4, color: Tk.pep, backgroundColor: Tk.line)),
        ]),
      );
    }
    final failed = ready!.status == 'FAILED';
    // Swipe it right to clear it from Home.
    return Dismissible(
      key: ValueKey('done-${ready.id}'),
      direction: DismissDirection.startToEnd,
      onDismissed: (_) => s.dismissDone(ready.id),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 24),
        decoration: BoxDecoration(color: Tk.goldTile, borderRadius: BorderRadius.circular(Tk.rCard)),
        child: const TIcon('trash', size: 20, color: Tk.gold),
      ),
      child: Panel(
      onTap: () => open(ready.id),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(children: [
        PepFace(failed ? PepMood.sorry : PepMood.happy, size: 30),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(failed ? "Pep couldn't read ${ready.displayTitle}" : "Pep's read is ready", style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
            Text(failed ? (ready.error ?? 'Tap to see why') : ready.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: bNote),
          ]),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: failed ? Tk.pill : a.main, borderRadius: BorderRadius.circular(999)),
          child: Text(failed ? 'View' : 'See it', style: TextStyle(fontFamily: TType.display, fontSize: 14, fontWeight: FontWeight.w600, color: failed ? Tk.ink : a.on)),
        ),
      ]),
      ),
    );
  }
}
