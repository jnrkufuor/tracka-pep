import 'package:material_ui/material_ui.dart';


import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/physics.dart' show SpringSimulation, Tolerance;

import 'package:flutter_svg/flutter_svg.dart';

import '../theme/theme.dart';
import 'line_icons.g.dart';
import 'touchline.dart';

// The design system's shared pieces, built once and used on every screen.
//
// Concept: a *component library*. Instead of each screen drawing its own
// card, chip or warning, screens put these together. One fix here (say, a
// chip that's too small to tap) fixes it everywhere. Each piece matches a
// board on the design canvas; the names say which.
// See docs/handbook/09-mobile-and-web-apps.md, "Component libraries".

// ───────────────────────────── icons

/// An icon from Tracka's line pack (48 x 48 grid, square ends), generated into
/// line_icons.g.dart by scripts/build_brand.py. Takes any colour; solid parts
/// (the play triangle, the ball's patch) are filled with the same colour.
/// Decorative by default: give [semanticLabel] when the icon is the only
/// thing that says what a button does.
class TIcon extends StatelessWidget {
  const TIcon(this.name, {super.key, this.size = 20, this.color, this.stroke = 4, this.semanticLabel, this.solid = false});

  final String name;
  final double size;
  final Color? color;

  /// Only for the few icons Touchline doesn't draw (Pep). For Touchline a
  /// heavy stroke (5 or more) asks for the solid weight instead.
  final double stroke;
  final String? semanticLabel;

  /// Touchline's solid weight (feature cards, open tabs, actions that are
  /// on). Outline otherwise. A name ending in "-on" is solid too.
  final bool solid;

  /// Every icon name the app can draw (handy in tests and pickers).
  static Iterable<String> get names => {...Touchline.all, ...Touchline.names.keys, ...Touchline.own};

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? Tk.ink;
    final hex = '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    // Touchline draws every icon but Pep (widgets/touchline.dart).
    final tl = Touchline.resolve(name);
    final String svg;
    if (tl != null) {
      svg = Touchline.svg(tl.$1, solid: solid || tl.$2 || stroke >= 5, hex: hex);
    } else {
      final body = (linePaths[name] ?? linePaths['info']!).replaceAll('"C"', '"$hex"');
      svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none" stroke="$hex" '
          'stroke-width="$stroke" stroke-linecap="square" stroke-linejoin="miter">$body</svg>';
    }
    // Colour changes repaint, never re-layout (RepaintBoundary keeps a list
    // of icons cheap while one animates).
    return RepaintBoundary(
      child: SvgPicture.string(
        svg,
        width: size,
        height: size,
        semanticsLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
      ),
    );
  }
}

// ───────────────────────────── motion helpers

/// Fades its child in and lifts it 8 px, once, when it first appears.
/// Every screen's content uses this ("enterFade" on the canvas).
/// With reduce motion on, the child is simply there.
class EnterFade extends StatefulWidget {
  const EnterFade({super.key, required this.child, this.delay = Duration.zero});

  final Widget child;

  /// Stagger lists by giving each item a little more delay (e.g. 40 ms apart).
  final Duration delay;

  @override
  State<EnterFade> createState() => _EnterFadeState();
}

class _EnterFadeState extends State<EnterFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.enter);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: _c, curve: Motion.arrive);
    return FadeTransition(
      opacity: curved,
      child: AnimatedBuilder(
        animation: curved,
        builder: (_, child) => Transform.translate(offset: Offset(0, 8 * (1 - curved.value)), child: child),
        child: widget.child,
      ),
    );
  }
}

/// Anything tappable that should feel pressed: shrinks to 97% while held.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, required this.onTap, this.semanticLabel, this.onLongPress});

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;

  /// Press and hold (a menu, like on clips).
  final VoidCallback? onLongPress;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  DateTime _since = DateTime(0);

  void _press() {
    if ((widget.onTap == null && widget.onLongPress == null) || _down) return;
    _since = DateTime.now();
    setState(() => _down = true);
  }

  /// Let go: a quick tap still shows the press for a moment (feedback: every
  /// element should visibly react), then springs back.
  void _release() {
    if (!_down) return;
    final shown = DateTime.now().difference(_since);
    const minimum = Duration(milliseconds: 90);
    if (shown >= minimum) {
      if (mounted) setState(() => _down = false);
    } else {
      Future.delayed(minimum - shown, () {
        if (mounted) setState(() => _down = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Feedback 8: a press you can feel without sound or buzz. In: quick and
    // clear (93%, a little dimmer, 90 ms). Out: springs back past 100% and
    // settles (easeOutBack, 380 ms), so every tap visibly "lands".
    final reduced = Motion.reduced(context);
    // Stage 7b (felt laggy): a lighter press (97%) and a quicker spring back.
    // Stage 7f: back to 100% with no overshoot (the brief: no needless
    // bouncing), in the "tap" tier, settling softly.
    final dIn = reduced ? Duration.zero : const Duration(milliseconds: 80);
    final dOut = reduced ? Duration.zero : Motion.component;
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // Stage 7f: remember where it was tapped, so a page it opens can
        // grow out of it (ExpandRoute.from; only cards are big enough).
        onTap: widget.onTap == null
            ? null
            : () {
                ExpandRoute.remember(context);
                widget.onTap!();
              },
        onLongPress: widget.onLongPress,
        onTapDown: (_) => _press(),
        onTapUp: (_) => _release(),
        onTapCancel: _release,
        child: AnimatedOpacity(
          opacity: _down ? 0.85 : 1,
          duration: _down ? dIn : dOut,
          child: AnimatedScale(
            scale: _down ? 0.97 : 1,
            duration: _down ? dIn : dOut,
            curve: _down ? Curves.easeOut : Motion.arrive,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────── containers

/// A dark card: the basic box everything sits in (canvas: #0F0F0F, corners 28,
/// no edge line).
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color, this.border, this.radius, this.gradient, this.flat = false});

  /// Round 5 (option D): a list with no panel. Rows sit straight on the
  /// page, with only the thin line between them. Every list in the app uses
  /// this; cards that aren't lists keep the panel.
  final bool flat;

  /// A soft glow for the one card that matters most on a screen (the
  /// pathway, Stage 7b). Drawn over the card colour, so it never goes
  /// see-through on the black page.
  final Gradient? gradient;

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;

  /// An edge line, only for a selected card (the lime outline on a picked pitch).
  final Color? border;

  /// Corners: [Tk.rCard] by default; [Tk.rTile] for tiles inside a card.
  final double? radius;

  @override
  Widget build(BuildContext context) {
    if (flat) {
      final rows = Padding(padding: EdgeInsets.fromLTRB(2, padding.top, 2, padding.bottom), child: Material(type: MaterialType.transparency, child: child));
      return onTap == null ? rows : Pressable(onTap: onTap, child: rows);
    }
    final box = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Tk.card,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius ?? Tk.rCard),
        border: border == null ? null : Border.all(color: border!, width: 1.5),
      ),
      // A see-through Material inside the card, so list rows and buttons in it
      // draw their tap ripple on the card instead of underneath it.
      child: Material(type: MaterialType.transparency, child: child),
    );
    return onTap == null ? box : Pressable(onTap: onTap, child: box);
  }
}

/// The colour job of an icon: the same icon means the same thing, so it gets
/// the same colour on every screen (canvas "Icon colours").
///
/// Concept: a *lookup table* instead of a choice at each call. Screens ask
/// "what colour is a trophy?" and all get orange, so they can't drift apart.
class IconJobs {
  IconJobs._();

  static Color of(BuildContext context, String icon) => switch (icon) {
        // You: your clips and filming, the next action.
        'camera' || 'clip' || 'play' || 'upload' || 'trim' || 'crop' || 'slowmo' || 'you' || 'portfolio' => context.accent.main,
        'up' || 'streak' || 'doc' => Tk.orange, // progress, your words
        'trophy' => Tk.orange, // challenges
        'star' || 'ball' || 'flag' || 'bell' => Tk.gold, // highlights, needs attention
        'home' || 'check' || 'cone' || 'pace' || 'stamina' || 'agility' || 'burst' || 'jump' || 'strength' => Tk.green, // training
        'calendar' || 'clock' || 'share' || 'pitch' => Tk.blue, // time and events, Pitchside
        'pin' || 'palette' => Tk.pink, // places, your look
        'users' || 'mail' || 'download' => Tk.indigo, // people, messages, your data
        'target' || 'text' || 'globe' || 'mind' || 'vision' || 'eye2' => Tk.cyan, // aims, reading the game, the world
        'spot' => Tk.pink, // your look
        // Round 3 RULE: purple is only ever Pep, and only with his eye. Any
        // other icon that was violet (vision, spot...) now has its own colour.
        'pep' => Tk.pep,
        'hurt' || 'heart' || 'trash' => Tk.red,
        'shield' || 'help' => Tk.teal, // privacy, safety, help
        'info' => Tk.amber,
        _ => Tk.grey, // settings, lock, everything else
      };
}

/// Stage 7f (round 9, owner: "the icon style in C for the plus menu, all the
/// icons like that"): an icon sits in a SOLID circle of its job colour, a
/// little lighter at the top-left and deeper at the bottom-right, with the
/// icon in white (black on a very light colour such as lime, so it stays
/// readable). Buttons you press (back, saved, the +) keep frosted [Glass]:
/// a filled circle says "this is about X", glass says "press me".
///
/// Concept: *luminance* is how bright a colour looks to the eye (0 black,
/// 1 white). Picking the icon colour from it keeps the contrast right for
/// any colour, the player's own main colour included (handbook ch. 9,
/// workbook 64).
class JobCircle {
  JobCircle._();

  /// Light neutrals (settings, data, help) would make a washed-out disc, so
  /// they get a deep stone grey instead; colours are used as they are.
  static Color fill(Color c) => c == Tk.grey || c == Tk.stone || c == Tk.inkSoft || c == Tk.muted
      ? const Color(0xFF4F534B)
      : c == Tk.pep
          ? const Color(0xFF8B5CFF) // Pep's light lilac is for text; the disc uses his deep violet
          : c;

  static BoxDecoration of(Color colour) {
    final c = fill(colour);
    return BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(c, Colors.white, .12)!, Color.lerp(c, Colors.black, .22)!],
        ),
      );
  }

  /// White on most colours; black on very light ones (lime, light gold).
  static Color on(Color c) => fill(c).computeLuminance() > .5 ? Colors.black : Colors.white;
}

