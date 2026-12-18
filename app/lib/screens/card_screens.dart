import 'package:material_ui/material_ui.dart';
import 'dart:math' as math;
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
import 'upload_screen.dart';

/// Your player card and who can see it (canvas: Share your card, What others
/// see, Who can see your profile). Private by default; a link you can turn
/// off or replace. Under 18, sharing needs your guardian's yes. What the card
/// may show is decided on the server (pep/players/card.py), never here.

/// The card as people with your link see it (canvas "What people with your
/// link see"): the same player card as Me, your facts, your portfolio clips,
/// your skills summary and bests. The photo is there only if the server
/// sends one (adults with "Your photo" on). [full] adds everything under the
/// facts.
class PlayerCardView extends StatelessWidget {
  const PlayerCardView({super.key, required this.card, this.full = false});

  final PlayerCard card;
  final bool full;

  static String _cap(String w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}';

  @override
  Widget build(BuildContext context) {
    final c = card;
    final names = c.shirtName.split(' ').where((x) => x.isNotEmpty).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PlayerCardHero(
        number: c.shirtNumber,
        first: names.length > 1 ? names.sublist(0, names.length - 1).map(_cap).join(' ') : null,
        last: names.isEmpty ? c.initials : _cap(names.last),
        position: c.positions.isEmpty ? null : c.positions.first,
        line: [if (c.level != null) c.level!, if (c.region != null) c.region!].join(', '),
        photo: c.photoUrl,
        style: c.style,
        strengths: c.pepSees,
        look: c.cardColour,
      ),
      if (c.bio != null) ...[
        const SizedBox(height: 14),
        Text(c.bio!, style: const TextStyle(fontSize: 14.5, height: 1.5, color: Tk.inkSoft)),
      ],
      const SizedBox(height: 14),
      FactsGrid(facts: [
        ('Age', c.ageGroup ?? '–'),
        ('Foot', c.foot == null ? '–' : _cap(c.foot!)),
        ('Level', c.level ?? '–'),
        ('Positions', c.positions.isEmpty ? '–' : c.positions.join(', ')),
        ('Style', c.style ?? '–'),
        ('Region', c.region ?? '–'),
      ]),
      if (full && c.clips.isNotEmpty) ...[
        const SizedBox(height: 18),
        const BLab('Watch me play'),
        SizedBox(
          height: 220,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: c.clips.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final v = c.clips[i];
              return SizedBox(
                width: 150,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Tk.rTile),
                  child: Stack(fit: StackFit.expand, children: [
                    if (v.thumbnailUrl != null)
                      Image.network(v.thumbnailUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Tk.card2))
                    else
                      const ColoredBox(color: Tk.card2),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xCC000000)]),
                      ),
                    ),
                    const Center(child: Glass(child: SizedBox(width: 40, height: 40, child: Center(child: TIcon('play', size: 16, color: Colors.white))))),
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(v.title.isEmpty ? 'Video' : v.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white)),
                        Text(v.date, style: const TextStyle(fontSize: 11.5, color: Color(0xCCFFFFFF))),
                      ]),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
      ],
      if (full && c.skills.isNotEmpty) ...[
        const SizedBox(height: 18),
        const BLab('My skills summary', list: true),
        Panel(
          flat: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            for (final sk in c.skills)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: null, // Round 6: no lines in lists
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(sk.name, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                      if (sk.average != null) ...[const SizedBox(height: 3), Text(sk.average!, style: bNote)],
                    ]),
                  ),
                ]),
              ),
          ]),
        ),
      ],
      if (full && c.bests.isNotEmpty) ...[
        const SizedBox(height: 18),
        const BLab('Bests', list: true),
        Panel(
          flat: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            for (final b in c.bests)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: null, // Round 6: no lines in lists
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(b.label, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                      Text(b.unit == 's' ? 'Pep timed this from a video' : 'Pep counted this from a video', style: bNote.copyWith(color: context.accent.main)),
                    ]),
                  ),
                  Text('${b.value}${b.unit.isEmpty ? '' : ' ${b.unit}'}', style: TType.stat.copyWith(fontSize: 22, color: Tk.ink)),
                ]),
              ),
          ]),
        ),
      ],
      if (full && c.under18) ...[
        const SizedBox(height: 12),
        const SafetyNote('Under 18. No direct messages, and no way to contact them through Tracka.', icon: 'shield'),
      ],
    ]);
  }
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
    if (failed) return Scaffold(appBar: GlassAppBar(), body: StateView.error(onRetry: _load));
    if (v == null) {
      return Scaffold(appBar: GlassAppBar(), body: ListView(padding: const EdgeInsets.all(20), children: const [Skeleton(height: 180)]));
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
                    photo: v.card.photoUrl,
                    look: s.settings.cardLook,
                    flippable: false,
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
        const BLab('Show on your card', list: true),
        const SizedBox(height: 10),
        BGroup([
          for (final (k, t) in [if (!minor) ('photo', 'Your photo'), ('bests', 'Your bests'), ('skills', 'Measured skills'), ('clips', 'Portfolio videos')])
            BSettingRow(title: t, toggle: v.show[k] ?? true, onToggle: (x) => _do(() => s.api.updateCard(show: {k: x}))),
          BSettingRow(
            title: 'Pick your portfolio videos',
            sub: v.portfolio.isEmpty ? 'None yet' : '${v.portfolio.length} picked',
            onTap: _pickClips,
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

  Future<void> _pickClips() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PortfolioScreen()));
    _load();
  }
}

