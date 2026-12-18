import 'dart:convert';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../api/models.dart';
import '../config.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/ds.dart';
import '../widgets/pep.dart';
import 'card_screens.dart' show CardLook, PrivacyScreen, WarmMesh;
import 'guardian_screens.dart';
import 'home_screen.dart' show CustomiseHomeScreen;
import 'notifications_screen.dart' show NotificationSettingsScreen;
import 'profile_screen.dart' show EditProfileScreen, MainColourPicker;

/// Opens Settings as a sheet over Me (canvas: Settings: grabber, round close
/// button, big title). Swipe down or tap the close button to go back.
Future<void> showSettingsSheet(BuildContext context) => showSheet<void>(
      context,
      barrier: Colors.black,
      // Settings is a tall sheet on the plain background, rounded at the top.
      builder: (_) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Tk.rSheet)),
        child: ColoredBox(color: Tk.bg, child: SizedBox(height: MediaQuery.sizeOf(context).height * .94, child: const SettingsScreen())),
      ),
    );

/// Settings (canvas: Settings and its sections). Every switch saves as you go.
///
///   Your app          Customise (colours, Home), Notifications, Accessibility,
///                     How Pep talks to you
///   Privacy and data  Privacy and safety, Your guardian, Your data
///   Help and legal    Help, report a problem, terms, privacy, licences
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const version = AppConfig.version;

  void _go(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final me = s.me;
    final st = s.settings;
    final p = me?.profile;
    final a = context.accent;
    final minor = p?.age != null && p!.age! < 18;
    final initials = (p?.displayName ?? '?').split(' ').where((w) => w.isNotEmpty).map((w) => w[0]).take(2).join().toUpperCase();
    // Canvas "Settings": a page; you first, then rows that say what's set
    // now on the right, with a chevron to open them.
    Widget group(List<BRow> rows) => Panel(flat: true, 
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(children: [
            for (final (i, r) in rows.indexed)
              BRow(
                icon: r.icon,
                title: r.title,
                value: r.value,
                leading: r.leading,
                onTap: r.onTap,
                trailing: r.trailing,
                chevron: true,
                divider: i < rows.length - 1,
              ),
          ]),
        );
    // Round 5: quiet pills, an outline and no fill, so they label without
    // shouting. [bg] is only used for "Waiting for your guardian".
    Widget pill(String t, Color fg, Color bg) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999), border: bg == Colors.transparent ? Border.all(color: const Color(0xFF2A2A2A)) : null),
          child: Text(t, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg)),
        );
    final quiet = me?.settings.quietHours ?? true;
    return BPage(
      title: 'Settings',
      children: [
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          onTap: () => _go(context, const EditProfileScreen()),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p?.photoUrl != null ? Tk.field : a.main),
              // Your photo when you have one, else your initials.
              child: p?.photoUrl != null
                  ? Image.network(p!.photoUrl!, width: 52, height: 52, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Text(initials, style: TextStyle(fontFamily: TType.display, fontSize: 18, fontWeight: FontWeight.w600, color: a.on)))
                  : Text(initials, style: TextStyle(fontFamily: TType.display, fontSize: 18, fontWeight: FontWeight.w600, color: a.on)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // A gold shield by the name once a guardian has approved.
                Row(children: [
                  Flexible(child: Text(p?.displayName ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 17, color: Tk.ink))),
                  if (minor && me?.guardianStatus == 'approved') ...[
                    const SizedBox(width: 6),
                    Semantics(label: 'Guardian approved', child: const TIcon('shield', size: 17, color: Tk.gold)),
                  ],
                ]),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  pill('Player', Tk.inkSoft, Colors.transparent),
                  if (minor)
                    me?.guardianStatus == 'approved'
                        ? pill('Guardian Approved', Tk.inkSoft, Colors.transparent)
                        : pill('Waiting for your guardian', Tk.gold, Tk.goldTile),
                ]),
              ]),
            ),
            const TIcon('chevron', size: 12, color: Tk.faint),
          ]),
        ),
        const BLab('Your app', list: true),
        group([
          // Round 11: one Customise row holds how the app looks: both colours
          // and the Home screen (owner: "a parent that branches to that").
          BRow(icon: 'spot', title: 'Customise', value: 'Colours, Home', leading: const BColourWheel(), onTap: () => _go(context, const CustomiseScreen())),
          BRow(icon: 'bell', title: 'Notifications', value: quiet ? 'Quiet 9 pm' : 'On', onTap: () => _go(context, const NotificationSettingsScreen())),
          BRow(icon: 'text', title: 'Accessibility', value: 'Text ${st.textSize.toUpperCase()}', onTap: () => _go(context, const AccessibilityScreen())),
          BRow(icon: 'pep', title: 'How Pep talks to you', value: st.pepVoice == 'street' ? 'Street talk' : 'Plain words', onTap: () => _go(context, const VoiceScreen())),
        ]),
        const BLab('Privacy and data', list: true),
        group([
          BRow(icon: 'shield', title: 'Privacy and safety', value: st.shareWithScouts ? 'Scouts can see' : 'Link only', onTap: () => _go(context, const PrivacyScreen())),
          if (minor)
            BRow(
              icon: 'users',
              title: 'Your guardian',
              value: me?.guardianStatus == 'approved' ? 'Approved' : 'Waiting',
              onTap: () => _go(context, const GuardianScreen()),
            ),
          BRow(icon: 'download', title: 'Your data', value: '${s.videos.length} video${s.videos.length == 1 ? '' : 's'}', onTap: () => _go(context, const DataScreen())),
        ]),
        const BLab('Help', list: true),
        group([
          BRow(icon: 'help', title: 'Help and legal', onTap: () => _go(context, const HelpScreen())),
        ]),
        BCta('Sign out', ghost: true, icon: 'signout', onTap: () async {
          if (!await confirmSheet(context, title: 'Sign out?', text: 'Your videos and progress stay saved. Log in again any time.', action: 'Sign out', keep: 'Stay signed in')) return;
          if (context.mounted) Navigator.of(context).maybePop();
          await s.logOut();
        }),
        const Center(child: Text('Tracka $version', style: TextStyle(fontSize: 12, color: Tk.faint))),
      ],
    );
  }
}