/// An icon in a solid circle of its job colour ([JobCircle], [IconJobs]).
/// Used at the start of rows, in sheets and on empty states.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, this.color, this.background, this.size = 40});

  final String icon;

  /// Only to override the job colour (a picked option, a confirmed pitch).
  final Color? color;

  /// Set only for the old look on photos: a plain circle of this colour.
  final Color? background;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconJobs.of(context, icon);
    return Container(
      width: size,
      height: size,
      decoration: background == null ? JobCircle.of(c) : BoxDecoration(color: background, shape: BoxShape.circle),
      alignment: Alignment.center,
      // Touchline: feature circles use the solid weight.
      child: TIcon(icon, size: size * 0.48, color: background == null ? JobCircle.on(c) : c, solid: true),
    );
  }
}

/// Frosted glass: anything sitting on a photo or a coloured card (labels,
/// likes, clip length, back and action buttons). Never lime on a photo.
///
/// Concept: a *backdrop filter* blurs whatever is drawn behind the widget, so
/// the label stays readable on any picture. It costs GPU time, so keep glass
/// to small pieces, never a whole screen of it (the tab bar is the exception).
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 999, this.padding = EdgeInsets.zero, this.strong = false, this.dark = false, this.clear = false});

  /// Stage 7g: clear glass for a control floating over busy content (the
  /// Pitchside search button). Barely tinted, a slightly stronger blur so the
  /// colours behind show through softly, a faint dark base for contrast,
  /// and a thin bright rim only along the top edge: polished glass, not
  /// frosted plastic.
  final bool clear;

  final Widget child;
  final double radius;
  final EdgeInsets padding;

  /// A little brighter, for buttons on photos and coloured cards.
  final bool strong;

  /// The page's own buttons (back, settings, saved, customise): a dark
  /// smoked glass instead of the white frost (round 10, owner: "try them
  /// dark, and blur them").
  final bool dark;

  // Round 10 (owner: "icons over images are supposed to have a background
  // blur, ever so slightly"): frosted glass blurs what's behind it a little
  // (sigma 5), then lays a soft frost and a hairline rim on top.
  //
  // We once dropped the blur because on one Android phone it drew a
  // mirrored ghost of a nearby label inside a circle. That ghost came from
  // the blur's *tile mode*: near an edge the blur needs pixels from outside
  // the area and, by default on that engine, reflected (mirrored) them in.
  // TileMode.clamp repeats the edge pixel instead, so nothing can appear
  // mirrored (handbook ch. 9, workbook 61 and 67).
  @override
  Widget build(BuildContext context) => clear ? clearGlass(Padding(padding: padding, child: child), radius: radius) : frosted(Padding(padding: padding, child: child), radius: radius, strong: strong, dark: dark);

  /// The clear look ([clear]).
  static Widget clearGlass(Widget child, {double radius = 999}) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 9, sigmaY: 9, tileMode: TileMode.clamp),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              // Neutral, mostly see-through: a whisper of light at the top,
              // a little shade at the bottom so the white icon reads on
              // light pictures too.
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x1FFFFFFF), Color(0x0DFFFFFF), Color(0x33000000)],
                stops: [0, .45, 1],
              ),
            ),
            child: DecoratedBox(
              // The rim: bright along the top, fading out round the sides.
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: const GradientBoxBorderLite(),
              ),
              child: child,
            ),
          ),
        ),
      );

  /// The frosted look, for anything that needs it (Glass, the goal pill).
  static Widget frosted(Widget child, {double radius = 999, bool strong = false, bool dark = false}) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5, tileMode: TileMode.clamp),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? const [Color(0x8C1A1A1A), Color(0x99101010), Color(0xA60A0A0A)]
                    : strong
                        ? const [Color(0x40FFFFFF), Color(0x24FFFFFF), Color(0x2EFFFFFF)]
                        : const [Color(0x2EFFFFFF), Color(0x18FFFFFF), Color(0x21FFFFFF)],
                stops: const [0, .5, 1],
              ),
              border: Border.all(color: dark ? const Color(0x1FFFFFFF) : const Color(0x38FFFFFF), width: .8),
            ),
            child: child,
          ),
        ),
      );
}

/// A round frosted button with only an icon (play, camera, arrow), for photos
/// and coloured cards.
class GlassButton extends StatelessWidget {
  const GlassButton({super.key, required this.icon, required this.label, this.onTap, this.size = 52});

  final String icon;

  /// Read out by screen readers: the button has no words of its own.
  final String label;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        semanticLabel: label,
        child: Glass(
          strong: true,
          child: SizedBox(width: size, height: size, child: Center(child: TIcon(icon, size: size * .38, color: Colors.white, stroke: 4.5))),
        ),
      );
}

/// One detail on a card: a small icon and General Sans text ("10 players",
/// "Sat 29 Nov, 4:00 pm"). Details are never pills.
class IconDetail extends StatelessWidget {
  const IconDetail(this.icon, this.text, {super.key, this.color = Tk.muted, this.size = 13});

  final String icon;
  final String text;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        TIcon(icon, size: size + 1, color: color, stroke: 4),
        const SizedBox(width: 5),
        Flexible(child: Text(text, style: TType.detail.copyWith(fontSize: size, color: color))),
      ]);
}

/// The one coloured-card layout used everywhere (challenges, events, skills,
/// the next Pep test): round photo or icon, small label, Clash title, then
/// details as icon and text. No pills and no chevrons; the whole card is the
/// button. [trailing] is for one frosted round action ([GlassButton]).
class AuraCard extends StatelessWidget {
  const AuraCard({
    super.key,
    required this.aura,
    required this.label,
    required this.title,
    this.image,
    this.icon,
    this.details = const [],
    this.sub,
    this.body,
    this.trailing,
    this.onTap,
    this.big = false,
    this.leading,
    this.roomy = false,
  });

  final Aura aura;
  final String label;
  final String title;

  /// Something else in the round place (a countdown ring, a drawn mark).
  final Widget? leading;

  /// A network photo (round). Falls back to [icon] in a frosted circle.
  final String? image;
  final String? icon;

  /// (icon, text) pairs.
  final List<(String, String)> details;

  /// A short line straight under the title, in the same column (Stage 7f:
  /// "Nothing stood out this time" lines up under "Dribble around 10").
  final String? sub;

  /// Anything extra under the details (a day strip, a short sentence).
  final Widget? body;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// The big version (challenge of the week, next Pep test): photo 88, title 26.
  final bool big;

  /// A little taller than the standard card (photo 72, more air above and
  /// below), for the skill in focus (owner: "increase the height slightly").
  /// Concept: ONE CARD, A FEW SIZES: a size step, not a new card.
  final bool roomy;

  @override
  Widget build(BuildContext context) {
    final photo = big ? 88.0 : (roomy ? 72.0 : 64.0);
    final round = leading != null ? SizedBox(width: photo, height: photo, child: leading) : ClipOval(
      child: SizedBox(
        width: photo,
        height: photo,
        child: image != null
            ? (image!.startsWith('assets/')
                ? Image.asset(image!, fit: BoxFit.cover)
                : Image.network(image!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Glass(child: Center(child: TIcon(icon ?? 'ball', size: photo * .42, color: Colors.white)))))
            : Glass(child: Center(child: TIcon(icon ?? 'ball', size: photo * .42, color: Colors.white))),
      ),
    );
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(label.toUpperCase(), style: TType.eyebrow.copyWith(color: aura.label)),
      const SizedBox(height: 4),
      Text(title, style: TType.cardTitle.copyWith(fontSize: big ? 26 : 20, color: Colors.white)),
      if (sub != null) ...[
        const SizedBox(height: 4),
        Text(sub!, style: TextStyle(fontSize: 14, height: 1.4, color: aura.detail)),
      ],
      if (details.isNotEmpty) ...[
        const SizedBox(height: 6),
        Wrap(spacing: 14, runSpacing: 6, children: [for (final d in details) IconDetail(d.$1, d.$2, color: aura.detail)]),
      ],
    ]);
    final card = Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: roomy ? 24 : 18),
      decoration: BoxDecoration(gradient: aura.gradient, borderRadius: BorderRadius.circular(Tk.rCard)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          round,
          const SizedBox(width: 14),
          Expanded(child: text),
          if (trailing != null && !big) ...[const SizedBox(width: 10), trailing!],
        ]),
        // The big card: who's in and how long stay under the title; the
        // action sits at the bottom right.
        if (big && trailing != null) ...[
          const SizedBox(height: 4),
          Align(alignment: Alignment.centerRight, child: trailing!),
        ],
        if (body != null) ...[const SizedBox(height: 14), DefaultTextStyle.merge(style: TextStyle(color: aura.detail), child: body!)],
      ]),
    );
    return Semantics(
      button: onTap != null,
      label: '$label. $title',
      child: onTap == null ? card : Pressable(onTap: onTap, child: card),
    );
  }
}

