import 'package:material_ui/material_ui.dart';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../api/models.dart';
import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart';
import '../widgets/ds.dart';
import 'guardian_screens.dart';

/// Your player card and who can see it (canvas: Share your card, What others
/// see, Who can see your profile). Private by default; a link you can turn
/// off or replace. Under 18, sharing needs your guardian's yes. What the card
/// may show is decided on the server (pep/players/card.py), never here.

Band? _band(String label) {
  for (final b in Band.values) {
    if (b.label == label) return b;
  }
  return null;
}

/// The card itself. [full] adds skills and clips (What others see).
class PlayerCardView extends StatelessWidget {
  const PlayerCardView({super.key, required this.card, this.full = false});

  final PlayerCard card;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final c = card;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: a.tile, borderRadius: BorderRadius.circular(18)),
              child: Text(c.shirtNumber?.toString() ?? c.initials,
                  style: TextStyle(fontFamily: TType.display, fontSize: 28, fontWeight: FontWeight.w600, color: a.main)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text([c.shirtName, if (c.shirtNumber != null) '${c.shirtNumber}'].join(' · '),
                    style: const TextStyle(fontFamily: TType.display, fontSize: 18, fontWeight: FontWeight.w600, color: Tk.ink)),
                if (c.positionName != null) Text(c.positionName!, style: const TextStyle(fontSize: 14, color: Tk.inkSoft)),
                if (c.line.isNotEmpty) Text(c.line, style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
              ]),
            ),
          ]),
          if (c.style != null || c.pepSees.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (c.style != null) _Tag('Your style · ${c.style}', color: Tk.stone),
              for (final p in c.pepSees) _Tag(p, color: Tk.pep),
            ]),
          ],
          if (c.bests.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(children: [
              for (final b in c.bests.take(3))
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${b.value}${b.unit.isEmpty ? '' : ' ${b.unit}'}',
                        style: const TextStyle(fontFamily: TType.display, fontSize: 20, fontWeight: FontWeight.w600, color: Tk.ink)),
                    Text(b.label, style: const TextStyle(fontSize: 12, color: Tk.muted)),
                  ]),
                ),
            ]),
          ],
          const SizedBox(height: 12),
          const Text('Measured by Pep', style: TextStyle(fontSize: 11.5, color: Tk.faint)),
        ]),
      ),
      if (full && c.skills.isNotEmpty) ...[
        const SizedBox(height: 18),
        const SectionLabel('What scouts look for'),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            for (final s in c.skills)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Tk.ink)),
                      if (s.average != null) Text('Average: ${s.average}', style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
                    ]),
                  ),
                  if (_band(s.band) != null) BandPill(_band(s.band)!),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Text('Compared with ${c.comparedWith}. Only skills Pep has measured are shown.',
            style: const TextStyle(fontSize: 12, color: Tk.faint)),
      ],
      if (full && c.clips.isNotEmpty) ...[
        const SizedBox(height: 18),
        const SectionLabel('Portfolio'),
        for (final v in c.clips)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                const TIcon('play', size: 18, color: Tk.faint),
                const SizedBox(width: 12),
                Expanded(child: Text(v.title.isEmpty ? 'Clip' : v.title, style: const TextStyle(fontSize: 14.5, color: Tk.ink))),
                Text(v.date, style: const TextStyle(fontSize: 12, color: Tk.muted)),
              ]),
            ),
          ),
      ],
      if (full && c.under18) ...[
        const SizedBox(height: 12),
        const InfoNote('Under 18. Contact goes through your guardian. No direct messages. Region only, never a home address.'),
      ],
    ]);
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: TextStyle(fontSize: 12.5, color: color, fontWeight: FontWeight.w600)),
      );
}

/// Me › Share your card.
class ShareCardScreen extends StatefulWidget {
  const ShareCardScreen({super.key});

  @override
  State<ShareCardScreen> createState() => _ShareCardScreenState();
}

class _ShareCardScreenState extends State<ShareCardScreen> {
  CardState? c;
  bool failed = false;
  final _cardKey = GlobalKey();