/// Me › Portfolio (canvas "Portfolio"): pick up to 6 clips that show your
/// best. A grid of your clips; tap to pick, tap again to drop. Picked clips
/// are full colour with their order in a frosted circle. Saves as you tap.
/// Any clip you've saved counts, whether or not Pep has watched it.
class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key});

  static bool usable(Video v) => v.status == 'READY' || v.status == 'SAVED';

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  List<String>? picked;

  @override
  void initState() {
    super.initState();
    context.read<AppState>().api.card().then((v) {
      if (mounted) setState(() => picked = [...v.portfolio]);
    }).catchError((_) {
      if (mounted) setState(() => picked = []);
    });
  }

  Future<void> _toggle(String id) async {
    final p = picked!;
    setState(() {
      if (p.contains(id)) {
        p.remove(id);
      } else if (p.length < 6) {
        p.add(id);
      } else {
        showToast(context, 'Up to 6 videos', detail: 'Take one out to add another.', ok: false, aboveTabs: false);
      }
    });
    try {
      await context.read<AppState>().api.updateCard(portfolio: p);
    } catch (e) {
      if (mounted) showToast(context, "Couldn't save that", detail: '$e', ok: false, aboveTabs: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final clips = s.videos.where(PortfolioScreen.usable).toList();
    final p = picked;
    return BPage(
      eyebrow: 'Me',
      title: 'Portfolio',
      sub: 'Pick up to 6 videos that show your best. This is what people see when you share your card.',
      children: [
        BLab('Your videos', note: p == null ? null : '${p.length} of 6 picked'),
        if (p == null)
          const Skeleton(height: 240)
        else if (clips.isEmpty)
          EmptyState(
            icon: 'portfolio',
            title: 'Your portfolio',
            message: 'Add a video first. Then pick up to 6 that show your best; they go with your card when you share it.',
            actionLabel: 'Add a video',
            onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const UploadScreen())),
          )
        else
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 3 / 4,
            children: [
              for (final x in clips)
                Builder(builder: (_) {
                  final at = p.indexOf(x.id);
                  final on = at >= 0;
                  return Semantics(
                    button: true,
                    selected: on,
                    label: on ? '${x.displayTitle}, picked ${at + 1}' : x.displayTitle,
                    excludeSemantics: true,
                    child: Pressable(
                      onTap: () => _toggle(x.id),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(fit: StackFit.expand, children: [
                          AnimatedOpacity(
                            duration: const Duration(milliseconds: 180),
                            opacity: on ? 1 : .45,
                            child: x.thumbnailUrl == null
                                ? const ColoredBox(color: Tk.card2, child: Center(child: TIcon('play', size: 18, color: Tk.faint)))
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
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 6,
                            child: Text(x.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white, shadows: [Shadow(blurRadius: 6)])),
                          ),
                        ]),
                      ),
                    ),
                  );
                }),
            ],
          ),
      ],
    );
  }
}