/// A dark pill row with a coloured icon and a name: the + sheet, a clip's
/// more menu, the New clip choices. One look for every "pick one" list.
class PillRow extends StatelessWidget {
  const PillRow({super.key, required this.icon, required this.title, required this.onTap, this.color, this.titleColor, this.sub, this.trailing, this.suggested = false});

  /// Pep suggests this one: a very thin glass edge in Pep's gradient (Stage 7c).
  final bool suggested;

  final String icon;
  final String title;
  final VoidCallback? onTap;

  /// A short second line (why it's suggested, or why it's not available).
  final String? sub;

  /// Something at the end, e.g. a "Suggested" chip.
  final Widget? trailing;

  /// Overrides the icon's job colour ([IconJobs]).
  final Color? color;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Semantics(
          button: true,
          label: [title, if (sub != null) sub!, if (suggested) 'Pep suggests this'].join('. '),
          excludeSemantics: true,
          child: Pressable(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: Tk.pillRow),
              padding: const EdgeInsets.fromLTRB(7, 7, 18, 7),
              decoration: suggested
                  ? ShapeDecoration(
                      color: Tk.pill,
                      shape: StadiumBorder(side: BorderSide(color: Tk.pep.withValues(alpha: .45), width: .8)),
                      shadows: [BoxShadow(color: Tk.pep.withValues(alpha: .18), blurRadius: 14, spreadRadius: -4)],
                    )
                  : BoxDecoration(color: Tk.pill, borderRadius: BorderRadius.circular(999)),
              child: Row(children: [
                IconTile(icon: icon, color: color, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(title, style: TType.rowTitle.copyWith(color: titleColor ?? Colors.white)),
                    if (sub != null) Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.3, color: Tk.muted)),
                  ]),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              ]),
            ),
          ),
        ),
      );
}

/// Two actions side by side as pills (Warm-up / Plan a game, Film now / From
/// your phone). The first is the main action (lime); the second is black
/// with a lime icon and text.
class ActionPills extends StatelessWidget {
  const ActionPills({super.key, required this.first, required this.second});

  final (String icon, String label, VoidCallback? onTap) first;
  final (String icon, String label, VoidCallback? onTap) second;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    Widget pill((String, String, VoidCallback?) x, bool main) => Expanded(
          child: Semantics(
            button: true,
            label: x.$2,
            excludeSemantics: true,
            child: Pressable(
              onTap: x.$3,
              child: Container(
                height: Tk.btnInCard + 4,
                decoration: BoxDecoration(color: main ? a.main : Tk.pill, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  TIcon(x.$1, size: 18, color: main ? a.on : a.main, stroke: 4.5),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(x.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TType.rowTitle.copyWith(fontSize: 15, color: main ? a.on : a.main)),
                  ),
                ]),
              ),
            ),
          ),
        );
    return Row(children: [pill(first, true), const SizedBox(width: 8), pill(second, false)]);
  }
}

/// A grey section link ("See all", "Schedule"). Never lime.
/// A pill with the current choice and a small chevron; tap it and the
/// choices drop down under it (Me › Videos: All videos, On your feed,
/// Portfolio). The open list is a dark card with a tick by the current one.
class Dropdown<V> extends StatefulWidget {
  const Dropdown({super.key, required this.options, required this.value, required this.onChanged});

  final Map<V, String> options;
  final V value;
  final ValueChanged<V> onChanged;

  @override
  State<Dropdown<V>> createState() => _DropdownState<V>();
}

class _DropdownState<V> extends State<Dropdown<V>> {
  Future<void> _open() async {
    final box = context.findRenderObject() as RenderBox;
    final at = box.localToGlobal(Offset(0, box.size.height + 6));
    final picked = await showGeneralDialog<V>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: const Color(0x4D000000),
      transitionDuration: Motion.of(context, Motion.component),
      transitionBuilder: (_, a, __, child) {
        final t = CurvedAnimation(parent: a, curve: Motion.emphasized, reverseCurve: Motion.leave);
        return FadeTransition(
          opacity: t,
          child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(t), alignment: Alignment.topLeft, child: child),
        );
      },
      pageBuilder: (ctx, _, __) => Stack(children: [
        Positioned(
          left: at.dx,
          top: at.dy,
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              width: 220,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF161616),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0x14FFFFFF)),
                boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 24, offset: Offset(0, 10))],
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final e in widget.options.entries)
                  Pressable(
                    onTap: () => Navigator.of(ctx).pop(e.key),
                    semanticLabel: e.value,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(color: e.key == widget.value ? Tk.field : null, borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        Expanded(child: Text(e.value, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink))),
                        if (e.key == widget.value) TIcon('check', size: 14, color: ctx.accent.main),
                      ]),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ]),
    );
    if (picked != null && picked != widget.value) widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: _open,
        semanticLabel: '${widget.options[widget.value]}. Change',
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
          decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.options[widget.value] ?? '', style: const TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Tk.ink)),
            const SizedBox(width: 8),
            const RotatedBox(quarterTurns: 1, child: TIcon('chevron', size: 11, color: Tk.muted)),
          ]),
        ),
      );
}

class SeeAll extends StatelessWidget {
  const SeeAll(this.label, {super.key, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        semanticLabel: label,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          // Links that open a page are lime (feedback: grey read as disabled).
          child: Text(label, style: TextStyle(fontFamily: TType.display, fontSize: 14, fontWeight: FontWeight.w500, color: context.accent.main)),
        ),
      );
}

// ───────────────────────────── chips

/// Chips where exactly one is picked, like tabs (Pitchside: Challenges ·
/// Near you · Opportunities; Pep tips: All · Skills · ...).
/// The picked chip is filled with the main colour; NO checkmark, because
/// nothing is being "ticked", you're just choosing what to look at.
/// Tapping the picked chip again keeps it picked (never an empty choice).
class SingleChips<V> extends StatelessWidget {
  const SingleChips({super.key, required this.options, required this.value, required this.onChanged, this.scroll = true});

  final Map<V, String> options;
  final V value;
  final ValueChanged<V> onChanged;

  /// Scroll sideways when they don't fit (true), or wrap onto more lines.
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final chips = [
      for (final e in options.entries)
        _Chip(label: e.value, selected: e.key == value, check: false, onTap: () => onChanged(e.key)),
    ];
    if (!scroll) return Wrap(spacing: 8, runSpacing: 8, children: chips);
    // Stage 7b: a few tabs fill the row, sharing its width equally; more
    // than three scroll sideways as before.
    if (options.length <= 3) {
      return Row(children: [
        for (final (i, c) in chips.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _Chip(label: c.label, selected: c.selected, check: false, onTap: c.onTap, fill: true)),
        ],
      ]);
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(children: [for (final c in chips) Padding(padding: const EdgeInsets.only(right: 8), child: c)]),
    );
  }
}

/// Chips where you can pick several (onboarding: positions, things you're good at).
/// Here a checkmark helps: it shows what you've ticked.
class MultiChips<V> extends StatelessWidget {
  const MultiChips({super.key, required this.options, required this.values, required this.onChanged});

  final Map<V, String> options;
  final Set<V> values;
  final ValueChanged<Set<V>> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in options.entries)
          _Chip(
            label: e.value,
            selected: values.contains(e.key),
            check: true,
            onTap: () {
              final next = {...values};
              next.contains(e.key) ? next.remove(e.key) : next.add(e.key);
              onChanged(next);
            },
          ),
      ]);
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.check, required this.onTap, this.fill = false});

  /// Sharing a row's width (a few tabs): the label shrinks to fit.
  final bool fill;

  final String label;
  final bool selected;
  final bool check;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    return Semantics(
      selected: selected,
      button: true,
      child: Pressable(
        // Stage 7f: picking ticks; the colour change sits in the component tier.
        onTap: () {
          if (!selected) Haptic.tick();
          onTap();
        },
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.component),
          curve: Motion.change,
          // Taller pills (feedback): easier to hit, and they grow with big text.
          constraints: const BoxConstraints(minHeight: Tk.btnSmall + 8),
          padding: EdgeInsets.symmetric(horizontal: fill ? 10 : 18, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? a.main : Tk.field,
            borderRadius: BorderRadius.circular(999),
            
          ),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (check && selected) ...[TIcon('check', size: 14, color: a.on, stroke: 5), const SizedBox(width: 6)],
            // Long labels wrap instead of running off a small phone (chips also sit in
            // sideways-scrolling rows, where Flexible can't be used).
            if (fill)
              Flexible(child: Text(label,
                textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
                // The header font (Stage 7b), like section titles.
                style: TextStyle(
                  fontFamily: TType.display,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: selected ? a.on : Tk.ink,
                )),
            )
            else
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 90),
              child: Text(label,
                textAlign: TextAlign.center,
                // The header font (Stage 7b), like section titles.
                style: TextStyle(
                  fontFamily: TType.display,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: selected ? a.on : Tk.ink,
                )),
            ),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────────── ratings (the "Rating system" board)

/// The compact band pill, one word: Low · Average · Good · Strong · Standout.
class BandPill extends StatelessWidget {
  const BandPill(this.band, {super.key});

  final Band band;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: band.bg(a), borderRadius: BorderRadius.circular(999)),
      child: Semantics(label: band.label, child: Text(band.word, style: TextStyle(fontFamily: TType.display, fontSize: 12.5, fontWeight: FontWeight.w600, color: band.fg(a)))),
    );
  }
}