/// Settings › Accessibility.
/// Settings › Customise (round 11): how Tracka looks for you. The app's
/// colour and the card's colour sit together, each opening its own sheet;
/// the Home screen is below. Two colours, not one, because the card is the
/// part other people see: a player may want a calm app and a loud card.
class CustomiseScreen extends StatelessWidget {
  const CustomiseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>().settings;
    final app = MainColour.fromName(st.mainColour);
    return BPage(
      title: 'Customise',
      sub: 'How Tracka looks for you.',
      children: [
        const BLab('Colours', list: true),
        BGroup([
          BRow(
            icon: 'spot',
            title: 'App colour',
            value: app.label,
            chevron: true,
            leading: Container(width: 38, height: 38, decoration: BoxDecoration(shape: BoxShape.circle, color: app.main)),
            onTap: () => showEditSheet<void>(context, title: 'App colour', child: const MainColourPicker()),
          ),
          BRow(
            icon: 'you',
            title: 'Card colour',
            value: st.cardColour == 'app' ? 'Same as app' : CardLook.label(st.cardColour),
            chevron: true,
            divider: false,
            // Owner (Stage 7g round 2): just the colour, as a circle of the
            // card's mesh, like the app colour's circle. No card on a circle.
            tileColor: Colors.transparent,
            leading: _CardSwatch(look: st.cardLook, width: 38, height: 38, radius: 19),
            onTap: () => showEditSheet<void>(context, title: 'Card colour', child: const CardColourPicker()),
          ),
        ]),
        const BLab('Home', list: true),
        BGroup([
          BRow(
            icon: 'home',
            title: 'Home screen',
            value: 'Your cards',
            chevron: true,
            divider: false,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CustomiseHomeScreen())),
          ),
        ]),
      ],
    );
  }
}

/// A small still of the card's mesh, for the picker and the Customise row.
class _CardSwatch extends StatelessWidget {
  const _CardSwatch({required this.look, this.width = 76, this.height = 92, this.radius = 14});

  final String look;
  final double width, height, radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        // Still, not drifting: seven moving cards in one sheet is too busy.
        child: SizedBox(width: width, height: height, child: MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: WarmMesh(look: look))),
      );
}