  /// Save image: draws the card (as shown above) into a PNG and opens the share sheet,
  /// so it can go on WhatsApp Status. The picture shows only what the card shows.
  Future<void> _saveImage(CardState v) async {
    try {
      final boundary = _cardKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (png == null) throw StateError('no image');
      await Share.shareXFiles(
        [XFile.fromData(png.buffer.asUint8List(), name: 'tracka-card.png', mimeType: 'image/png')],
        text: v.linkOn && v.url != null ? 'My Tracka player card: ${v.url}' : 'My Tracka player card',
      );
    } catch (e) {
      if (mounted) showToast(context, "Couldn't make the image", detail: '$e', ok: false, aboveTabs: false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await context.read<AppState>().api.card();
      if (mounted) setState(() => c = v);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _do(Future<CardState> Function() f, {String? done}) async {
    try {
      final v = await f();
      if (!mounted) return;
      setState(() => c = v);
      if (done != null) showToast(context, done, aboveTabs: false);
    } catch (e) {
      if (mounted) showToast(context, "Couldn't save that", detail: '$e', ok: false, aboveTabs: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final v = c;
    if (failed) return Scaffold(appBar: AppBar(), body: StateView.error(onRetry: _load));
    if (v == null) {
      return Scaffold(appBar: AppBar(), body: ListView(padding: const EdgeInsets.all(20), children: const [Skeleton(height: 180)]));
    }
    final minor = s.me?.profile.age != null && s.me!.profile.age! < 18;
    return Scaffold(
      body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
        Align(alignment: Alignment.centerLeft, child: BRoundButton(icon: 'back', label: 'Back', onTap: () => Navigator.of(context).maybePop())),
        const SizedBox(height: 14),
        Text('Share your card', style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 6),
        const Text('Send it to a coach, a scout or your friends.', style: TextStyle(fontSize: 13, color: Tk.muted)),
        const SizedBox(height: 18),
        RepaintBoundary(
          key: _cardKey,
          child: ColoredBox(
            color: Tk.bg,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Builder(builder: (_) {
                  final full = (s.me?.profile.displayName ?? '').trim().isNotEmpty ? s.me!.profile.displayName : v.card.shirtName;
                  final names = full.split(RegExp(r'[ .]+')).where((x) => x.isNotEmpty).toList();
                  String cap(String x) => x.isEmpty ? x : '${x[0].toUpperCase()}${x.substring(1).toLowerCase()}';
                  return PlayerCardHero(
                    number: v.card.shirtNumber,
                    first: names.length > 1 ? cap(names.first) : null,
                    last: cap(names.isEmpty ? v.card.shirtName : names.last),
                    position: v.card.positions.isEmpty ? null : v.card.positions.first,
                    line: [if (v.card.level != null) v.card.level!, if (v.card.region != null) v.card.region!].join(', '),
                    photo: s.me?.profile.photoUrl,
                  );
                }),
                const SizedBox(height: 6),
                const Text('tracka.app', textAlign: TextAlign.right, style: TextStyle(fontSize: 11, color: Tk.faint)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (!v.canShare) ...[
          Panel(
            color: Tk.goldTile,
            border: const Color(0x38FFC21A),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Ask your guardian first', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: Tk.ink)),
              const SizedBox(height: 4),
              const Text("Sharing your card needs a yes from your guardian. We'll text them, and let you know when they answer.",
                  style: TextStyle(fontSize: 13.5, color: Tk.goldInk)),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () async {
                  if (s.me?.needsGuardian ?? false) {
                    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuardianScreen()));
                  } else {
                    await showAskGuardian(context, 'share_card');
                  }
                },
                child: const Text('Send request'),
              ),
            ]),
          ),
        ] else ...[
          // Canvas "Share your card": four round buttons, the way people share here.
          Row(children: [
            if (v.linkOn && v.url != null) ...[
              _ShareAction(icon: 'share', label: 'WhatsApp', onTap: () => Share.share('My Tracka player card: ${v.url}', subject: 'My Tracka player card')),
              _ShareAction(icon: 'cover', label: 'Status', onTap: () => _saveImage(v)),
              _ShareAction(
                icon: 'doc',
                label: 'Copy link',
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: v.url!));
                  if (context.mounted) showToast(context, 'Link copied', aboveTabs: false);
                },
              ),
            ],
            _ShareAction(icon: 'download', label: 'Save image', onTap: () => _saveImage(v)),
          ]),
          const SizedBox(height: 8),
          BGroup([
            BSettingRow(
              title: 'Your link',
              sub: v.linkOn ? 'On: anyone with the link can see your card' : 'Off: nobody can see your card',
              toggle: v.linkOn,
              onToggle: (on) => _do(() => s.api.setCardLink(on), done: on ? 'Link on' : 'Link off'),
              divider: v.url != null,
            ),
            if (v.url != null)
              BSettingRow(
                title: 'Make a new link',
                sub: 'The old link stops working',
                onTap: () => _do(() => s.api.setCardLink(true, newLink: true), done: 'New link made'),
                divider: false,
              ),
          ]),
        ],
        const SizedBox(height: 18),
        const BLab('Show on your card'),
        const SizedBox(height: 10),
        BGroup([
          for (final (k, t) in const [('bests', 'Your bests'), ('skills', 'Measured skills'), ('clips', 'Portfolio clips')])
            BSettingRow(title: t, toggle: v.show[k] ?? true, onToggle: (x) => _do(() => s.api.updateCard(show: {k: x}))),
          BSettingRow(
            title: 'Pick your portfolio clips',
            sub: v.portfolio.isEmpty ? 'None yet' : '${v.portfolio.length} picked',
            onTap: () => _pickClips(v),
            divider: false,
          ),
        ]),
        const SizedBox(height: 12),
        BCta("See what they'll see", ghost: true, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PublicCardScreen(card: v.card)))),
        const SizedBox(height: 14),
        InfoNote(minor
            ? 'Your profile stays private. Only people with your link can open it, and you can turn the link off any time. Your guardian decides if you can share.'
            : 'Your profile stays private. Only people with your link can open it, and you can turn the link off any time.'),
      ])),
    );
  }

  Future<void> _pickClips(CardState v) async {
    final s = context.read<AppState>();
    final ready = s.videos.where((x) => x.status == 'READY').toList();
    final picked = [...v.portfolio];
    await showEditSheet<void>(
      context,
      title: 'Portfolio clips',
      child: StatefulBuilder(
        builder: (ctx, setSheet) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Your best clips, picked by you. Up to 6. This is what people see when you share your card.',
              style: TextStyle(fontSize: 13.5, color: Tk.muted)),
          const SizedBox(height: 10),
          if (ready.isEmpty) const Text('Send Pep a clip first.', style: TextStyle(color: Tk.inkSoft)),
          // Canvas "Portfolio": a grid of your clips. Not picked: dimmed. Picked:
          // full colour, a frosted number (the order) and a faint white outline.
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 3 / 4,
            children: [
              for (final x in ready)
                Builder(builder: (_) {
                  final at = picked.indexOf(x.id);
                  final on = at >= 0;
                  return Semantics(
                    button: true,
                    selected: on,
                    label: on ? '${x.displayTitle}, picked ${at + 1}' : x.displayTitle,
                    excludeSemantics: true,
                    child: Pressable(
                      onTap: () {
                        setSheet(() {
                          if (on) {
                            picked.remove(x.id);
                          } else if (picked.length < 6) {
                            picked.add(x.id);
                          }
                        });
                        _do(() => s.api.updateCard(portfolio: picked));
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(fit: StackFit.expand, children: [
                          Opacity(
                            opacity: on ? 1 : .45,
                            child: x.thumbnailUrl == null
                                ? const ColoredBox(color: Tk.card2)
                                : Image.network(x.thumbnailUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Tk.card2)),
                          ),
                          if (on)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0x73FFFFFF), width: 1.5),
                              ),
                            ),
                          Positioned(
                            right: 6,
                            top: 6,
                            child: Glass(
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: Center(
                                  child: on ? Text('${at + 1}', style: const TextStyle(fontFamily: TType.display, fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)) : null,
                                ),
                              ),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ]),
      ),
    );
  }
}