/// Three dots: how sure Pep is. Filled dots use the main colour.
class ConfidenceDots extends StatelessWidget {
  const ConfidenceDots(this.confidence, {super.key, this.showLabel = true});

  final Confidence confidence;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    return Semantics(
      label: confidence.label,
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 3; i++)
          Container(
            width: 5,
            height: 5,
            margin: const EdgeInsets.only(right: 3),
            decoration: BoxDecoration(shape: BoxShape.circle, color: i < confidence.dots ? a.main : const Color(0xFF3A3D36)),
          ),
        if (showLabel) ...[
          const SizedBox(width: 3),
          Text(confidence.label, style: const TextStyle(fontSize: 11.5, color: Tk.faint)),
        ],
      ]),
    );
  }
}

/// ↑ Growing · → Steady · ↓ Dipping · New. Dipping is gold (watch out), never red.
class TrendTag extends StatelessWidget {
  const TrendTag(this.trend, {super.key});

  final Trend trend;

  @override
  Widget build(BuildContext context) {
    final c = switch (trend) {
      Trend.growing => context.accent.main,
      Trend.dipping => Tk.gold,
      _ => Tk.faint,
    };
    return Text(trend.label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c));
  }
}

/// One skill area on Me: name, band, the measured average, confidence and trend.
/// A skill we can't measure yet shows a calm state instead of a band.
class RatingRow extends StatelessWidget {
  const RatingRow({
    super.key,
    required this.name,
    this.band,
    this.average,
    this.confidence = Confidence.low,
    this.trend = Trend.fresh,
    this.state,
    this.keySkill = false,
    this.onTap,
  });

  final String name;
  final Band? band;

  /// The measured average in plain words ("22 wall passes in 30 s").
  final String? average;
  final Confidence confidence;
  final Trend trend;

  /// "Coming later", "Not seen yet", "Pep can't see this": used when [band] is null.
  final String? state;

  /// Key skill for this position: a small main-colour dot after the name.
  final bool keySkill;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final measured = band != null;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Row(children: [
              Flexible(
                child: Text(name,
                    style: TextStyle(
                        fontSize: 14, height: 1.3, fontWeight: measured ? FontWeight.w600 : FontWeight.w500, color: measured ? Tk.ink : Tk.faint)),
              ),
              if (keySkill)
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.only(left: 8),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: context.accent.main),
                ),
            ]),
          ),
          const SizedBox(width: 10),
          if (measured) BandPill(band!) else Text(state ?? 'Not seen yet', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF6E7368))),
        ]),
        if (measured) ...[
          if (average != null) ...[
            const SizedBox(height: 4),
            Text('Average: $average', style: const TextStyle(fontSize: 12.5, color: Tk.muted)),
          ],
          const SizedBox(height: 6),
          Row(children: [ConfidenceDots(confidence), const Spacer(), TrendTag(trend)]),
        ],
      ]),
    );
    return onTap == null ? row : Pressable(onTap: onTap, child: row);
  }
}

// ───────────────────────────── notes (the "Disclaimers" note)

/// The calm stone note for AI limits:
/// "Pep is an AI and can get things wrong..." Used wherever Pep's words or
/// ratings could be taken as final.
class InfoNote extends StatelessWidget {
  const InfoNote(this.text, {super.key});

  final String text;

  /// On full pages (BPage) the note sits fixed at the bottom as one quiet
  /// line instead of a box at the end of the list (feedback 8).
  static Widget footer(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 1), child: TIcon('info', size: 13, color: Tk.faint)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 11.5, height: 1.4, color: Tk.faint))),
        ]),
      );

  /// The standard wording, so it's the same everywhere.
  static const pep = 'Pep is an AI and can be wrong. Check big changes with your coach.';
  static const measured = 'Measured from your videos. A far, shaky or dark video can be off. Retests help.';

  @override
  Widget build(BuildContext context) => _Note(
        text: text,
        icon: 'info',
        iconColor: Tk.muted,
        textColor: Tk.muted,
        background: Tk.card,
        border: Tk.line,
      );
}

/// The gold safety note where you train: "Stop if anything hurts."
class SafetyNote extends StatelessWidget {
  const SafetyNote(this.text, {super.key, this.icon = 'hurt'});

  final String text;
  final String icon;

  static const training = "Stop if anything hurts. Pep can't see injuries, so rest and tell an adult or your coach.";
  static const drill = 'Warm up first. Stop if anything hurts, and tell an adult.';
  static const online =
      "Stay safe: never share your number, school or where you live. If anyone makes you feel uncomfortable, report them and tell an adult you trust.";

  @override
  Widget build(BuildContext context) => _Note(
        text: text,
        icon: icon,
        iconColor: Tk.gold,
        textColor: const Color(0xFFF0DFAE),
        background: Tk.goldTile,
        border: const Color(0xFF5A4512),
      );
}

class _Note extends StatelessWidget {
  const _Note({
    required this.text,
    required this.icon,
    required this.iconColor,
    required this.textColor,
    required this.background,
    required this.border,
  });

  final String text;
  final String icon;
  final Color iconColor;
  final Color textColor;
  final Color background;
  final Color border;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(Tk.rTile)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: TIcon(icon, size: 16, color: iconColor)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(fontSize: 12.5, height: 1.45, color: textColor))),
        ]),
      );
}

// ───────────────────────────── sheets and toasts

/// A half-screen sheet that slides up over the screen (canvas: the + sheet,
/// "More on a clip", "Move or skip a Pep session", filters...). The screen
/// stays visible behind, dimmed. A grabber at the top; swipe it down or tap
/// the dimmed screen to close. It's as tall as what's in it (never taller than
/// the screen), and changes save as you make them unless there's a button.
///
/// Concept: a *modal bottom sheet*. It keeps you in place (you can see where
/// you came from) for quick choices, where a new page would feel like leaving.
Future<T?> showEditSheet<T>(BuildContext context, {String? title, String? sub, required Widget child}) {
  return showSheet<T>(context, builder: (ctx) => EditSheet(title: title, sub: sub, child: child));
}

/// Open a sheet (Stage 7f): every sheet in the app comes through here.
Future<T?> showSheet<T>(BuildContext context, {required WidgetBuilder builder, Color barrier = const Color(0xB8000000)}) =>
    Navigator.of(context).push<T>(SheetRoute<T>(builder: builder, barrier: barrier));

/// A sheet that slides up from the bottom (Stage 7f). Tracka's own route,
/// so ONE number drives everything: how far up the sheet is (0 gone, 1 up).
/// The sheet's place and the dimming behind it both follow it, so when you
/// pull the sheet down with your finger the screen behind brightens with it.
///
///   Opening   up on a spring (fast start, soft landing, no bounce)
///   Dragging  follows your finger exactly, from anywhere on the sheet, and
///             from a list inside it once that list is at its top
///   Let go    past a third, or flicked: closes from where it is (ease-in,
///             quick); otherwise springs back up at your finger's speed
///   Closing   (tap outside, back, a button) the same quick ease-in
///
/// Concept: GESTURE-DRIVEN motion with a single source of truth (handbook
/// chapter 09, exercise 53). Reduced motion: it appears and goes at once.
class SheetRoute<T> extends PopupRoute<T> {
  SheetRoute({required this.builder, this.barrier = const Color(0xB8000000)});

  final WidgetBuilder builder;
  final Color barrier;

  @override
  Color? get barrierColor => barrier;

  // The dimming follows the sheet one-to-one (no curve of its own).
  @override
  Curve get barrierCurve => Curves.linear;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Close';

  @override
  Duration get transitionDuration => Motion.screen;

  @override
  Duration get reverseTransitionDuration => Motion.exit;

  bool get _reduced => navigator == null || Motion.reduced(navigator!.context);

  /// The number behind it all (0 gone, 1 up), for the drag.
  AnimationController get sheet => controller!;

  @override
  TickerFuture didPush() {
    final f = super.didPush();
    if (_reduced) {
      controller!.value = 1;
      return f;
    }
    // Up on a spring instead of a fixed-time slide.
    return controller!.animateWith(SpringSimulation(MotionSprings.settle, controller!.value, 1, 3.5, tolerance: const Tolerance(distance: .001, velocity: .01)));
  }

  @override
  bool didPop(T? result) {
    final popped = super.didPop(result);
    // Away from wherever it is now (mid-drag included), speeding up as it goes.
    if (_reduced) {
      controller!.value = 0;
    } else if (controller!.value > 0) {
      controller!.animateBack(0, duration: Motion.exit * controller!.value, curve: Motion.leave);
    }
    return popped;
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: _SheetDrag(route: this, child: Builder(builder: builder)),
      ),
    );
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      AnimatedBuilder(
        animation: animation,
        child: child,
        // Slid down by (1 - value) of its own height.
        builder: (_, child) => FractionalTranslation(translation: Offset(0, 1 - animation.value.clamp(0.0, 1.05)), child: child),
      );
}

/// The finger on a sheet: moves the route's one number.
class _SheetDrag extends StatefulWidget {
  const _SheetDrag({required this.route, required this.child});

  final SheetRoute<dynamic> route;
  final Widget child;

  @override
  State<_SheetDrag> createState() => _SheetDragState();
}

class _SheetDragState extends State<_SheetDrag> {
  AnimationController get _c => widget.route.sheet;
  double get _h => (context.size?.height ?? 400).clamp(1, double.infinity);
  bool _closing = false;

  void _drag(double dy) {
    if (_closing || !widget.route.isCurrent) return;
    _c.stop();
    final next = _c.value - dy / _h;
    // Pulling up past the top resists (a quarter as far), so it feels held.
    _c.value = next > 1 ? _c.value - dy / _h * .25 : next.clamp(0.0, 1.05);
  }

