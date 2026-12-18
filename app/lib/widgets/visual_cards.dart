import 'dart:ui' show ImageFilter, TileMode;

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
///                               activity, or a [VisualTile]: a plain dark
///                               card, a glass icon in the job colour, a
///                               label, a name, one line (and a tag when wide).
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
    this.height = CardSize.card,
    this.tint,
  });

  /// Stage 7g: a TEXT-LED photo card. The photo is only a mood: heavily
  /// blurred under a wash of [tint] (Pep's violet on Pep's own cards), so
  /// the words lead. Null: the plain photo card.
  final Color? tint;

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

  /// A soft shadow under white words on a photo.
  static const _shadow = [Shadow(color: Color(0x8C000000), blurRadius: 2, offset: Offset(0, 1)), Shadow(color: Color(0x59000000), blurRadius: 12)];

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
              // Stage 7f: the photo drifts a little as the page scrolls.
              if (tint == null)
                Parallax(child: url != null ? Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback) : fallback)
              else ...[
                // Blurred once, not every frame: no parallax under a blur.
                ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22, tileMode: TileMode.decal), child: fallback),
                ColoredBox(color: Color.lerp(Tk.bg, tint!, 0.5)!.withValues(alpha: 0.86)),
              ],
              // A 25% veil (Stage 7b) so the photo still brings the life, and a soft
              // shade rising from the bottom behind the words only, so white
              // type stays readable on bright grass, kits and sky.
              const ColoredBox(color: Color(0x40000000)),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 100,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x73000000)]),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 76, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(eyebrow.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.eyebrow.copyWith(color: Colors.white, shadows: _shadow)),
                  // Title and details sit at the bottom and give way (ellipsis)
                  // rather than overflow when a short card meets long words.
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Flexible(
                        child: Text(title,
                            // Text-led (tinted) cards are about the words: two lines.
                            maxLines: height < 140 && tint == null ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontFamily: TType.display, fontSize: 21, height: 1.08, fontWeight: FontWeight.w600, color: Colors.white, shadows: _shadow)),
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
                          style: const TextStyle(fontSize: 12.5, height: 1.4, color: Colors.white, shadows: _shadow),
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

/// A card for one of the player's own places (Pep's doors, the tiles on
/// Home): a plain dark card, a subtle glass icon in the card's job colour, a
/// small coloured label, the name and one line. Colour lives only in the
/// icon, the label and (on wide cards) the tag; the card itself stays calm.
///
/// [wide] lays it out in a row for a card that is alone on its row, with an
/// optional [tag]: one short, real status in a soft pill of the job colour
/// (Growing, 0.5 s faster, 0 / 1, 12 days). No tag: an arrow. [compact] is
/// the shorter tile used two to a row on Home (Pep's doors stay full size).
/// [pep] puts Pep himself in the glass (feedback with no video yet).
/// [fresh] puts the main-colour dot on the card's corner edge, like the
/// bell's badge, with no number.
///
/// Copy is written short so it fits; two lines are allowed rather than
/// cutting a word off.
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
    this.compact = false,
    this.tag,
    this.tagColour,
    this.pepTint = false,
    this.status,
    this.onTap,
  });

  /// Stage 7c: a small dot that is always there on Pep's cards: grey when
  /// there's nothing yet, white when there's something (or Pep is working on
  /// it), neon when something is new. Null: no dot (Home's tiles).
  final TileStatus? status;

  /// Pep's own cards (his feedback): the card itself in Pep's violet
  /// (Stage 7b), so what Pep made reads as his at a glance.
  final bool pepTint;

  final String title;
  final String sub;
  final String icon;

  /// The card's job colour: the icon, the label and the tag.
  final Color colour;
  final String? eyebrow;
  final PepMood? pep;
  final bool fresh;
  final bool wide;
  final bool compact;
  final String? tag;

  /// The tag's colour when it isn't the job colour (green for "faster").
  final Color? tagColour;
  final VoidCallback? onTap;

  /// Job colours for the cards, the same everywhere (spec: one colour per job).
  static const focus = Color(0xFF5AB0F5);
  static const progress = Color(0xFFFFB547);
  static const feedback = Color(0xFF9468FF);
  static const plan = Color(0xFF3FD58A);
  static const dates = Tk.gold;
  static const videos = Tk.stone;

  /// Pep's violet is too dark for small text on black: labels use his light tint.
  Color get _label => colour == feedback ? Tk.pep : colour;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 40.0 : 48.0;
    final glass = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      // Round 9: a solid circle of the card's colour, icon in white.
      decoration: JobCircle.of(colour),
      // Pep himself is always alive (he breathes), like everywhere else.
      child: pep != null ? PepFace(pep!, size: size * .62, color: Colors.white) : TIcon(icon, size: size * .42, color: JobCircle.on(colour), solid: true),
    );
    final words = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (eyebrow != null) ...[
        Text(eyebrow!.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.eyebrow.copyWith(color: _label, fontSize: 10.5)),
        const SizedBox(height: 4),
      ],
      Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: TType.display, fontSize: wide ? 17 : 18, height: 1.12, fontWeight: FontWeight.w600, color: Colors.white)),
      // Stage 7c: a card can be just its name (Pep's doors, Home's tiles).
      if (sub.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.4, color: Color(0xFFA3A89C))),
      ],
    ]);
    final t = tag;
    final tc = tagColour ?? _label;
    final Widget body = wide
        ? Row(children: [
            glass,
            const SizedBox(width: 14),
            Expanded(child: words),
            const SizedBox(width: 10),
            if (t != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: tc.withValues(alpha: .14), borderRadius: BorderRadius.circular(999)),
                child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tc)),
              )
            else
              const TIcon('chevron', size: 12, color: Tk.muted),
          ])
        : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            glass,
            SizedBox(height: compact ? 14 : 22),
            words,
          ]);
    return Semantics(
      button: onTap != null,
      label: [title, if (status != null) switch (status!) { TileStatus.empty => 'nothing yet', TileStatus.some => 'something here', TileStatus.fresh => 'something new' } else if (fresh) 'something new', if (sub.isNotEmpty) sub, if (t != null) t].join('. '),
      excludeSemantics: true,
      child: Pressable(
        // Remember where the card is, so the page can grow out of it.
        onTap: onTap,
        child: Stack(clipBehavior: Clip.none, fit: StackFit.passthrough, children: [
          Container(
            constraints: BoxConstraints(minHeight: wide ? 0 : (compact ? (sub.isEmpty ? 112 : 132) : (sub.isEmpty ? 132 : 168))),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: pepTint ? null : Tk.card,
              gradient: pepTint
                  ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF4A2A9C), Color(0xFF2A1A5E)])
                  : null,
              borderRadius: BorderRadius.circular(Tk.rCard),
            ),
            child: body,
          ),
          // Round 5: the dot floats on the card's top-right corner, like a
          // badge, with a black ring so it reads against the card's edge.
          // Stage 7f: only a dot when something is new (owner: no grey or
          // white dots for "nothing yet" and "something here").
          if (status == TileStatus.fresh)
            Positioned(
              top: -2,
              right: -2,
              child: Semantics(
                label: switch (status!) { TileStatus.empty => 'nothing yet', TileStatus.some => 'something here', TileStatus.fresh => 'something new' },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.black, width: 3),
                    color: switch (status!) { TileStatus.empty => const Color(0xFF4A4A4A), TileStatus.some => Colors.white, TileStatus.fresh => context.accent.main },
                    boxShadow: status == TileStatus.fresh ? [BoxShadow(color: context.accent.main.withValues(alpha: .5), blurRadius: 8)] : null,
                  ),
                ),
              ),
            )
          else if (fresh)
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
  const TileGrid({super.key, required this.tiles, this.gap = 12});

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