/// What others see: the card as someone with the link sees it.
class PublicCardScreen extends StatelessWidget {
  const PublicCardScreen({super.key, required this.card});

  final PlayerCard card;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text("What they'll see")),
        body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
          const Text('This is what people with your link see.', style: TextStyle(fontSize: 13.5, color: Tk.muted)),
          const SizedBox(height: 14),
          PlayerCardView(card: card, full: true),
          const SizedBox(height: 14),
          const InfoNote("Measured by Tracka from your own clips. Video measurements can be off, and Pep's notes come from an AI. "
              'Use them as a guide, not a final judgement.'),
        ]),
      );
}

/// Settings › Privacy and safety: who can see your profile, and what's always private.
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  CardState? c;

  @override
  void initState() {
    super.initState();
    context.read<AppState>().api.card().then((v) {
      if (mounted) setState(() => c = v);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final me = s.me;
    final minor = me?.profile.age != null && me!.profile.age! < 18;
    final a = context.accent;
    final link = c?.linkOn ?? false;
    Future<void> choose(String v) async {
      if (c == null) return;
      if (v == 'link' && !c!.canShare) {
        if (me?.needsGuardian ?? false) {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuardianScreen()));
        } else {
          await showAskGuardian(context, 'share_card');
        }
        return;
      }
      try {
        final x = await s.api.setCardLink(v == 'link');
        if (mounted) setState(() => c = x);
      } catch (e) {
        if (context.mounted) showToast(context, "Couldn't save that", detail: '$e', ok: false, aboveTabs: false);
      }
    }

    // Canvas "Who can see your profile": big radio rows, then what's always private.
    Widget option(String v, String t, bool on) => Semantics(
          inMutuallyExclusiveGroup: true,
          checked: on,
          button: true,
          label: t,
          excludeSemantics: true,
          child: Pressable(
            onTap: () => choose(v),
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.select),
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                Expanded(child: Text(t, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink))),
                // A radio dot on the right: lime when picked.
                AnimatedContainer(
                  duration: Motion.of(context, Motion.select),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? a.main : Colors.transparent,
                    border: Border.all(color: on ? a.main : const Color(0xFF3A3A3A), width: 2),
                  ),
                  child: on ? Center(child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle))) : null,
                ),
              ]),
            ),
          ),
        );
    return BPage(
      eyebrow: 'Privacy',
      title: 'Who can see your profile',
      gap: 14,
      children: [
        if (c == null)
          const Skeleton(height: 112)
        else
          Column(children: [
            option('private', 'Only you', !link),
            const SizedBox(height: 8),
            option('link', 'People with your link', link),
          ]),
        const BDashed(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Scouts on Tracka', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Tk.faint)),
            SizedBox(height: 2),
            Text('Coming later, with checked scouts only', style: bNote),
          ]),
        ),
        BGroup([
          BSettingRow(
            title: 'Show up in search',
            sub: minor ? 'Other players your age can find you. Your guardian has to agree.' : 'Other players can find you on Pitchside.',
            toggle: me?.settings.findable ?? false,
            divider: false,
            onToggle: (v) async {
              await s.saveSettings({'findable': v});
              if (v && minor && context.mounted) {
                final g = await s.api.guardian().catchError((_) => GuardianState(needed: true, status: 'none'));
                if (!g.can('search') && context.mounted) await showAskGuardian(context, 'search');
              }
              if (mounted) setState(() {});
            },
          ),
        ]),
        const BLab('Always private'),
        BGroup([
          const BSettingRow(title: 'Full name and date of birth', sub: 'People see your shirt name and age group', always: true),
          const BSettingRow(title: 'Exact location', sub: 'Only your region is shown', always: true),
          BSettingRow(title: "Clips you haven't posted", sub: 'Pep watches them for you, nobody else', always: true, divider: minor),
          if (minor) const BSettingRow(title: 'No direct messages', sub: 'Contact goes through your guardian', always: true, divider: false),
        ]),
        if (minor) ...[
          const SafetyNote("You're under 18, so your guardian has to agree before anyone outside Tracka can see your profile.", icon: 'info'),
          BCta('Your guardian', ghost: true, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuardianScreen()))),
        ],
      ],
    );
  }
}