  void _release(double velocity) {
    if (_closing || !widget.route.isCurrent) return;
    if (_c.value < 2 / 3 || velocity > 700) {
      _closing = true;
      Navigator.of(context).pop();
      return;
    }
    if (_c.value == 1) return;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      // Back up on a spring, carrying the finger's speed (pixels → sheet heights).
      _c.animateWith(SpringSimulation(MotionSprings.settle, _c.value, 1, -velocity / _h));
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is OverscrollNotification && n.overscroll < 0 && n.dragDetails != null) {
      // At the top of the list and still pulling down: move the sheet instead.
      _drag(-n.overscroll);
    } else if (n is ScrollUpdateNotification && _c.value < 1 && n.dragDetails != null) {
      // Pushing back up while the sheet is pulled: the sheet goes up first.
      final d = n.scrollDelta ?? 0;
      if (d > 0) _drag(-d);
    } else if (n is ScrollEndNotification && _c.value < 1 && !_c.isAnimating) {
      _release(n.dragDetails?.velocity.pixelsPerSecond.dy ?? 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragUpdate: (d) => _drag(d.delta.dy),
        onVerticalDragEnd: (d) => _release(d.velocity.pixelsPerSecond.dy),
        child: NotificationListener<ScrollNotification>(onNotification: _onScroll, child: widget.child),
      );
}

class EditSheet extends StatelessWidget {
  const EditSheet({super.key, this.title, this.sub, required this.child});

  final String? title;
  final String? sub;
  final Widget child;

  /// The sheet's colour (canvas: #0B0B0B), a step off the black behind.
  static const colour = Color(0xFF0B0B0B);

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // Its own ScaffoldMessenger + Scaffold, so a toast shown from inside the
    // sheet appears on the sheet (not hidden behind it).
    return ScaffoldMessenger(
      child: Builder(
        builder: (context) => Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: Container(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .92),
            decoration: const BoxDecoration(color: colour, borderRadius: BorderRadius.vertical(top: Radius.circular(Tk.rSheet))),
            child: Material(
              type: MaterialType.transparency,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  Center(
                    child: Semantics(
                      button: true,
                      label: 'Close',
                      onTap: () => Navigator.of(context).maybePop(),
                      child: Container(width: 40, height: 5, decoration: BoxDecoration(color: const Color(0xFF2A2A2A), borderRadius: BorderRadius.circular(9))),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (title != null) ...[
                    Text(title!, style: const TextStyle(fontFamily: TType.display, fontSize: 22, fontWeight: FontWeight.w600, color: Tk.ink)),
                    if (sub != null) ...[const SizedBox(height: 4), Text(sub!, style: const TextStyle(fontSize: 13.5, height: 1.4, color: Tk.muted))],
                    const SizedBox(height: 16),
                  ],
                  child,
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The quiet ghost button at the bottom of a sheet ("Close", "Cancel").
class SheetClose extends StatelessWidget {
  const SheetClose(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Pressable(
          onTap: () => Navigator.of(context).maybePop(),
          semanticLabel: label,
          child: Container(
            height: Tk.btnMain,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Tk.pill, borderRadius: BorderRadius.circular(999)),
            child: Text(label, style: const TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Tk.ink)),
          ),
        ),
      );
}

/// A toast at the BOTTOM of the screen, above the tabs, for 4 seconds.
/// Use for "Saved", "Ama said yes", "Upload stopped". Never for errors that
/// need a decision: those get a [StateView] or a sheet.
/// [ok] false = something didn't work: a gold "watch out" icon instead of a check.
void showToast(BuildContext context, String title,
    {String? detail, String? actionLabel, VoidCallback? onAction, bool aboveTabs = true, bool ok = true}) {
  final a = context.accent;
  final messenger = ScaffoldMessenger.of(context);
  // Stage 7f: the toast in the new look, solid (never see-through, so it
  // reads over anything): a dark card with the page's rounded corners and a
  // hairline edge, a solid round badge (your colour for done, gold for a
  // warning), and the title in the header font like every card title.
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: Motion.toastStay,
      // The Scaffold already lifts a toast above the tab bar, so a small gap
      // is enough: it sits at the bottom like a normal toast.
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      backgroundColor: const Color(0xFF1C1C1C),
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tk.rCard),
        side: const BorderSide(color: Color(0x1FFFFFFF), width: .8),
      ),
      content: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(shape: BoxShape.circle, color: ok ? a.main : Tk.gold),
          alignment: Alignment.center,
          child: TIcon(ok ? 'check' : 'info', size: 18, color: ok ? a.on : Colors.black, stroke: 5),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontFamily: TType.display, fontSize: 15, fontWeight: FontWeight.w600, color: Tk.ink)),
            if (detail != null) ...[
              const SizedBox(height: 2),
              Text(detail, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w400, color: Tk.muted)),
            ],
          ]),
        ),
      ]),
      action: actionLabel == null ? null : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
    ));
}

// ───────────────────────────── failsafe states (the "Failsafe states" boards)

/// What a player sees when something went wrong or isn't ready:
/// say what happened in plain words, say their work is safe, give ONE next step.
class StateView extends StatelessWidget {
  const StateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.kind = StateKind.neutral,
    this.secondaryLabel,
    this.onSecondary,
    this.extra,
  });

  /// A line-pack icon name (see [TIcon]).
  final String icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final StateKind kind;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  /// Optional detail under the message (e.g. "why Pep couldn't read the clip").
  final Widget? extra;

  /// "That didn't work": something failed on our side. Work is safe; try again.
  factory StateView.error({required VoidCallback onRetry, VoidCallback? onReport}) => StateView(
        icon: 'info',
        kind: StateKind.watchOut,
        title: "That didn't work",
        message: 'Something went wrong on our side. Your videos and progress are safe. Try again in a moment.',
        actionLabel: 'Try again',
        onAction: onRetry,
        secondaryLabel: onReport == null ? null : 'Report a problem',
        onSecondary: onReport,
      );

  /// You're offline and there's nothing saved to show here.
  factory StateView.offline({required VoidCallback onRetry}) => StateView(
        icon: 'nosignal',
        title: "You're offline",
        message: "This needs the internet. Everything you've done is saved, and videos upload when you're back.",
        actionLabel: 'Try again',
        onAction: onRetry,
      );

  // Stage 7f: the same design as [EmptyState]. On a full screen it sits in
  // the middle; inside a list (no fixed height) it simply takes its own
  // height. (A list used to give it "infinite" room, and only the icon drew.)
  @override
  Widget build(BuildContext context) {
    final body = EmptyState(
      icon: icon,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      secondaryLabel: secondaryLabel,
      onSecondary: onSecondary,
      tone: kind,
      extra: extra,
    );
    return LayoutBuilder(
      builder: (ctx, box) => !box.hasBoundedHeight
          ? body
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: (box.maxHeight - 56).clamp(0, double.infinity)),
                child: Center(child: body),
              ),
            ),
    );
  }
}

/// An empty state (Stage 7f): what a player sees where there's nothing yet.
/// One recipe everywhere, so "empty" always looks deliberate, never broken:
///
///   a glass circle with the subject's icon, softly lit in its colour
///   a short title that says what will be here ("Your tests and drills")
///   one line on how it fills up, in plain words
///   ONE next step (a pill button), when there's something to do about it
///
/// No card around it (an empty card looks flat). [compact] for a small
/// section inside a page; the full size for a page or tab of its own.
///
/// Concept: an EMPTY STATE is the first thing a new player sees on most
/// screens, so it should teach and invite, not just report "nothing".
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
    this.tone = StateKind.neutral,
    this.compact = false,
    this.extra,
  });

  final String icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final StateKind tone;
  final bool compact;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final fg = switch (tone) {
      StateKind.neutral => Tk.inkSoft,
      StateKind.watchOut => Tk.gold,
      StateKind.pep => Tk.pep,
      StateKind.you => a.main,
    };
    final glow = switch (tone) {
      StateKind.neutral => a.main,
      StateKind.watchOut => Tk.gold,
      StateKind.pep => Tk.pep,
      StateKind.you => a.main,
    };
    final ring = compact ? 56.0 : 72.0;
    return Semantics(
      container: true,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 18 : 28, horizontal: 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // A soft light in the subject's colour behind the glass circle.
          SizedBox(
            width: ring + 40,
            height: ring + 24,
            child: Stack(alignment: Alignment.center, children: [
              Container(
                width: ring + 40,
                height: ring + 24,
                decoration: BoxDecoration(
                  gradient: RadialGradient(colors: [glow.withValues(alpha: .16), glow.withValues(alpha: 0)]),
                ),
              ),
              Container(
                width: ring,
                height: ring,
                alignment: Alignment.center,
                decoration: JobCircle.of(fg),
                child: TIcon(icon, size: ring * .42, color: JobCircle.on(fg), solid: true),
              ),
            ]),
          ),
          SizedBox(height: compact ? 10 : 14),
          Text(title,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: TType.display, fontSize: compact ? 17 : 21, fontWeight: FontWeight.w600, color: Tk.ink, height: 1.2)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Text(message, textAlign: TextAlign.center, style: TextStyle(fontSize: compact ? 13.5 : 14.5, height: 1.45, color: Tk.muted)),
          ),
          if (extra != null) ...[const SizedBox(height: 18), extra!],
          if (actionLabel != null && onAction != null) ...[
            SizedBox(height: compact ? 14 : 20),
            Pressable(
              onTap: onAction,
              semanticLabel: actionLabel,
              child: Container(
                height: compact ? 42 : 48,
                padding: const EdgeInsets.symmetric(horizontal: 22),
                decoration: BoxDecoration(color: a.main, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(actionLabel!, style: TextStyle(fontFamily: TType.display, fontSize: 15, fontWeight: FontWeight.w600, color: a.on)),
                ]),
              ),
            ),
          ],
          if (secondaryLabel != null && onSecondary != null) ...[
            const SizedBox(height: 6),
            Pressable(
              onTap: onSecondary,
              semanticLabel: secondaryLabel,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Text(secondaryLabel!, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Tk.inkSoft)),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

enum StateKind { neutral, watchOut, pep, you }

/// The quiet banner at the top of a screen while offline. The screen keeps
/// showing what's saved underneath.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(Tk.rTile)),
        child: const Row(children: [
          TIcon('nosignal', size: 16, color: Tk.stone),
          SizedBox(width: 10),
          Expanded(
            child: Text("You're offline. Showing what's saved. Videos upload when you're back.",
                style: TextStyle(fontSize: 13, color: Tk.inkSoft, height: 1.4)),
          ),
        ]),
      );
}