/// What others see: the card as someone with the link sees it. The same
/// player card as Me, so what you see here is what they get.
class PublicCardScreen extends StatelessWidget {
  const PublicCardScreen({super.key, required this.card});

  final PlayerCard card;

  @override
  Widget build(BuildContext context) => BPage(
        eyebrow: 'Your card',
        title: "What they'll see",
        sub: 'This is exactly what someone sees when they open your link.',
        children: [
          PlayerCardView(card: card, full: true),
        ],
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
        const BLab('Always private', list: true),
        BGroup([
          const BSettingRow(title: 'Full name and date of birth', sub: 'People see your shirt name and age group', always: true),
          const BSettingRow(title: 'Exact location', sub: 'Only your region is shown', always: true),
          BSettingRow(title: "Videos you haven't posted", sub: 'Pep watches them for you, nobody else', always: true, divider: minor),
          if (minor) const BSettingRow(title: 'No direct messages', sub: 'Nobody can contact you through Tracka', always: true, divider: false),
        ]),
        if (minor) ...[
          const SafetyNote("You're under 18, so your guardian has to agree before anyone outside Tracka can see your profile.", icon: 'info'),
          BCta('Your guardian', ghost: true, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuardianScreen()))),
        ],
      ],
    );
  }
}

/// The player card (canvas "1 · Me"): a tall rounded card. Your photo fills
/// it; the big outline shirt number sits at the top; a warm moving mesh rises
/// from the bottom (it fades into the photo) and holds your name, position
/// pill and club. No photo: the mesh on black. Tap it to turn it over: the
/// back shows your style, strengths and what you're growing (canvas: the
/// little turn icon in the corner). [flippable] is off for the share image.
class PlayerCardHero extends StatefulWidget {
  const PlayerCardHero({
    super.key,
    this.number,
    this.first,
    required this.last,
    this.position,
    this.line = '',
    this.photo,
    this.style,
    this.strengths = const [],
    this.growth = const [],
    this.onSkills,
    this.flippable = true,
    this.age,
    this.facts = const [],
    this.look = 'warm',
  });

  /// The card's colour (round 11): "warm" or a main colour's name. Your own
  /// card reads it from Settings; a shared card gets it from the server.
  final String look;

  /// Shown after the name on the front: just the number ("K. ASANTE, 16").
  final int? age;

  /// The back of the card (Stage 7b): the player's details as label/value
  /// pairs (age, foot, height, level, positions). The card is a summary;
  /// these used to sit in a grid under it.
  final List<(String, String)> facts;

  final int? number;
  final String? first;
  final String last;
  final String? position;
  final String line;
  final String? photo;
  final String? style;
  final List<String> strengths;
  final List<String> growth;
  final VoidCallback? onSkills;
  final bool flippable;

  @override
  State<PlayerCardHero> createState() => _PlayerCardHeroState();
}

class _PlayerCardHeroState extends State<PlayerCardHero> with SingleTickerProviderStateMixin {
  // Stage 7f: the turn runs on a SPRING (no fixed time), so a tap and a
  // drag let go halfway both settle the same natural way. 0 front, 1 back.
  late final _flip = AnimationController.unbounded(vsync: this);

  /// Where the card is heading (0 front, 1 back).
  double _to = 0;

  /// Round 10 (owner: "don't let the text show and the photo pop in half a
  /// second later"): the card waits for its photo, then shows whole, in one
  /// fade. If the photo is slow (over 4 s) or fails, the card shows anyway.
  bool _ready = false;
  String? _waitingFor;

  void _waitForPhoto() {
    final url = widget.photo;
    if (url == _waitingFor && (_ready || url != null)) return;
    _waitingFor = url;
    if (url == null) {
      _ready = true;
      return;
    }
    _ready = false;
    var done = false;
    void show() {
      if (done || !mounted || _waitingFor != url) return;
      done = true;
      setState(() => _ready = true);
    }

    precacheImage(NetworkImage(url), context, onError: (_, __) => show()).then((_) => show());
    Future.delayed(const Duration(seconds: 4), show);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _waitForPhoto();
  }