/// The player card (canvas Me, "Another player's profile", Share your card):
/// your shirt number big in outline, then a card with a photo mesh, your
/// name (first small, last big), your position in a white pill and a line
/// under it.
class PlayerCardHero extends StatelessWidget {
  const PlayerCardHero({super.key, this.number, this.first, required this.last, this.position, this.line = '', this.photo});

  final int? number;
  final String? first;
  final String last;
  final String? position;
  final String line;
  final String? photo;

  // Canvas "1 · Me": one rounded card. Black at the top, where the big
  // outline shirt number sits; your photo, blurred into a warm glow, rises
  // from the bottom; your name, position and club on top of it. The photo is
  // a colour wash (MESH), not a portrait: the card stays the same for every
  // player, and the number and name stay readable.
  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: [if (first != null) first!, last, if (position != null) position!, if (number != null) 'number $number'].join(', '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Tk.rCard),
            child: Stack(fit: StackFit.expand, children: [
              // The warm wash: the photo blurred, or the default wine glow.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-.3, .9),
                    radius: 1.1,
                    colors: [Color(0xFFD9774A), Color(0xFF9A3A4E), Color(0xFF3A1622)],
                    stops: [0, .5, 1],
                  ),
                ),
              ),
              if (photo != null)
                Opacity(
                  opacity: .85,
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28, tileMode: TileMode.decal),
                    child: Image.network(photo!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
                  ),
                ),
              // Black at the top, clear at the bottom.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF000000), Color(0xEE000000), Color(0x33000000), Color(0x00000000)],
                    stops: [0, .28, .62, 1],
                  ),
                ),
              ),
              if (number != null)
                Positioned(
                  left: 14,
                  top: -6,
                  child: Text('$number',
                      style: TextStyle(
                        fontFamily: TType.display,
                        fontSize: 120,
                        height: 1,
                        fontWeight: FontWeight.w600,
                        foreground: Paint()
                          ..style = PaintingStyle.stroke
                          ..strokeWidth = 1.6
                          ..color = const Color(0xFFBDBDBD),
                      )),
                ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (first != null) Text(first!, style: const TextStyle(fontSize: 13, color: Colors.white)),
                  Row(children: [
                    Expanded(child: Text(last, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: TType.display, fontSize: 28, fontWeight: FontWeight.w600, color: Colors.white))),
                    if (position != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                        child: Text(position!, style: const TextStyle(fontFamily: TType.display, fontSize: 12, fontWeight: FontWeight.w600, color: Tk.bg)),
                      ),
                  ]),
                  if (line.isNotEmpty) ...[const SizedBox(height: 4), IconDetail('shield', line, color: Colors.white, size: 12)],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Three-column facts (canvas: age, foot, height / club, positions, style).