/// A grey shape where content will appear while it loads. Pulses slowly;
/// with reduce motion it stays still.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width = double.infinity, required this.height, this.radius = 12});

  final double width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.pulse);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.stop();
      _c.value = 0;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: FadeTransition(
          opacity: Tween(begin: 1.0, end: 0.55).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
          child: Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(widget.radius)),
          ),
        ),
      );
}

/// "Are you sure?" as a half sheet: what happens, a gold button to do it and
/// a quiet way out. Every delete, cancel or remove asks first.
Future<bool> confirmSheet(BuildContext context, {required String title, required String text, required String action, String keep = 'Keep it'}) async {
  final ok = await showEditSheet<bool>(
    context,
    title: title,
    child: Builder(
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(text, style: const TextStyle(fontSize: 14.5, height: 1.45, color: Tk.inkSoft)),
        const SizedBox(height: 16),
        Pressable(
          onTap: () => Navigator.of(ctx).pop(true),
          semanticLabel: action,
          child: Container(
            height: Tk.btnMain,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Tk.goldTile, borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0x66FFC21A))),
            child: Text(action, style: const TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Tk.gold)),
          ),
        ),
        SheetClose(keep),
      ]),
    ),
  );
  return ok == true;
}

/// A photo that slowly drifts and zooms, back and forth (the "Ken Burns"
/// effect), so a hero card feels alive. Still when motion is reduced.
class DriftingPhoto extends StatefulWidget {
  const DriftingPhoto({super.key, required this.child, this.seconds = 14});

  final Widget child;
  final int seconds;

  @override
  State<DriftingPhoto> createState() => _DriftingPhotoState();
}

class _DriftingPhotoState extends State<DriftingPhoto> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(seconds: widget.seconds));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) {
          final t = Curves.easeInOut.transform(_c.value);
          return Transform.scale(
            scale: 1.06 + .08 * t,
            alignment: Alignment(-.4 + .8 * t, -.2 + .3 * t),
            child: child,
          );
        },
        child: widget.child,
      );
}

// ───────────────────────────── entrances (the YesBut recipe)

/// Content arrives one piece after another: each card fades in and rises
/// 14 px, 35 ms after the one above (a STAGGER). It plays once when a screen
/// opens; anything built later (you scrolled down to it) just shows, so
/// scrolling never stutters. Same recipe as the YesBut app.
class FadeInUp extends StatefulWidget {
  const FadeInUp({super.key, required this.index, required this.child, this.rise = 14});

  final int index;
  final Widget child;
  final double rise;

  @override
  State<FadeInUp> createState() => _FadeInUpState();
}

class _FadeInUpState extends State<FadeInUp> with SingleTickerProviderStateMixin {
  // The wait is part of the animation (no timers): it starts at once, and
  // nothing moves until this item's turn.
  // Feedback 9: start a moment later (90 ms), once the page has settled in.
  // Stage 7b (felt laggy): no wait before the first item, a shorter stagger
  // and a shorter move, so a page is readable almost at once.
  late final int _wait = 20 * widget.index.clamp(0, 6);
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: _wait + 270));
  late final double _from = _wait / (_wait + 270);
  late final Animation<double> _move = CurvedAnimation(parent: _c, curve: Interval(_from, 1, curve: Motion.arrive));
  late final Animation<double> _fade = CurvedAnimation(parent: _c, curve: Interval(_from, _from + (1 - _from) * .6));

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  int? _visit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Opening the tab again replays the entrance (TabVisit counts visits).
    final v = TabVisit.of(context);
    // Round 5: lists fade in once, on first load. Coming back to a tab
    // shows it as you left it (no replay), which reads as calm, not busy.
    if (_visit != null && v != _visit) {
      _visit = v;
      return;
    }
    _visit = v;
    if (Motion.reduced(context) || EntranceScope.done(context)) _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Opacity(
          opacity: _fade.value,
          child: Transform.translate(offset: Offset(0, (1 - _move.value) * widget.rise), child: child),
        ),
        child: widget.child,
      );
}

/// Wraps each item in a [FadeInUp] with a growing delay (spacers stay as they are).
List<Widget> staggered(List<Widget> children, {int start = 0}) => [
      for (var i = 0; i < children.length; i++)
        children[i] is SizedBox ? children[i] : FadeInUp(index: start + i, child: children[i]),
    ];

/// One screen's entrance: after its first second, new items skip the fade.
class EntranceScope extends StatefulWidget {
  const EntranceScope({super.key, required this.child});

  final Widget child;

  static final _routeStart = Expando<DateTime>('entrance');

  static bool done(BuildContext context) {
    final s = context.getInheritedWidgetOfExactType<_EntranceData>();
    var start = s?.start;
    if (start == null) {
      final route = ModalRoute.of(context);
      if (route == null) return false;
      start = _routeStart[route] ??= DateTime.now();
    }
    return DateTime.now().difference(start).inMilliseconds > 1100;
  }

  @override
  State<EntranceScope> createState() => _EntranceScopeState();
}

class _EntranceScopeState extends State<EntranceScope> {
  final DateTime _start = DateTime.now();

  @override
  Widget build(BuildContext context) => _EntranceData(start: _start, child: widget.child);
}

class _EntranceData extends InheritedWidget {
  const _EntranceData({required this.start, required super.child});

  final DateTime start;

  @override
  bool updateShouldNotify(_EntranceData old) => old.start != start;
}

/// How many times this tab has been opened (the Shell bumps it), so its
/// cards can play their entrance again each time you come back.
class TabVisit extends InheritedWidget {
  const TabVisit({super.key, required this.visit, required super.child});

  final int visit;

  static int? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TabVisit>()?.visit;

  @override
  bool updateShouldNotify(TabVisit old) => old.visit != visit;
}

/// A big change checked twice, on a full screen (Stage 7b: deleting your
/// account, changing your goal). The page says what will happen; a tick
/// ("I understand…") switches the button on; the button then asks once more
/// in a short sheet. Close (×) at the top always backs out.
///
/// Why twice: a single tap on the wrong button shouldn't wipe an account or
/// rebuild Home. Two separate, deliberate actions make an accident unlikely
/// without making the change hard (handbook 09, exercise 39: CONFIRMATION
/// FRICTION, matched to how hard a change is to undo).
Future<bool> confirmTwice(
  BuildContext context, {
  required String eyebrow,
  required String title,
  required Widget body,
  required String tick,
  required String action,
  required String lastTitle,
  required String lastText,
  String keep = 'Keep things as they are',
  bool danger = false,
  // Stage 7f: false skips the second "are you sure?" (the tick is enough for
  // things that can be undone, like switching goal).
  bool askAgain = true,
}) async {
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _ConfirmTwicePage(
      eyebrow: eyebrow,
      title: title,
      body: body,
      tick: tick,
      action: action,
      lastTitle: lastTitle,
      lastText: lastText,
      keep: keep,
      danger: danger,
      askAgain: askAgain,
    ),
  ));
  return ok ?? false;
}

class _ConfirmTwicePage extends StatefulWidget {
  const _ConfirmTwicePage({
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.tick,
    required this.action,
    required this.lastTitle,
    this.askAgain = true,
    required this.lastText,
    required this.keep,
    required this.danger,
  });

  final String eyebrow;
  final String title;
  final Widget body;
  final String tick;
  final String action;
  final String lastTitle;
  final bool askAgain;
  final String lastText;
  final String keep;
  final bool danger;

  @override
  State<_ConfirmTwicePage> createState() => _ConfirmTwicePageState();
}

class _ConfirmTwicePageState extends State<_ConfirmTwicePage> {
  bool _ticked = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final colour = w.danger ? Tk.gold : context.accent.main;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(tooltip: 'Close', onPressed: () => Navigator.of(context).pop(false), icon: const TIcon('close', size: 18)),
      ),
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 20), children: [
              Text(w.eyebrow.toUpperCase(), style: TType.eyebrow.copyWith(color: colour)),
              const SizedBox(height: 6),
              Text(w.title, style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: 16),
              w.body,
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Semantics(
                checked: _ticked,
                child: Pressable(
                  onTap: () => setState(() => _ticked = !_ticked),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: _ticked ? colour : Colors.transparent,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: _ticked ? colour : Tk.muted, width: 1.6),
                        ),
                        child: _ticked ? const Center(child: TIcon('check', size: 14, color: Tk.bg, stroke: 5)) : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(w.tick, style: const TextStyle(fontSize: 14, height: 1.4, color: Tk.ink))),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                style: w.danger ? FilledButton.styleFrom(backgroundColor: Tk.gold, foregroundColor: Tk.bg) : null,
                onPressed: !_ticked
                    ? null
                    : () async {
                        final nav = Navigator.of(context);
                        final sure = !w.askAgain || await confirmSheet(context, title: w.lastTitle, text: w.lastText, action: w.action, keep: 'Go back');
                        if (sure) nav.pop(true);
                      },
                child: Text(w.action),
              ),
              TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(w.keep)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Opening a card as if the card itself grows into the page (Stage 7b), and
