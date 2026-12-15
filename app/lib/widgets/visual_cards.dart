import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'ds.dart';
import 'pep.dart';

/// Tracka's three card types (visual-regression pass, Phase 1).
///
///   1. Immersive feature card   a photo across the whole card, big title,
///                               frosted action. The one or two things that
///                               are an EXPERIENCE: today's session, your next
///                               game, the challenge of the week, Watch.
///                               (TodayHero, _NextGameHero, ChallengeAura big,
///                               the Pitchside Watch hero.)
///   2. Compact visual activity  the same language, smaller: a photo card
///      card                     ([PhotoActivityCard]) for a supporting
///                               activity, or a Glow card ([VisualTile]): a
///                               glow of the card's job colour, a subtle glass
///                               icon, a label, a name and one line.
///   3. Functional navigation    an icon, a name, one line, a chevron (BRow in a
///      row                      Panel). For utility places: health, settings,
///                               adding a date.
///
/// Concept: A VISUAL HIERARCHY THAT MATCHES THE CONTENT HIERARCHY. The UX
/// refactor decided WHAT appears and in which order (state/relevance.dart).
/// This file only decides how loud each thing looks. A photo earns its place
/// on an activity you will do; elsewhere colour and an icon say what a card
/// is, and words say how it's going (charts in tiles were tried and read as
/// clutter). Handbook chapter 09, exercises 34 and 35.

/// A compact photo card for a supporting activity: the immersive card's
/// photo, gradient and frosted button, at about half the height.
class PhotoActivityCard extends StatelessWidget {
  const PhotoActivityCard({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.onTap,
    this.photo,
    this.url,
    this.details = const [],
    this.icon = 'chevron',
    this.actionLabel = 'Open',
    this.height = 156,
  });

  /// A bundled photo (assets/photos), used when there's no [url] or it fails.
  final String? photo;

  /// A network picture (a video's own thumbnail).
  final String? url;
  final String eyebrow;
  final String title;