/// Settings › Customise › Card colour (round 11): warm (the original), the
/// same as your app colour, or any of the five colours. Tap one and the card
/// changes at once (like the app colour); people with your card's link see
/// the same colour.
class CardColourPicker extends StatelessWidget {
  const CardColourPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final current = s.settings.cardColour;
    final options = <(String, String, String)>[
      ('warm', 'Warm', 'warm'),
      ('app', 'Same as app', s.settings.mainColour),
      for (final c in MainColour.values) (c.name, c.label, c.name),
    ];
    Future<void> pick(String name) async {
      try {
        await s.saveSettings({'cardColour': name});
      } catch (_) {
        if (context.mounted) {
          showToast(context, "Couldn't save that", detail: 'Check your connection and try again.', aboveTabs: false, ok: false);
        }
      }
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Your player card, front and back. People you share it with see this colour too.', style: TextStyle(fontSize: 14, color: Tk.muted, height: 1.45)),
      const SizedBox(height: 18),
      Wrap(spacing: 12, runSpacing: 14, children: [
        for (final (name, label, look) in options)
          Semantics(
            button: true,
            selected: name == current,
            label: label,
            excludeSemantics: true,
            child: Pressable(
              onTap: () => pick(name),
              child: SizedBox(
                width: 76,
                child: Column(children: [
                  AnimatedContainer(
                    duration: Motion.of(context, Motion.select),
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: name == current ? Tk.ink : Colors.transparent, width: 2),
                    ),
                    // A circle of the mesh, like the app colour's circles.
                    child: _CardSwatch(look: look, width: 60, height: 60, radius: 30),
                  ),
                  const SizedBox(height: 6),
                  Text(label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(fontSize: 11.5, color: name == current ? Tk.ink : Tk.muted, fontWeight: name == current ? FontWeight.w600 : FontWeight.w500)),
                ]),
              ),
            ),
          ),
      ]),
    ]);
  }
}

class AccessibilityScreen extends StatelessWidget {
  const AccessibilityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final st = s.settings;
    return BPage(
      title: 'Accessibility',
      children: [
        const BLab('Text size', list: true),
        BSeg<String>(options: const {'s': 'S', 'm': 'M', 'l': 'L', 'xl': 'XL'}, value: st.textSize, onChanged: (v) => s.saveSettings({'textSize': v})),
        const Panel(child: Text('Look over your shoulder before the ball comes.', style: TextStyle(fontSize: 15, color: Tk.ink))),
        BGroup([
          BSettingRow(
            title: 'Less motion',
            sub: 'Turn off moving Pep and fades',
            toggle: st.reduceMotion,
            onToggle: (v) => s.saveSettings({'reduceMotion': v}),
          ),
          BSettingRow(
            title: 'Vibrate on tap',
            sub: 'A small buzz when you tap or pick something',
            toggle: st.haptics,
            onToggle: (v) {
              s.saveSettings({'haptics': v});
              // Feel it once when you turn it on.
              if (v) HapticFeedback.selectionClick();
            },
          ),
          BSettingRow(
            title: 'Higher contrast',
            sub: 'Brighter text on dark',
            toggle: st.highContrast,
            onToggle: (v) => s.saveSettings({'highContrast': v}),
            divider: false,
          ),
        ]),
        const Text("Text size adds to your phone's own setting.", style: bNote),
      ],
    );
  }
}

/// Settings › How Pep talks to you.
class VoiceScreen extends StatelessWidget {
  const VoiceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final st = s.settings;
    return BPage(
      title: 'How Pep talks to you',
      children: [
        const BLab('Voice', list: true),
        BSeg<String>(options: const {'street': 'Street talk', 'coach': 'Coach talk'}, value: st.pepVoice, onChanged: (v) => s.saveSettings({'pepVoice': v})),
        BPepNote(
          mood: PepMood.listening,
          text: st.pepVoice == 'street' ? '"Charlie, you dey check your shoulder well!"' : '"Good scanning before you received the ball."',
        ),
        BGroup([
          const BSettingRow(title: 'Language', value: 'English'),
          BSettingRow(
            title: 'Units',
            value: st.units == 'mph' ? 'Miles per hour' : 'Metres, km/h',
            onTap: () => s.saveSettings({'units': st.units == 'mph' ? 'kmh' : 'mph'}),
          ),
          const BSettingRow(title: 'Plain football words', sub: 'No short-hand or slang', always: true),
          BSettingRow(
            title: "Pep's AI notes",
            sub: 'Pep watches each video and writes tips. Off: notes come from your numbers only.',
            toggle: st.coachNotes,
            onToggle: (v) => s.saveSettings({'coachNotes': v}),
            divider: false,
          ),
        ]),
      ],
    );
  }
}

/// Settings › Your data: Wi-Fi only, download everything, delete clips or the account.
class DataScreen extends StatelessWidget {
  const DataScreen({super.key});

  Future<void> _download(BuildContext context) async {
    final s = context.read<AppState>();
    try {
      final json = await s.api.exportMe();
      await Share.shareXFiles(
        [XFile.fromData(utf8.encode(json), name: 'tracka-my-data.json', mimeType: 'application/json')],
        subject: 'My Tracka data',
      );
    } catch (e) {
      if (context.mounted) showToast(context, "Couldn't get your data", detail: '$e', ok: false, aboveTabs: false);
    }
  }