/// shrinks back into the card when you go back. Concept: a CONTAINER
/// TRANSFORM. The page is drawn full size from the start and shown through a
/// rounded window that grows from the card's place on screen to the whole
/// screen, so nothing inside the page has to resize while it moves.
///
/// Cards record where they were tapped ([remember]); [ExpandRoute.from] uses
/// that place if it's fresh, and an ordinary page slide otherwise. With
/// "reduce motion" on, the page just appears.
class ExpandRoute<T> extends PageRouteBuilder<T> {
  ExpandRoute({required Widget page, required Rect origin})
      : super(
          // Stage 7f: the "spatial" tier out, a little quicker back.
          transitionDuration: Motion.spatial,
          reverseTransitionDuration: Motion.screen,
          pageBuilder: (_, __, ___) => page,
          transitionsBuilder: (context, anim, _, child) {
            if (Motion.reduced(context)) return child;
            final curve = CurvedAnimation(parent: anim, curve: Motion.emphasized, reverseCurve: Motion.change);
            return AnimatedBuilder(
              animation: curve,
              child: child,
              builder: (context, page) {
                final t = curve.value;
                final full = Offset.zero & MediaQuery.sizeOf(context);
                return ClipPath(
                  clipper: _GrowClip(Rect.lerp(origin, full, t)!, Tk.rCard * (1 - t)),
                  // The page shows almost at once (by a fifth of the way),
                  // so you read where you're going while it grows.
                  child: Opacity(opacity: (t * 5).clamp(0, 1), child: page),
                );
              },
            );
          },
        );

  // Stage 7f: swipe from the left edge to go back, the page shrinking back
  // toward its card under your finger (like every other page's back swipe).
  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final moved = super.buildTransitions(context, animation, secondaryAnimation, child);
    if (Motion.reduced(context)) return moved;
    return Stack(children: [
      moved,
      Positioned(
        left: 0,
        top: 0,
        bottom: 0,
        width: 20,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: (_) => navigator?.didStartUserGesture(),
          onHorizontalDragUpdate: (d) {
            final w = MediaQuery.sizeOf(context).width;
            controller!.value = (controller!.value - d.delta.dx / w * 1.4).clamp(0.0, 1.0);
          },
          onHorizontalDragEnd: (d) => _endBack(d.velocity.pixelsPerSecond.dx),
          onHorizontalDragCancel: () => _endBack(0),
        ),
      ),
    ]);
  }

  void _endBack(double vx) {
    final c = controller!;
    final nav = navigator;
    if (vx > 500 || (vx > -300 && c.value < .6)) {
      // Going back: finish shrinking from here, then leave.
      nav?.pop();
      if (c.isAnimating) {
        c.animateBack(0, duration: Motion.exit, curve: Motion.arrive);
      }
    } else {
      c.animateTo(1, duration: Motion.component, curve: Motion.arrive);
    }
    if (c.isAnimating) {
      late AnimationStatusListener done;
      done = (_) {
        nav?.didStopUserGesture();
        c.removeStatusListener(done);
      };
      c.addStatusListener(done);
    } else {
      nav?.didStopUserGesture();
    }
  }

  static Rect? _origin;
  static DateTime? _at;

  /// A card was tapped here (global coordinates). Every [Pressable] calls
  /// this on tap; only [from] decides whether to use it.
  static void remember(BuildContext card) {
    final box = card.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return;
    _origin = box.localToGlobal(Offset.zero) & box.size;
    _at = DateTime.now();
  }

  /// The route for [page]: grown from the card just tapped, if it was a card
  /// (at least 96 x 64; a small link or button just slides the page in).
  static Route<T> from<T>(Widget page) {
    final o = _origin;
    final fresh = _at != null && DateTime.now().difference(_at!) < const Duration(milliseconds: 600);
    _origin = null;
    final card = o != null && o.width >= 96 && o.height >= 64;
    return fresh && card ? ExpandRoute<T>(page: page, origin: o) : MaterialPageRoute<T>(builder: (_) => page);
  }
}

/// Open [page] the Tracka way (Stage 7f): grown from the card you tapped,
/// or slid in from the side when it wasn't a card.
Future<T?> openPage<T>(BuildContext context, Widget page) => Navigator.of(context).push<T>(ExpandRoute.from<T>(page));

class _GrowClip extends CustomClipper<Path> {
  const _GrowClip(this.rect, this.radius);

  final Rect rect;
  final double radius;

  @override
  Path getClip(Size size) => Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));

  @override
  bool shouldReclip(_GrowClip old) => old.rect != rect || old.radius != radius;
}

/// A dropdown for a choice with many options (Stage 7b): one tidy field
/// that shows what's picked, opening a list in a sheet. Chips stay for two
/// or three options; long lists (areas, levels, regions) use this, so a
/// page isn't a wall of pills. Concept: PROGRESSIVE DISCLOSURE (handbook 09,
/// exercise 40).
class DropdownField<V> extends StatelessWidget {
  const DropdownField({super.key, required this.label, required this.options, required this.value, required this.onChanged});

  final String label;
  final Map<V, String> options;
  final V value;
  final ValueChanged<V> onChanged;

  @override
  Widget build(BuildContext context) => _FieldButton(
        label: label,
        shown: options[value] ?? '',
        onTap: () async {
          final picked = await showEditSheet<V>(
            context,
            title: label,
            child: Builder(
              builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
                for (final e in options.entries)
                  _OptionRow(text: e.value, on: e.key == value, onTap: () => Navigator.of(ctx).pop(e.key)),
              ]),
            ),
          );
          if (picked != null) onChanged(picked);
        },
      );
}

/// A dropdown where several can be picked (positions, age groups). Shows
/// "Any" when none are picked, the names when one or two are, and a count
/// beyond that.
class MultiDropdownField<V> extends StatelessWidget {
  const MultiDropdownField({super.key, required this.label, required this.options, required this.values, required this.onChanged, this.none = 'Any'});

  final String label;
  final Map<V, String> options;
  final Set<V> values;
  final ValueChanged<Set<V>> onChanged;
  final String none;

  @override
  Widget build(BuildContext context) {
    final names = [for (final e in options.entries) if (values.contains(e.key)) e.value];
    final shown = names.isEmpty ? none : (names.length <= 2 ? names.join(', ') : '${names.length} picked');
    return _FieldButton(
      label: label,
      shown: shown,
      onTap: () async {
        var next = {...values};
        final done = await showEditSheet<bool>(
          context,
          title: label,
          child: StatefulBuilder(
            builder: (ctx, set) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final e in options.entries)
                _OptionRow(
                  text: e.value,
                  on: next.contains(e.key),
                  multi: true,
                  onTap: () => set(() => next.contains(e.key) ? next.remove(e.key) : next.add(e.key)),
                ),
              const SizedBox(height: 10),
              FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Done')),
              TextButton(onPressed: () => set(() => next = {}), child: const Text('Clear')),
            ]),
          ),
        );
        if (done == true) onChanged(next);
      },
    );
  }
}

class _FieldButton extends StatelessWidget {
  const _FieldButton({required this.label, required this.shown, required this.onTap});

  final String label;
  final String shown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$label: $shown',
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 10, 16, 10),
            constraints: const BoxConstraints(minHeight: 56),
            decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(999)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(label, style: const TextStyle(fontSize: 11.5, color: Tk.muted)),
                  const SizedBox(height: 2),
                  Text(shown, maxLines: 1, overflow: TextOverflow.ellipsis, style: TType.rowTitle.copyWith(fontSize: 15, color: Tk.ink)),
                ]),
              ),
              const RotatedBox(quarterTurns: 1, child: TIcon('chevron', size: 12, color: Tk.muted)),
            ]),
          ),
        ),
      );
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.text, required this.on, required this.onTap, this.multi = false});

  final String text;
  final bool on;
  final bool multi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    return Semantics(
      selected: on,
      button: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tk.line))),
          child: Row(children: [
            Expanded(child: Text(text, style: TType.rowTitle.copyWith(fontSize: 15.5, color: on ? Tk.ink : Tk.inkSoft))),
            if (multi)
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: on ? a.main : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: on ? a.main : Tk.muted, width: 1.5),
                ),
                child: on ? Center(child: TIcon('check', size: 13, color: a.on, stroke: 5)) : null,
              )
            else if (on)
              TIcon('check', size: 16, color: a.main, stroke: 5),
          ]),
        ),
      ),
    );
  }
}

/// A thin light that runs once round a card's edge every ten seconds
/// (Stage 7c), on the one card with a next step (the pathway). Only the edge
/// moves, never the card, and nothing moves with "reduce motion" on.
class ShineBorder extends StatefulWidget {
  const ShineBorder({super.key, required this.child, this.radius = Tk.rCard, this.every = const Duration(seconds: 10)});

  final Widget child;
  final double radius;
  final Duration every;

  @override
  State<ShineBorder> createState() => _ShineBorderState();
}

class _ShineBorderState extends State<ShineBorder> with SingleTickerProviderStateMixin {
  // One loop = the run round the edge (first 22%), then a rest.
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.every);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: _ShinePainter(_c, context.accent.main, widget.radius),
        child: widget.child,
      );
}