/// What a status dot says (Stage 7c): nothing yet, something there (or
/// being worked on), or something new.
enum TileStatus { empty, some, fresh }

/// Stage 7g round 3 (owner's picks, board "Round 13 · Compact cards"):
/// major cards in the compact challenge form ([AuraCard]), without the
/// clutter. Trial: option C, a ring that fills as the day gets close, with
/// the real days left in it. Focus: option B, Pep's violet (Pep picked it)
/// with a very small drawn planner mark, no photo.

/// Your trial as the compact aura card, with the countdown ring.
class TrialCard extends StatelessWidget {
  const TrialCard({super.key, required this.title, required this.date, required this.daysLeft, this.onTap});

  final String title;
  final DateTime date;
  final int daysLeft;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AuraCard(
        aura: Aura.apricot,
        leading: CountdownRing(daysLeft: daysLeft),
        label: 'Your trial',
        title: title,
        details: [('clock', daysLeft == 0 ? "It's today" : '${_d(date)} · ${daysLeft == 1 ? 'tomorrow' : 'in $daysLeft days'}')],
        onTap: onTap,
      );

  static String _d(DateTime d) {
    const w = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${w[d.weekday - 1]} ${d.day} ${m[d.month - 1]}';
  }
}

/// The days left in a ring that fills over the last three weeks. The
/// number is the real count; the ring only shows how close it is.
class CountdownRing extends StatelessWidget {
  const CountdownRing({super.key, required this.daysLeft, this.window = 21});

  final int daysLeft;
  final int window;

  @override
  Widget build(BuildContext context) => Semantics(
        label: daysLeft == 0 ? 'Today' : '$daysLeft days left',
        child: CustomPaint(
          painter: _RingPainter((1 - daysLeft / window).clamp(0.04, 1.0)),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(daysLeft == 0 ? 'Today' : '$daysLeft',
                  style: TextStyle(fontFamily: TType.display, fontSize: daysLeft == 0 ? 13 : 19, fontWeight: FontWeight.w600, color: Colors.white, height: 1)),
              if (daysLeft > 0) const Text('DAYS', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w600, letterSpacing: .6, color: Color(0xD9FFFFFF))),
            ]),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.f);

  final double f;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 5;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, p..color = const Color(0x38FFFFFF));
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -1.5708, 6.2832 * f, false, p..color = Colors.white);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.f != f;
}

/// A very small drawn planner (no photo): a page, three lines and a tick,
/// in white on a soft circle. Concept: an ICON-SCALE ILLUSTRATION says
/// "plan" without the noise or the stock-photo look of a picture.
class PlannerMark extends StatelessWidget {
  const PlannerMark({super.key});

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x2EFFFFFF)),
        alignment: Alignment.center,
        child: CustomPaint(size: const Size(30, 34), painter: _PlannerPainter()),
      );
}

class _PlannerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(1, 3, s.width - 2, s.height - 4), const Radius.circular(4)), p);
    for (final x in [s.width * .33, s.width * .67]) {
      canvas.drawLine(Offset(x, 0), Offset(x, 6), p);
    }
    for (final y in [.42, .6, .78]) {
      canvas.drawLine(Offset(s.width * .26, s.height * y), Offset(s.width * (y == .42 ? .5 : .74), s.height * y), p);
    }
    final tick = Path()
      ..moveTo(s.width * .58, s.height * .42)
      ..lineTo(s.width * .66, s.height * .49)
      ..lineTo(s.width * .8, s.height * .34);
    canvas.drawPath(tick, p);
  }

  @override
  bool shouldRepaint(_PlannerPainter old) => false;
}