  Future<void> _deleteClips(BuildContext context) async {
    final s = context.read<AppState>();
    final picked = <String>{};
    await showEditSheet<void>(
      context,
      title: 'Delete videos',
      child: StatefulBuilder(
        builder: (ctx, setSheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text("Pick the videos to delete. They're gone for good, with Pep's notes on them.", style: TextStyle(color: Tk.inkSoft)),
          for (final v in s.videos)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: picked.contains(v.id),
              title: Text(v.displayTitle),
              onChanged: (x) => setSheet(() => x == true ? picked.add(v.id) : picked.remove(v.id)),
            ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: picked.isEmpty
                ? null
                : () async {
                    for (final id in picked) {
                      await s.deleteVideo(id);
                    }
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    if (context.mounted) showToast(context, 'Deleted ${picked.length} video${picked.length == 1 ? '' : 's'}', aboveTabs: false);
                  },
            child: Text(picked.isEmpty ? 'Pick videos' : 'Delete ${picked.length}'),
          ),
        ]),
      ),
    );
  }

  /// Delete the account. Under 18 with a guardian who approved it, the guardian
  /// has to agree (they get a text and a page); otherwise it's the player's choice.
  Future<void> _deleteAccount(BuildContext context) async {
    final s = context.read<AppState>();
    final me = s.me;
    final minor = me?.profile.age != null && me!.profile.age! < 18;
    if (minor && me.guardianStatus == 'approved') return _askGuardianToDelete(context);
    // Checked twice, on a full screen (Stage 7b).
    final ok = await confirmTwice(
      context,
      eyebrow: 'Delete account',
      title: 'Delete your account?',
      danger: true,
      body: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text("Your profile, every video and all of Pep's notes are deleted for good. Posts on Pitchside and your share link stop working.",
            style: TextStyle(fontSize: 15, height: 1.5, color: Tk.inkSoft)),
        SizedBox(height: 14),
        InfoNote('Want a copy first? Settings › Your data lets you download everything.'),
      ]),
      tick: "I understand this can't be undone",
      action: 'Delete everything',
      lastTitle: 'Last check',
      lastText: 'Delete your Tracka account and everything in it now?',
      keep: 'Keep my account',
    );
    if (ok == true) {
      try {
        await s.deleteAccount();
      } catch (e) {
        if (context.mounted) showToast(context, "Couldn't delete it", detail: '$e', ok: false, aboveTabs: false);
      }
    }
  }

  Future<void> _askGuardianToDelete(BuildContext context) async {
    final s = context.read<AppState>();
    GuardianState? g;
    try {
      g = await s.api.guardian();
    } catch (_) {}
    if (!context.mounted) return;
    final waiting = g?.pendingKinds.contains('delete') ?? false;
    final who = g?.who ?? 'your guardian';
    await showEditSheet<void>(
      context,
      title: waiting ? 'Waiting for $who' : 'Ask $who first',
      child: Builder(
        builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            waiting
                ? "We've asked $who to agree to deleting your account. Once they say yes, everything is deleted for good. "
                    'Until then nothing changes.'
                : "Your guardian approved your account, so they need to agree before it's deleted. We'll text them. "
                    "Once they say yes, your profile, videos and training are deleted for good.",
            style: const TextStyle(fontSize: 14.5, height: 1.45, color: Tk.inkSoft),
          ),
          const SizedBox(height: 16),
          if (waiting)
            OutlinedButton(
              onPressed: () async {
                await s.api.cancelDeleteRequest();
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) showToast(context, 'Request taken back', detail: 'Your account stays.', aboveTabs: false);
              },
              child: const Text("I've changed my mind"),
            )
          else
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Tk.gold, side: const BorderSide(color: Tk.gold)),
              onPressed: () async {
                try {
                  await s.api.askGuardian('delete');
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (context.mounted) showToast(context, 'We asked $who', detail: "We'll let you know when they answer.", aboveTabs: false);
                } catch (e) {
                  if (ctx.mounted) showToast(ctx, "Couldn't send it", detail: '$e', ok: false, aboveTabs: false);
                }
              },
              child: Text('Ask $who to delete it'),
            ),
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Keep my account')),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final minor = s.me?.profile.age != null && s.me!.profile.age! < 18;
    return BPage(
      eyebrow: 'Settings',
      title: 'Your data',
      children: [
        // Canvas "Your data": how much you have, big, then what you can do with it.
        Panel(
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text('${s.videos.length}', style: TType.stat.copyWith(fontSize: 40, color: Tk.ink)),
            const SizedBox(width: 8),
            Text(s.videos.length == 1 ? 'clip' : 'clips', style: const TextStyle(fontSize: 15, color: Tk.muted)),
          ]),
        ),
        Panel(flat: true, 
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(children: [
            BRow(icon: 'download', title: 'Download your data', value: 'One file', chevron: true, onTap: () => _download(context)),
            BRow(icon: 'trash', title: 'Delete videos', value: 'Choose', chevron: true, divider: false, onTap: () => _deleteClips(context)),
          ]),
        ),
        BGroup([
          BSettingRow(
            title: 'Upload on Wi-Fi only',
            sub: 'Videos wait on your phone until Wi-Fi',
            toggle: s.settings.uploadOnWifiOnly,
            onToggle: (v) => s.saveSettings({'uploadOnWifiOnly': v}),
            divider: false,
          ),
        ]),
        // Attention is gold (colour jobs).
        Pressable(
          onTap: () => _deleteAccount(context),
          semanticLabel: 'Delete account',
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Tk.goldTile, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0x38FFC21A))),
            child: Row(children: [
              const TIcon('trash', size: 18, color: Tk.gold),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Delete account', style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.gold)),
                  const SizedBox(height: 2),
                  Text(minor ? "Your guardian has to agree. You can't undo this." : "You can't undo this.", style: const TextStyle(fontSize: 12.5, color: Tk.goldInk)),
                ]),
              ),
            ]),
          ),
        ),
        const InfoNote('Tracka never sells your data. Only your region is ever shown to others.'),
      ],
    );
  }
}