class _ShinePainter extends CustomPainter {
  _ShinePainter(this.t, this.colour, this.radius) : super(repaint: t);

  final Animation<double> t;
  final Color colour;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    const run = .22;
    if (t.value > run) return;
    final p = t.value / run; // 0 → 1 round the edge
    final fade = (p < .15 ? p / .15 : (p > .85 ? (1 - p) / .15 : 1.0)).clamp(0.0, 1.0);
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect.deflate(.75), Radius.circular(radius));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..shader = SweepGradient(
        transform: GradientRotation(p * 2 * 3.14159265),
        colors: [colour.withValues(alpha: 0), colour.withValues(alpha: .9 * fade), colour.withValues(alpha: 0), colour.withValues(alpha: 0)],
        stops: const [0, .06, .14, 1],
      ).createShader(rect);
    canvas.drawRRect(rr, paint);
  }

  @override
  bool shouldRepaint(_ShinePainter old) => old.colour != colour;
}

/// A completion mark arriving (Stage 7f): the tick on "It's live", a badge,
/// a done state. It grows from 70% and fades in on the "spatial" tier with
/// a soft landing (no bounce), with an optional firm haptic. Reduced
/// motion: it's simply there.
class PopIn extends StatefulWidget {
  const PopIn({super.key, required this.child, this.haptic = false, this.delay = Duration.zero});

  final Widget child;
  final bool haptic;
  final Duration delay;

  @override
  State<PopIn> createState() => _PopInState();
}

class _PopInState extends State<PopIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.spatial);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
    if (widget.haptic) Haptic.success();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final t = Motion.emphasized.transform(_c.value);
          return Opacity(opacity: (_c.value * 2).clamp(0.0, 1.0), child: Transform.scale(scale: .7 + .3 * t, child: child));
        },
      );
}

/// Loading → content (Stage 7f): the skeleton fades out as the real content
/// fades in, in the "component" tier, instead of cutting over. Give it the
/// placeholder and, once it's there, the content.
class Reveal extends StatelessWidget {
  const Reveal({super.key, required this.loading, required this.skeleton, required this.child, this.contentKey = 'ready'});

  final bool loading;
  final Widget skeleton;
  final Widget child;

  /// What the content is: when it changes (a different top card), the old
  /// content fades into the new the same way.
  final String contentKey;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: Motion.of(context, Motion.component),
        switchInCurve: Motion.arrive,
        switchOutCurve: Motion.leave,
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, if (current != null) current]),
        child: loading ? KeyedSubtree(key: const ValueKey('loading'), child: skeleton) : KeyedSubtree(key: ValueKey('ready:$contentKey'), child: child),
      );
}

/// An item that arrives after the page is already showing (Stage 7f: a card
/// added by a goal or layout change). It opens up from nothing, so what's
/// below slides down instead of jumping, and fades in. Items there from the
/// start ([animate] false) just show.
class SettleIn extends StatefulWidget {
  const SettleIn({super.key, required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  State<SettleIn> createState() => _SettleInState();
}

class _SettleInState extends State<SettleIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.screen, value: widget.animate ? 0 : 1);
  late final Animation<double> _size = CurvedAnimation(parent: _c, curve: Motion.emphasized);
  late final Animation<double> _fade = CurvedAnimation(parent: _c, curve: const Interval(.3, 1, curve: Curves.easeOut));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.value < 1 && !_c.isAnimating) {
      if (Motion.reduced(context)) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  // Always the same tree, so the item is never rebuilt from scratch when
  // its arrival ends (a reel would restart).
  Widget build(BuildContext context) =>
      SizeTransition(sizeFactor: _size, axisAlignment: -1, child: FadeTransition(opacity: _fade, child: widget.child));
}

/// A photo from the server (Stage 7f): it fades in when it arrives instead
/// of popping in, and small ones are decoded small ([decodeWidth], in
/// pixels), so a list of thumbnails and avatars doesn't hold full-size
/// pictures in memory on an ordinary phone.
///
/// Concept: DECODE TO DISPLAY SIZE. A 1080-wide photo shown 120 wide still
/// costs 1080-wide memory unless you ask the decoder for less (cacheWidth).
Widget netImage(String url, {BoxFit? fit, double? width, double? height, int? decodeWidth, ImageErrorWidgetBuilder? errorBuilder}) => Image.network(
      url,
      fit: fit,
      width: width,
      height: height,
      cacheWidth: decodeWidth,
      errorBuilder: errorBuilder,
      frameBuilder: (context, child, frame, sync) => sync
          ? child
          : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: Motion.of(context, Motion.component), curve: Motion.arrive, child: child),
    );

/// Restrained parallax for a card's photo (Stage 7f): as the page scrolls,
/// the photo inside the card drifts a little slower than the card, so the
/// card feels like a window onto a picture. At most 8% of the card's height
/// either way; none with reduced motion, and none sideways (a carousel
/// moves the whole card).
///
/// Concept: PARALLAX through a [Flow]. The delegate repaints when the page
/// scrolls but never rebuilds or re-lays-out anything, so it's cheap (only
/// a transform changes). This is Flutter's own parallax recipe.
class Parallax extends StatelessWidget {
  const Parallax({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final page = Scrollable.maybeOf(context, axis: Axis.vertical);
    if (page == null || Motion.reduced(context)) return child;
    return Flow(
      delegate: _ParallaxFlow(page: page.position, item: context),
      clipBehavior: Clip.hardEdge,
      children: [child],
    );
  }
}

class _ParallaxFlow extends FlowDelegate {
  _ParallaxFlow({required this.page, required this.item}) : super(repaint: page);

  final ScrollPosition page;
  final BuildContext item;

  /// The photo is this much taller than the card, so it has room to drift.
  static const _extra = 1.16;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints c) => BoxConstraints.tightFor(width: c.maxWidth, height: c.maxHeight * _extra);

  @override
  void paintChildren(FlowPaintingContext context) {
    final box = item.findRenderObject() as RenderBox?;
    final view = page.context.notificationContext?.findRenderObject() as RenderBox?;
    if (box == null || view == null || !box.attached || !view.attached || !box.hasSize) {
      context.paintChild(0);
      return;
    }
    // Where the card's middle is on screen: -1 top, 0 middle, 1 bottom.
    final mid = box.localToGlobal(box.size.center(Offset.zero), ancestor: view).dy;
    final t = ((mid / view.size.height) * 2 - 1).clamp(-1.0, 1.0);
    final room = context.size.height * (_extra - 1);
    // Centred photo, shifted up to half the spare room either way.
    final dy = -room / 2 - t * room / 2;
    context.paintChild(0, transform: Matrix4.translationValues(0, dy, 0));
  }

  @override
  bool shouldRepaint(_ParallaxFlow old) => old.page != page || old.item != item;
}

/// True when a whole page has been opened on top of this one (Stage 7f).
/// A sheet, menu or dialog on top doesn't count: video behind it keeps
/// playing (the brief: don't interrupt playback without need).
///
/// How: a page links its animation to the page under it (that page's
/// "secondary animation"); sheets and dialogs don't. So the page under a
/// sheet still has the always-dismissed placeholder there.
bool coveredByPage(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null || route.isCurrent) return false;
  final second = route.secondaryAnimation;
  final parent = second is ProxyAnimation ? second.parent : second;
  return parent != null && parent != kAlwaysDismissedAnimation;
}

/// A fraction (0-1) that moves to its new value instead of jumping
/// (Stage 7f): progress rings and result bars. [fromZero] fills it up from
/// empty the first time it shows (rings); otherwise it only moves when the
/// real value changes. Reduced motion: it's just there.
class GrowTo extends StatelessWidget {
  const GrowTo({super.key, required this.value, required this.builder, this.fromZero = false});

  final double value;
  final bool fromZero;
  final Widget Function(BuildContext context, double value) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: fromZero ? 0 : value, end: value),
        duration: Motion.of(context, Motion.fill),
        curve: Motion.arrive,
        builder: (context, v, _) => builder(context, v),
      );
}


/// The full-width button at the bottom of a coloured card ("Film your go",
/// "Check it out"): a soft white pill, the whole width of the card.
class WideCardButton extends StatelessWidget {
  const WideCardButton(this.text, {super.key, required this.onTap, this.icon});

  final String text;
  final String? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        semanticLabel: text,
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[TIcon(icon!, size: 18, color: Colors.white), const SizedBox(width: 8)],
            Text(text, style: const TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
          ]),
        ),
      );
}


/// A hairline rim that's brightest at the top and fades round the sides
/// (Stage 7g, clear glass). Flutter's [Border] is one colour all round, so
/// this paints the rounded outline with a vertical gradient instead.
class GradientBoxBorderLite extends BoxBorder {
  const GradientBoxBorderLite({this.width = .8});

  final double width;

  @override
  BorderSide get top => BorderSide.none;
  @override
  BorderSide get bottom => BorderSide.none;
  @override
  bool get isUniform => true;
  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(width);
  @override
  ShapeBorder scale(double t) => GradientBoxBorderLite(width: width * t);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection, BoxShape shape = BoxShape.rectangle, BorderRadius? borderRadius}) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x66FFFFFF), Color(0x14FFFFFF), Color(0x0AFFFFFF)],
        stops: [0, .5, 1],
      ).createShader(rect);
    final r = rect.deflate(width / 2);
    if (shape == BoxShape.circle) {
      canvas.drawCircle(r.center, r.shortestSide / 2, paint);
    } else {
      canvas.drawRRect((borderRadius ?? BorderRadius.zero).toRRect(r), paint);
    }
  }
}