class FactsGrid extends StatelessWidget {
  const FactsGrid({super.key, required this.facts});

  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) {
    Widget fact((String, String) f) => Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.$1.toUpperCase(), style: TType.eyebrow.copyWith(fontSize: 10)),
            const SizedBox(height: 3),
            Text(f.$2, style: TType.rowTitle.copyWith(fontSize: 14, color: Tk.ink)),
          ]),
          ),
        );
    final rows = [for (var i = 0; i < facts.length; i += 3) facts.sublist(i, (i + 3).clamp(0, facts.length))];
    return Panel(
      child: Column(children: [
        for (final (k, r) in rows.indexed) ...[
          if (k > 0) const SizedBox(height: 14),
          // Long values (four positions) wrap onto a second line, never "…".
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final f in r) fact(f), for (var i = r.length; i < 3; i++) const Expanded(child: SizedBox())]),
        ],
      ]),
    );
  }
}


/// One round share button with its name under it (canvas "Share your card").
class _ShareAction extends StatelessWidget {
  const _ShareAction({required this.icon, required this.label, required this.onTap});

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
          child: Pressable(
        onTap: onTap,
        semanticLabel: label,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: Tk.field, shape: BoxShape.circle),
            child: TIcon(icon, size: 20, color: Tk.ink),
          ),
          const SizedBox(height: 8),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Tk.inkSoft)),
        ]),
      ));
}