/// Settings › Help and legal.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  Future<void> _report(BuildContext context) async {
    final s = context.read<AppState>();
    var text = '';
    var kind = 'problem';
    await showEditSheet<void>(
      context,
      title: 'Report a problem',
      child: StatefulBuilder(
        builder: (ctx, setSheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SingleChips<String>(
            options: const {'problem': 'Something broke', 'safety': 'Someone is unsafe', 'idea': 'An idea'},
            value: kind,
            onChanged: (v) => setSheet(() => kind = v),
            scroll: false,
          ),
          const SizedBox(height: 12),
          TextField(maxLines: 5, maxLength: 2000, decoration: const InputDecoration(hintText: 'What happened?'), onChanged: (v) => setSheet(() => text = v)),
          if (kind == 'safety') const SafetyNote('If someone is in danger right now, tell an adult you trust or call 112.'),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: text.trim().length < 3
                ? null
                : () async {
                    try {
                      await s.api.feedback(text.trim(), kind: kind, appVersion: SettingsScreen.version);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (context.mounted) showToast(context, 'Thanks for telling us', detail: 'We read every report.', aboveTabs: false);
                    } catch (e) {
                      if (ctx.mounted) showToast(ctx, "Couldn't send it", detail: '$e', ok: false, aboveTabs: false);
                    }
                  },
            child: const Text('Send'),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => BPage(
        title: 'Help and legal',
        children: [
          BGroup([
            BSettingRow(
              title: 'Show me around',
              sub: "Pep's tour of Home, again",
              onTap: () {
                context.read<AppState>().startTour();
                Navigator.of(context).popUntil((r) => r.isFirst);
              },
            ),
            BSettingRow(title: 'Report a problem', sub: 'Something broke, someone is unsafe, or an idea', onTap: () => _report(context)),
            BSettingRow(title: 'Keeping young players safe', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _Legal('Keeping young players safe')))),
            BSettingRow(title: 'Terms', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _Legal('Terms of use')))),
            BSettingRow(title: 'Privacy policy', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const _Legal('Privacy policy')))),
            BSettingRow(
              title: 'Open-source licences',
              onTap: () => showLicensePage(context: context, applicationName: 'Tracka', applicationVersion: SettingsScreen.version),
              divider: false,
            ),
          ]),
          const InfoNote(InfoNote.pep),
        ],
      );
}

class _Legal extends StatelessWidget {
  const _Legal(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
          Align(alignment: Alignment.centerLeft, child: BRoundButton(icon: 'back', label: 'Back', onTap: () => Navigator.of(context).maybePop())),
          const SizedBox(height: 14),
          Text(title, style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 14),
          const Text(
            'The full text is being reviewed by a lawyer and will be here before launch. In short: Tracka never sells '
            "personal data, under-18s need a guardian's approval, only your region is ever shown to others, and you can "
            'download or delete your data at any time in Settings › Your data.',
            style: TextStyle(fontSize: 15, height: 1.5, color: Tk.inkSoft),
          ),
        ])),
      );
}
