import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import 'board.dart';
import 'ds.dart';

/// The icon for a skill's group (Reading the game, Body, Attitude, the ball).
String areaIcon(String group) => switch (group.toLowerCase()) {
      'reading the game' => 'vision',
      'body' => 'pace',
      'attitude' => 'heart',
      _ => 'ball',
    };

/// Focus: the player chooses what Pep's sessions work on (owner, Stage 7h:
/// "a player should be able to change the active skill being worked on").
///
/// Up to [FocusState.max] skills (two for now; the flow will grow with
/// feedback). Only skills Pep has drills for are offered, so a choice always
/// turns into real sessions. "Let Pep choose" hands it back: his pick is the
/// latest review's advice, then the skills that matter for your position.
///
/// Concept: THE PLAYER IS IN CHARGE, PEP SUGGESTS. The server stores the
/// choice (PUT /v1/focus) and the plan, sessions and tests all read the same
/// focus, so changing it here changes them all at once
/// ([AppState.scheduleEdited]). Handbook chapter 09, exercise 79.
///
/// Returns true when the focus changed.
Future<bool> pickFocus(BuildContext context) async {
  final s = context.read<AppState>();
  FocusState f;
  try {
    f = await s.api.focus();
  } catch (_) {
    if (context.mounted) showToast(context, "Couldn't load your skills", detail: 'Check your connection and try again.', ok: false);
    return false;
  }
  if (!context.mounted) return false;
  final now = [for (final x in f.focus) x.id];
  final picked = await showEditSheet<List<String>>(
    context,
    title: 'Focus',
    sub: f.max == 1 ? 'Choose the skill Pep builds your sessions around.' : 'Choose up to ${f.max} skills. Pep builds your sessions around them.',
    child: _FocusChoices(state: f, start: f.chosen ? now : const []),
  );
  if (picked == null || !context.mounted) return false;
  final same = f.chosen ? (picked.length == now.length && picked.every(now.contains)) : picked.isEmpty;
  if (same) return false;
  try {
    await s.api.setFocus(picked);
  } catch (_) {
    if (context.mounted) showToast(context, "Couldn't change your focus", detail: 'Nothing changed. Try again.', ok: false);
    return false;
  }
  await s.scheduleEdited();
  if (context.mounted) {
    showToast(context, picked.isEmpty ? 'Pep chooses your focus again' : 'Focus changed', detail: 'Your sessions follow it from today.');
  }
  return true;
}

class _FocusChoices extends StatefulWidget {
  const _FocusChoices({required this.state, required this.start});

  final FocusState state;
  final List<String> start;

  @override
  State<_FocusChoices> createState() => _FocusChoicesState();
}

class _FocusChoicesState extends State<_FocusChoices> {
  late final List<String> picked = [...widget.start];

  void _toggle(String id) {
    setState(() {
      if (picked.contains(id)) {
        picked.remove(id);
      } else {
        // Full: the newest choice replaces the oldest, so a tap always does
        // something (no dead, greyed-out rows).
        if (picked.length >= widget.state.max) picked.removeAt(0);
        picked.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final groups = <String, List<({String id, String name, String group})>>{};
    for (final c in widget.state.choices) {
      groups.putIfAbsent(c.group, () => []).add(c);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final g in groups.entries) ...[
        BLab(g.key, list: true),
        for (final c in g.value)
          Pressable(
            onTap: () => _toggle(c.id),
            semanticLabel: '${c.name}${picked.contains(c.id) ? ', chosen' : ''}',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                IconTile(icon: areaIcon(c.group), size: 36),
                const SizedBox(width: 12),
                Expanded(child: Text(c.name, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink))),
                AnimatedSwitcher(
                  duration: Motion.of(context, Motion.select),
                  child: picked.contains(c.id)
                      ? Container(
                          key: const ValueKey(true),
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: a.main, shape: BoxShape.circle),
                          child: TIcon('check', size: 12, color: a.on, solid: true),
                        )
                      : Container(
                          key: const ValueKey(false),
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFF4A4A4A), width: 2)),
                        ),
                ),
              ]),
            ),
          ),
      ],
      const SizedBox(height: 20),
      BCta(picked.isEmpty ? 'Let Pep choose' : 'Save focus', onTap: () => Navigator.of(context).pop([...picked])),
      if (picked.isNotEmpty)
        TextButton(onPressed: () => Navigator.of(context).pop(<String>[]), child: const Text('Let Pep choose instead')),
    ]);
  }
}