  @override
  void didUpdateWidget(PlayerCardHero old) {
    super.didUpdateWidget(old);
    if (old.photo != widget.photo) _waitForPhoto();
  }

  @override
  void dispose() {
    _flip.dispose();
    super.dispose();
  }

  void _settle(double to, {double velocity = 0}) {
    if (to != _to) Haptic.tick();
    _to = to;
    Motion.springTo(context, _flip, to, spring: MotionSprings.card, velocity: velocity);
  }

  void _turn() => _settle(_to == 0 ? 1 : 0);

  /// Turning it with a finger: a full card width is half a turn. The card
  /// follows the finger, then settles on the nearer face (or the flicked one).
  void _drag(DragUpdateDetails d, double width) {
    _flip.stop();
    final dir = _to == 0 ? -1 : 1; // swipe left to see the back, right to come back
    _flip.value = (_flip.value + dir * d.delta.dx / width).clamp(-.05, 1.05);
  }

  void _dragEnd(DragEndDetails d, double width) {
    final dir = _to == 0 ? -1.0 : 1.0; // same sign as in _drag
    final v = dir * d.velocity.pixelsPerSecond.dx / width;
    final to = v.abs() > 1.2 ? (v > 0 ? 1.0 : 0.0) : (_flip.value > .5 ? 1.0 : 0.0);
    _settle(to, velocity: v);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final card = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: AspectRatio(
        aspectRatio: .82,
        child: AnimatedBuilder(
          animation: _flip,
          builder: (_, __) {
            final t = _flip.value;
            final back = t > .5;
            // Depth: the card dips back a little mid-turn (scale) and the
            // face turning away from the light darkens, as a real card would.
            final edge = math.sin(t.clamp(0.0, 1.0) * math.pi); // 0 flat, 1 edge-on
            final face = back
                ? Transform(alignment: Alignment.center, transform: Matrix4.identity()..rotateY(math.pi), child: _back())
                : _front();
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .0014)
                ..multiply(Matrix4.diagonal3Values(1 - .05 * edge, 1 - .05 * edge, 1))
                ..rotateY(t * math.pi),
              // Always the same tree (face + shade), so the face is never
              // rebuilt from scratch mid-turn; the shade is clear when flat.
              child: Stack(fit: StackFit.passthrough, children: [
                face,
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(Tk.rCard),
                        color: Colors.black.withValues(alpha: .38 * edge),
                      ),
                    ),
                  ),
                ),
              ]),
            );
          },
        ),
      ),
    );
    // Everything at once: a quiet placeholder of the same size until the
    // photo is in, then the whole card fades in together.
    final shown = AnimatedOpacity(opacity: _ready ? 1 : 0, duration: Motion.of(context, Motion.component), curve: Motion.arrive, child: card);
    return Semantics(
      label: [if (w.first != null) w.first!, w.last, if (w.position != null) w.position!, if (w.number != null) 'number ${w.number}'].join(', '),
      hint: w.flippable ? 'Tap to turn the card over' : null,
      excludeSemantics: true,
      button: w.flippable,
      child: w.flippable
          ? LayoutBuilder(
              builder: (context, box) => GestureDetector(
                onHorizontalDragUpdate: (d) => _drag(d, box.maxWidth),
                onHorizontalDragEnd: (d) => _dragEnd(d, box.maxWidth),
                child: Pressable(onTap: _turn, child: shown),
              ),
            )
          : shown,
    );
  }

  Widget _turnIcon() => const Positioned(right: 16, top: 16, child: Opacity(opacity: .8, child: TIcon('turn', size: 16, color: Colors.white)));

  Widget _front() {
    final w = widget;
    final hasPhoto = w.photo != null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(Tk.rCard),
      child: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Colors.black),
        if (hasPhoto) Image.network(w.photo!, fit: BoxFit.cover, alignment: const Alignment(-1, -.6), errorBuilder: (_, __, ___) => const SizedBox()),
        // The warm mesh over the bottom of the card, fading up into the photo.
        LayoutBuilder(
          builder: (_, c) => Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              height: c.maxHeight * (hasPhoto ? .45 : .7),
              width: c.maxWidth,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  // Round 6: over a photo the mesh is lighter (70% at most,
                  // lower down) so the photo shows through; with no photo it
                  // stays solid, as the card's colour.
                  colors: [const Color(0x00000000), hasPhoto ? const Color(0xB3000000) : const Color(0xFF000000)],
                  stops: hasPhoto ? const [0, .75] : const [0, .6],
                ).createShader(r),
                child: WarmMesh(look: w.look),
              ),
            ),
          ),
        ),
        if (w.number != null)
          Positioned(
            left: 14,
            top: 2,
            child: Text('${w.number}',
                style: TextStyle(
                  fontFamily: TType.display,
                  fontSize: 128,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  foreground: Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = 1.8
                    ..color = const Color(0x99FFFFFF),
                )),
          ),
        if (w.flippable) _turnIcon(),
        Positioned(
          left: 18,
          right: 18,
          bottom: 18,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (w.first != null) Text(w.first!, style: const TextStyle(fontSize: 15, color: Colors.white)),
            Row(children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: w.last),
                    if (w.age != null) TextSpan(text: ', ${w.age}', style: const TextStyle(color: Color(0xB3FFFFFF))),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: TType.display, fontSize: 32, height: 1, fontWeight: FontWeight.w600, color: Colors.white),
                ),
              ),
              if (w.position != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                  child: Text(w.position!, style: const TextStyle(fontFamily: TType.display, fontSize: 13, fontWeight: FontWeight.w600, color: Tk.bg)),
                ),
            ]),
            if (w.line.isNotEmpty) ...[const SizedBox(height: 8), IconDetail('shield', w.line, color: Colors.white, size: 12.5)],
          ]),
        ),
      ]),
    );
  }

  Widget _back() {
    final w = widget;
    const labelStyle = TextStyle(fontFamily: TType.display, fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w600, color: Color(0xBFFFFFFF));
    // Round 11 (owner's pick, "kit tag, no lines"): the back reads like the
    // tag inside a shirt. Your style big at the top, then one fact per row,
    // the label on the left and the value on the right. No lines between
    // rows: the space does that job.
    return ClipRRect(
      borderRadius: BorderRadius.circular(Tk.rCard),
      child: Stack(fit: StackFit.expand, children: [
        WarmMesh(look: w.look),
        _turnIcon(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('STYLE', style: labelStyle),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(right: 36), // clear of the turn icon
              child: Text(w.style ?? 'Not picked yet', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: TType.display, fontSize: 28, height: 1.05, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
            const SizedBox(height: 12),
            // Many facts or very large text: the rows scroll inside the card
            // instead of being cut off.
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: Column(children: [
                  for (final (k, v) in w.facts)
                    Semantics(
                      label: '$k: ${k == 'Weaker foot' && int.tryParse(v) != null ? '$v of 5' : v}',
                      excludeSemantics: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                          Text(k.toUpperCase(), style: labelStyle),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              // Round 6: the weaker foot as five dots.
                              child: k == 'Weaker foot' && int.tryParse(v) != null
                                  ? FootDots(level: int.parse(v))
                                  : Text(v, textAlign: TextAlign.right, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.2, fontWeight: FontWeight.w600, color: Colors.white)),
                            ),
                          ),
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// The card's colours (round 11, Settings › Customise › Card colour): a dark
/// base and four soft blobs. "warm" is the original brick, amber, wine and
/// rose. A main colour makes its own set from that one colour: the same hue
/// and its neighbours (a few degrees either way), at different depths, so
/// the card glows in your colour but stays dark enough for white words.
class CardLook {
  static const names = ['warm', 'volt', 'blue', 'pink', 'ice', 'aqua'];

  static const warm = [Color(0xFF33140F), Color(0xFFA64030), Color(0xFFC66839), Color(0xFF7E253A), Color(0xFFC9745F)];

  /// Health's colour (Stage 7g round 2): all tangerine, dark enough under
  /// white words. Not a card look the player can pick.
  static const tangerine = [Color(0xFF2E1104), Color(0xFFB8471A), Color(0xFFD0661F), Color(0xFF8A2E0E), Color(0xFFC9662E)];

  static List<Color> of(String name) {
    if (!names.contains(name) || name == 'warm') return warm;
    final h = HSLColor.fromColor(MainColour.fromName(name).main);
    // Yellow-greens look much brighter than blues at the same lightness, so
    // each tone is darkened until its luminance is at most .28: white words
    // stay readable on every colour.
    Color tone(double turn, double sat, double light) {
      var l = light;
      var c = h.withHue((h.hue + turn) % 360).withSaturation((h.saturation * sat).clamp(0, 1)).withLightness(l).toColor();
      while (c.computeLuminance() > .28 && l > .05) {
        l -= .02;
        c = h.withHue((h.hue + turn) % 360).withSaturation((h.saturation * sat).clamp(0, 1)).withLightness(l).toColor();
      }
      return c;
    }

    return [tone(0, .7, .07), tone(-10, .8, .34), tone(12, .75, .4), tone(-22, .85, .2), tone(6, .6, .42)];
  }

  /// What the player sees in the picker.
  static String label(String name) => name == 'warm' ? 'Warm' : MainColour.fromName(name).label;
}

/// The warm mesh behind the player card (canvas "v-mesh"): four soft blobs
/// of brick, amber, wine and rose on a dark brown, drifting slowly. Drawn as
/// radial gradients, not a blur filter, so it stays cheap to animate.
class WarmMesh extends StatefulWidget {
  const WarmMesh({super.key, this.look = 'warm', this.colours});

  /// "warm" or a main colour's name (see [CardLook]).
  final String look;

  /// Stage 7g: any five colours (base, then four blobs), for a mesh that
  /// isn't a card look (Health's tangerine, [CardLook.tangerine]).
  final List<Color>? colours;

  @override
  State<WarmMesh> createState() => _WarmMeshState();
}

class _WarmMeshState extends State<WarmMesh> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat(reverse: true);

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(painter: _MeshPainter(MediaQuery.of(context).disableAnimations ? const AlwaysStoppedAnimation(.5) : _t, widget.colours ?? CardLook.of(widget.look)), size: Size.infinite),
      );
}

class _MeshPainter extends CustomPainter {
  _MeshPainter(this.t, this.colours) : super(repaint: t);

  final Animation<double> t;

  /// The base, then the four blobs' colours ([CardLook.of]).
  final List<Color> colours;

  static const blobs = [
    // x, y (0..1), radius (× width), which colour, drift x, drift y
    (.14, .2, .75, 1, .11, -.1),
    (.84, .15, .75, 2, -.11, -.1),
    (.7, .9, .85, 3, .11, .1),
    (.2, .85, .72, 4, -.11, .1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // Stay inside the box: the blobs are bigger than it and would spill over.
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = colours[0]);
    final v = Curves.easeInOut.transform(t.value);
    for (final (x, y, r, i, dx, dy) in blobs) {
      final c = colours[i];
      final centre = Offset((x + dx * v) * size.width, (y + dy * v) * size.height);
      final radius = r * size.width;
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [c, c.withValues(alpha: .55), c.withValues(alpha: 0)], stops: const [0, .45, 1])
              .createShader(Rect.fromCircle(center: centre, radius: radius)),
      );
    }
  }

  @override
  bool shouldRepaint(_MeshPainter old) {
    // Repaint when the player picks another colour (the drift repaints on its own).
    if (old.colours.length != colours.length) return true;
    for (var i = 0; i < colours.length; i++) {
      if (old.colours[i] != colours[i]) return true;
    }
    return false;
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
            decoration: GlassCircle.decoration,
            child: TIcon(icon, size: 20, color: Tk.ink),
          ),
          const SizedBox(height: 8),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Tk.inkSoft)),
        ]),
      ));
}


/// The weaker foot, 1 to 5, as five dots: filled up to the level, the rest
/// grey (Round 6).
class FootDots extends StatelessWidget {
  const FootDots({super.key, required this.level});

  final int level;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Weaker foot $level of 5',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 1; i <= 5; i++)
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(right: 5),
                decoration: BoxDecoration(shape: BoxShape.circle, color: i <= level ? Colors.white : Colors.white.withValues(alpha: .25)),
              ),
          ]),
        ),
      );
}
