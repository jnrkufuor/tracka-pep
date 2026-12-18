import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart' show GlassAppBar, BRoundButton;
import '../widgets/swipe_tabs.dart';
import '../widgets/clip_card.dart';
import '../widgets/ds.dart';
import 'home_screen.dart' show openUpload;

/// Your clips: every clip, newest first, as a grid you can filter by kind.
/// Only you can see them until you post one on Pitchside. No scores here:
/// open a clip for Pep's review.
class VideosScreen extends StatefulWidget {
  const VideosScreen({super.key});

  @override
  State<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends State<VideosScreen> {
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    Widget page(BuildContext context, String kind) {
      final shown = s.videos.where((v) => kind == 'all' || v.clipType == kind).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (shown.isEmpty)
          // Stage 7f: an empty state that says what this filter is for.
          switch (s.videos.isEmpty ? 'none' : kind) {
            'match' => EmptyState(icon: 'ball', title: 'Your matches', message: 'Film part of a match from the side. Pep shows one thing you did well and one to try.', actionLabel: 'Add a video', onAction: () => openUpload(context)),
            'training' => EmptyState(icon: 'cone', title: 'Your training', message: 'Film a training session or a drill on your own. It stays private until you share it.', actionLabel: 'Add a video', onAction: () => openUpload(context)),
            'drill' => EmptyState(icon: 'target', title: 'Your tests and drills', message: 'Do a Pep test and film it. Pep measures it, and your results show here and in Progress.', actionLabel: 'Add a video', onAction: () => openUpload(context)),
            'highlight' => EmptyState(icon: 'star', title: 'Your highlights', message: 'Your best moments live here. Add a video and mark it as a highlight.', actionLabel: 'Add a video', onAction: () => openUpload(context)),
            _ => EmptyState(icon: 'clip', title: 'No videos yet', message: 'Film a match, a drill or a challenge. Pep watches it and tells you what went well.', actionLabel: 'Add a video', onAction: () => openUpload(context)),
          }
        else
          ClipGrid(videos: shown),
        const SizedBox(height: 14),
        if (shown.isNotEmpty) const Text('Press and hold a video to rename, post or delete it.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Tk.faint)),
      ]);
    }

    return Scaffold(
      appBar: GlassAppBar(actions: [
        BRoundButton(icon: 'plus', label: 'Add a video', onTap: () => openUpload(context)),
      ]),
      body: RefreshIndicator(
        onRefresh: s.refresh,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 32), children: [
          Text('Your videos', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 18),
          // Stage 7g: swipeable tabs (widgets/swipe_tabs.dart).
          SwipeTabs<String>(
            scroll: true,
            tabs: const {'all': 'All', 'match': 'Matches', 'training': 'Training', 'drill': 'Tests and drills', 'highlight': 'Highlights'},
            page: page,
          ),
        ]),
      ),
    );
  }
}