  /// (icon, text) pairs, white on the photo.
  final List<(String, String)> details;
  final String icon;
  final String actionLabel;
  final VoidCallback onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    const dark = ColoredBox(color: Color(0xFF1A1D16));
    final fallback = photo == null ? dark : Image.asset(photo!, fit: BoxFit.cover);
    return Semantics(
      button: true,
      label: '$eyebrow: $title',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Tk.rCard),
          child: SizedBox(
            height: height,
            child: Stack(fit: StackFit.expand, children: [
              if (url != null) Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback) else fallback,
              // Darker on the left, where the words are; the photo shows on the right.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [Color(0xE6000000), Color(0x8C000000), Color(0x26000000)]),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [.5, 1], colors: [Color(0x00000000), Color(0x99000000)]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 76, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(eyebrow.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.eyebrow.copyWith(color: Colors.white)),
                  // Title and details sit at the bottom and give way (ellipsis)
                  // rather than overflow when a short card meets long words.
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Flexible(
                        child: Text(title,
                            maxLines: height < 140 ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontFamily: TType.display, fontSize: 21, height: 1.08, fontWeight: FontWeight.w600, color: Colors.white)),
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text.rich(
                          TextSpan(children: [
                            for (final (i, d) in details.indexed) ...[
                              if (i > 0) const TextSpan(text: '    '),
                              WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.only(right: 5), child: TIcon(d.$1, size: 13, color: Colors.white))),
                              TextSpan(text: d.$2),
                            ],
                          ]),
                          maxLines: height < 170 ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, height: 1.4, color: Colors.white),
                        ),
                      ],
                    ]),
                  ),
                ]),
              ),
              Positioned(right: 14, bottom: 14, child: GlassButton(icon: icon, label: actionLabel, size: 46, onTap: onTap)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A Glow card (the Pep doors and the tiles on Home): a soft glow of the
/// card's colour from the top-left corner, a subtle glass icon, then a small
/// coloured label, the name and one line. No charts or thumbnails: the
/// colour and icon say what it is, the words say how it's going.
///
/// [wide] lays the same parts out in a row (icon, words, arrow) for a card
/// that is alone on its row. In a row of two, the words start at the same
/// height under the icon, so the names line up.
/// [pep] puts Pep himself in the glass (a feedback card with no video yet).
/// [fresh] puts the main-colour dot on the card's corner edge, like the
/// bell's badge, with no number.
class VisualTile extends StatelessWidget {
  const VisualTile({
    super.key,
    required this.title,
    required this.sub,
    required this.icon,
    required this.colour,
    this.eyebrow,
    this.pep,
    this.fresh = false,
    this.wide = false,
    this.onTap,
  });

  final String title;
  final String sub;
  final String icon;

  /// The card's job colour: the glow, the icon and the label.
  final Color colour;
  final String? eyebrow;
  final PepMood? pep;
  final bool fresh;
  final bool wide;
  final VoidCallback? onTap;

  /// Job colours for the cards, the same everywhere (spec: one colour per job).
  static const focus = Color(0xFF5AB0F5);
  static const progress = Color(0xFFFFB547);
  static const feedback = Color(0xFF9468FF);
  static const plan = Color(0xFF3FD58A);
  static const dates = Tk.gold;
  static const videos = Tk.stone;

  @override
  Widget build(BuildContext context) {
    final glass = Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: GlassCircle.decoration,
      child: pep != null ? PepFace(pep!, size: 30, color: colour, breathe: false) : TIcon(icon, size: 20, color: colour),
    );
    final words = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (eyebrow != null) ...[
        Text(eyebrow!.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.eyebrow.copyWith(color: colour, fontSize: 10.5)),
        const SizedBox(height: 4),
      ],
      Text(title, maxLines: wide ? 1 : 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: TType.display, fontSize: wide ? 17 : 18, height: 1.12, fontWeight: FontWeight.w600, color: Colors.white)),
      const SizedBox(height: 4),
      Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.4, color: Color(0xFFA3A89C))),
    ]);
    final body = wide
        ? Row(children: [
            glass,
            const SizedBox(width: 14),
            Expanded(child: words),
            const SizedBox(width: 6),
            const TIcon('chevron', size: 12, color: Tk.muted),
          ])
        : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            glass,
            const SizedBox(height: 22),
            words,
          ]);
    return Semantics(
      button: onTap != null,
      label: fresh ? '$title, something new. $sub' : '$title. $sub',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Stack(clipBehavior: Clip.none, fit: StackFit.passthrough, children: [
          Container(
            constraints: BoxConstraints(minHeight: wide ? 0 : 168),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Tk.rCard),
              gradient: RadialGradient(
                center: Alignment.topLeft,
                radius: wide ? 2.4 : 1.25,
                // Blended onto the card first: fading through see-through
                // colours would let the black page show as a dark band.
                colors: [Color.alphaBlend(colour.withValues(alpha: .24), Tk.card), Color.alphaBlend(colour.withValues(alpha: .08), Tk.card), Tk.card],
                stops: const [0, .45, .8],
              ),
            ),
            child: body,
          ),
          if (fresh)
            Positioned(
              top: 2,
              right: 2,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(color: context.accent.main, shape: BoxShape.circle, border: Border.all(color: Tk.bg, width: 3)),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Lay out tiles two to a row; a tile on its own goes full width, wide.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.tiles, this.gap = 10});

  /// Each tile built for its slot: `wide` when it's alone on its row.
  final List<Widget Function(bool wide)> tiles;
  final double gap;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var r = 0; r < tiles.length; r += 2)
          Padding(
            padding: EdgeInsets.only(top: r == 0 ? 0 : gap),
            child: r + 1 < tiles.length
                ? IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(child: tiles[r](false)),
                      SizedBox(width: gap),
                      Expanded(child: tiles[r + 1](false)),
                    ]),
                  )
                : tiles[r](true),
          ),
      ]);
}
