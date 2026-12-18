import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'ds.dart';
import 'tracka_switch.dart';
import 'pep.dart';

/// The canvas's building blocks, one widget each, with the board's numbers.
///
/// Concept: a design system is a small set of parts used everywhere. The
/// canvas builds every screen from the same few (tracka.css): `.lab`
/// section labels, `.note` small grey text, `.pepnote` Pep's purple notes,
/// `.cta` the big round button, cards #111 with a #222 edge, dashed boxes
/// for "nothing here yet". Copying those parts exactly is what makes the app
/// look like the design; each screen then only arranges them.
/// See docs/handbook/09-mobile-and-web-apps.md, "Design systems".

/// Small grey text (canvas `.note`).
const bNote = TextStyle(fontSize: 12, height: 1.45, color: Tk.muted);

/// A screen's title block: eyebrow (main colour or Pep purple) over a big title.
class BHead extends StatelessWidget {
  const BHead({super.key, this.eyebrow, required this.title, this.eyebrowColor, this.size = 30, this.sub});

  final String? eyebrow;
  final String title;
  final Color? eyebrowColor;
  final double size;
  final String? sub;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        // Canvas .v-lab: a small uppercase label in grey (or Pep's violet) over the title.
        if (eyebrow != null) Text(eyebrow!.toUpperCase(), style: TType.eyebrow.copyWith(color: eyebrowColor ?? Tk.faint)),
        if (eyebrow != null) const SizedBox(height: 4),
        Text(title, style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontSize: size, height: 1.1)),
        if (sub != null) ...[const SizedBox(height: 3), Text(sub!, style: bNote.copyWith(fontSize: 13))],
      ]);
}

/// A section label with an optional note or link on the right (canvas `.lab`).
class BLab extends StatelessWidget {
  const BLab(this.text, {super.key, this.note, this.link, this.onLink, this.sub, this.list = false});

  final String text;

  /// Over a list of rows (Settings, Edit profile, Sessions…): small grey
  /// capitals, like the skill groups on Me (round 10, owner: "the grey and
  /// small works, keep it consistent where there are lists").
  final bool list;
  final String? note;

  /// A short line under the title (Stage 7f: "Picked from your goal and
  /// your latest videos" sits here, outside the card, not inside it).
  final String? sub;
  final String? link;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) {
    if (list) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 0),
        child: Row(children: [
          Expanded(child: Text(text.toUpperCase(), style: TType.eyebrow)),
          if (link != null) SeeAll(link!, onTap: onLink ?? () {}),
        ]),
      );
    }
    final row = Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      // Canvas .v-sec: a white Clash title; a lime link on the right that opens the page.
      Expanded(child: Text(text, style: const TextStyle(fontFamily: TType.display, fontSize: 18, fontWeight: FontWeight.w600, color: Tk.ink))),
      // The note sits at the right edge, however short it is.
      if (note != null) Flexible(child: Align(alignment: Alignment.centerRight, child: Text(note!, textAlign: TextAlign.right, style: bNote))),
      if (link != null) SeeAll(link!, onTap: onLink ?? () {}),
    ]);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: sub == null
          ? row
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [row, const SizedBox(height: 2), Text(sub!, style: bNote)]),
    );
  }
}

/// A card (#0F0F0F, corners 28).
class BCard extends StatelessWidget {
  const BCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Panel(padding: padding, onTap: onTap, child: child);
}

/// A dashed box: something that will fill in later.
class BDashed extends StatelessWidget {
  const BDashed({super.key, required this.child, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 18)});

  final Widget child;
  final EdgeInsets padding;

  // Empty and "coming later" spots: a quiet grey block, faded. No dotted
  // outline (feedback: it read as unfinished).
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: .7,
        child: Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(20)),
          child: child,
        ),
      );
}

/// "Nothing here yet": one short grey line where a list would be.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});

  final String text;

  // Just grey words, no card (feedback: an empty card looks flat).
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Text(text, style: const TextStyle(fontSize: 14.5, color: Tk.faint)),
      );
}

/// Pep's note: a violet aura card (Pep's colour) with his face, a line and his words.
class BPepNote extends StatelessWidget {
  const BPepNote({super.key, required this.mood, this.title, required this.text, this.onTap, this.chip, this.dark = false});

  final PepMood mood;
  final String? title;
  final String text;
  final VoidCallback? onTap;
  final String? chip;

  /// The dark card (Tk.card) with only Pep's eye, his words and the button in
  /// his purple. For a page that already has a violet card above it (My
  /// focus), so two big violet blocks never stack (owner, Stage 7h).
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? Tk.pep : Colors.white;
    final box = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: dark
          ? BoxDecoration(color: Tk.card, borderRadius: BorderRadius.circular(Tk.rCard))
          : BoxDecoration(gradient: Aura.pep.gradient, borderRadius: BorderRadius.circular(Tk.rCard)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: PepFace(mood, size: 24, color: ink)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) ...[
                Text(title!, style: TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: ink)),
                const SizedBox(height: 2),
              ],
              Text(text, style: TextStyle(fontSize: 14, height: 1.45, color: dark ? Tk.pep : const Color(0xFFEDE6FF))),
            ]),
          ),
        ]),
        // The action as a full-width button inside the card, like "Film your
        // go" on the challenge card (Stage 7c), not a small chip.
        if (chip != null) ...[
          const SizedBox(height: 14),
          Container(
            height: 52,
            alignment: Alignment.center,
            decoration: dark
                ? BoxDecoration(gradient: Aura.pep.gradient, borderRadius: BorderRadius.circular(999))
                : BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(999)),
            child: Text(chip!, style: const TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
          ),
        ],
      ]),
    );
    return onTap == null ? box : Pressable(onTap: onTap, child: box);
  }
}

/// A small rounded label (canvas `.chip`).
class BChip extends StatelessWidget {
  const BChip(this.text, {super.key, required this.color, required this.background, this.caps = false});

  final String text;
  final Color color;
  final Color background;
  final bool caps;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: caps ? 9 : 10, vertical: caps ? 3 : 5),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
        child: Text(caps ? text.toUpperCase() : text,
            style: TextStyle(fontSize: caps ? 10.5 : 12, fontWeight: caps ? FontWeight.w600 : FontWeight.w600, letterSpacing: caps ? .6 : 0, color: color)),
      );
}

/// The round button at the top of a screen (settings, bell, share).
/// [count] puts a small number on it (the bell): hidden at 0, "9+" from 10.
class BRoundButton extends StatefulWidget {
  const BRoundButton({super.key, required this.icon, required this.label, required this.onTap, this.dot = false, this.count = 0, this.glass = false, this.colour});

  final String icon;

  /// The icon's colour when it isn't white (a saved bookmark is gold, as on Pitchside).
  final Color? colour;
  final String label;
  final VoidCallback onTap;

  /// A plain dot when there's something new but no number to show.
  final bool dot;
  final int count;

  /// On a photo or a coloured card: frosted glass instead of the dark fill.
  final bool glass;

  @override
  State<BRoundButton> createState() => _BRoundButtonState();
}

/// Each functional icon does a small move that says what it does (Stage 7c):
/// the gear turns, the bookmark floats up, the bell rings, share lifts off,
/// search zooms in, back nudges back. Concept: MICRO-INTERACTIONS, short
/// (under 400 ms) and skipped when "reduce motion" is on (handbook 09).
class _BRoundButtonState extends State<BRoundButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  /// Held down: the glass looks pressed in (brighter, with an inner shadow).
  bool _held = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _move(Widget icon) => AnimatedBuilder(
        animation: _c,
        child: icon,
        builder: (_, child) {
          // Every move goes out and comes back, so the icon always ends as it
          // started (Stage 7c: the gear used to stay turned).
          final bump = math.sin(_c.value * math.pi); // 0 → 1 → 0
          return switch (widget.icon) {
            // Customise (sliders): the two knobs swap sides and back.
            'settings' => Transform(alignment: Alignment.center, transform: Matrix4.diagonal3Values(math.cos(_c.value * 2 * math.pi), 1, 1), child: child),
            'gear' => Transform.rotate(angle: bump * math.pi / 3, child: child),
            'bookmark' || 'saved' => Transform.translate(offset: Offset(0, -5 * bump), child: child),
            'bell' => Transform.rotate(angle: math.sin(_c.value * math.pi * 4) * .35 * (1 - _c.value), child: child),
            'share' => Transform.translate(offset: Offset(3 * bump, -4 * bump), child: child),
            'search' => Transform.scale(scale: 1 + .25 * bump, child: child),
            'back' => Transform.translate(offset: Offset(-4 * bump, 0), child: child),
            'turn' => Transform.rotate(angle: Motion.change.transform(_c.value) * 2 * math.pi, child: child),
            _ => Transform.scale(scale: 1 + .12 * bump, child: child),
          };
        },
      );

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final icon = w.icon;
    final label = w.label;
    final count = w.count;
    final dot = w.dot;
    final face = Listener(
      onPointerDown: (_) => setState(() => _held = true),
      onPointerUp: (_) => setState(() => _held = false),
      onPointerCancel: (_) => setState(() => _held = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _held ? const Color(0x1FFFFFFF) : Colors.transparent,
          boxShadow: _held ? const [BoxShadow(color: Color(0x66000000), blurRadius: 6, spreadRadius: -2, offset: Offset(0, 2))] : null,
        ),
        child: Center(child: _move(TIcon(icon, size: 18, color: w.colour ?? Tk.ink))),
      ),
    );
    // Its own node for screen readers (container), so it's never merged
    // with the title beside it ("Pitchside, Saved posts").
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: () {
          if (!Motion.reduced(context)) _c.forward(from: 0);
          w.onTap();
        },
        child: Stack(clipBehavior: Clip.none, children: [
          // Round 10: the page's own buttons are dark smoked glass with a
          // slight blur; on a photo or colour card (glass: true) white frost.
          Glass(dark: !w.glass, strong: w.glass, child: face),
          if (count > 0)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                constraints: const BoxConstraints(minWidth: 20),
                height: 20,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: context.accent.main, borderRadius: BorderRadius.circular(999), border: Border.all(color: Tk.bg, width: 2)),
                child: Text(count > 9 ? '9+' : '$count', style: TextStyle(fontFamily: TType.display, fontSize: 10.5, fontWeight: FontWeight.w600, color: context.accent.on)),
              ),
            )
          else if (dot)
            Positioned(
              right: 1,
              top: 1,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(shape: BoxShape.circle, color: context.accent.main, border: Border.all(color: Tk.bg, width: 2)),
              ),
            ),
        ]),
      ),
    );
  }
}

/// The big round button (canvas `.cta`): main colour, or ghost.
class BCta extends StatelessWidget {
  const BCta(this.label, {super.key, required this.onTap, this.ghost = false, this.height = Tk.btnMain, this.icon});

  final String label;
  final VoidCallback? onTap;
  final bool ghost;
  final double height;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final fg = ghost ? Tk.ink : a.on;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Pressable(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .4 : 1,
          // Stage 7f: no `alignment` here. A Container with an alignment
          // grows to all the room it's given, so in a page's bottom bar (a
          // loose box the height of the screen) the button filled the
          // whole screen. Its own height, centred, instead.
          child: Container(
            constraints: BoxConstraints(minHeight: height),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            decoration: BoxDecoration(
              color: ghost ? Tk.pill : a.main,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Center(
              heightFactor: 1,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[TIcon(icon!, size: 16, color: fg), const SizedBox(width: 8)],
                Flexible(
                  child: Text(label,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: TType.display, fontSize: height < Tk.btnMain ? 15 : 16, fontWeight: FontWeight.w600, color: fg)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A list row: a coloured tile, a title and a note, and something on the right.
class BRow extends StatelessWidget {
  const BRow({
    super.key,
    required this.icon,
    required this.title,
    this.sub,
    this.tile = 38,
    this.iconColor,
    this.tileColor,
    this.trailing,
    this.onTap,
    this.divider = true,
    this.titleSize = 14.5,
    this.leading,
    this.round = false,
      this.value,
    this.chevron = false,
  });

  /// A round tile with an outline (Sessions: coming up) instead of a square one.
  final bool round;

  /// Something else in the tile (the colour wheel in Settings).
  final Widget? leading;

  final String icon;
  final String title;
  final String? sub;
  final double tile;
  final Color? iconColor;
  final Color? tileColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool divider;
  final double titleSize;

  /// Muted text on the right (Settings: "Lime", "Quiet 9 pm").
  final String? value;

  /// A small chevron at the end: this row opens a page.
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      // Round 6 (option E): lists have no lines; space and section titles
      // group the rows. [divider] is kept so callers needn't change.
      decoration: null,
      child: Row(children: [
        if (leading != null)
          Container(
            width: tile,
            height: tile,
            alignment: Alignment.center,
            decoration: round
                ? BoxDecoration(
                    shape: BoxShape.circle,
                    color: tileColor,
                    border: tileColor == null ? Border.all(color: const Color(0xFF333333), width: 2) : null,
                  )
                : (tileColor == null ? JobCircle.of(Tk.grey) : BoxDecoration(color: tileColor, shape: BoxShape.circle)),
            child: leading,
          )
        else
          IconTile(icon: icon, color: iconColor, size: tile),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontFamily: TType.display, fontSize: titleSize + .5, fontWeight: FontWeight.w600, color: Tk.ink)),
            if (sub != null) ...[const SizedBox(height: 2), Text(sub!, style: bNote)],
          ]),
        ),
        // Round 5: rows that open a page don't preview what's inside.
        if (value != null && onTap == null) ...[
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(value!, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, color: Tk.muted)),
          ),
        ],
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        if (chevron) ...[const SizedBox(width: 8), const TIcon('chevron', size: 12, color: Tk.faint)],
      ]),
    );
    return onTap == null ? row : Pressable(onTap: onTap, child: row);
  }
}

/// A picture tile: photo (or a dark placeholder), dark fade at the bottom.
class BThumb extends StatelessWidget {
  const BThumb({super.key, this.url, required this.height, this.radius = Tk.rClip, this.children = const []});

  final String? url;
  final double height;
  final double radius;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(fit: StackFit.expand, children: [
            if (url != null)
              Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF1A1D16)))
            else
              const DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1F2618), Color(0xFF0E120B)])),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [.4, 1], colors: [Color(0x0D000000), Color(0xCC000000)]),
              ),
            ),
            ...children,
          ]),
        ),
      );
}

/// Four main colours in one dot (Settings › Main colour).
class BColourWheel extends StatelessWidget {
  const BColourWheel({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size, child: CustomPaint(painter: _WheelPainter()));
}

class _WheelPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const colours = [Color(0xFFE5FF00), Color(0xFF1A8CFF), Color(0xFFFF1AA6), Color(0xFF00E5FF)];
    final r = Offset.zero & size;
    for (var i = 0; i < 4; i++) {
      canvas.drawArc(r, -1.5708 + i * 1.5708, 1.5708, true, Paint()..color = colours[i]);
    }
  }

  @override
  bool shouldRepaint(_WheelPainter old) => false;
}

/// A page under a tab (canvas: Reviews, Your schedule, Health…): a round
/// back button with an optional note on the right, the eyebrow ("Pep"),
/// a big title and a short line, then the content, 18 apart.
class BPage extends StatelessWidget {
  const BPage({
    super.key,
    this.eyebrow,
    this.eyebrowColor,
    this.title,
    this.sub,
    this.topNote,
    required this.children,
    this.bottom,
    this.gap = 18,
    this.actions = const [],
  });

  /// Round buttons at the top right (share, more), beside the back button.
  final List<Widget> actions;

  final String? eyebrow;
  final Color? eyebrowColor;
  final String? title;
  final String? sub;
  final String? topNote;
  final List<Widget> children;
  final Widget? bottom;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[
      Row(children: [
        Semantics(
          button: true,
          label: 'Back',
          excludeSemantics: true,
          // The one inner-page template (Round 3): a glass back button like
          // every other round button, actions on the right, then a small
          // coloured eyebrow, a big title, one line, the sections, and the
          // main action pinned at the bottom.
          child: Pressable(
            onTap: () => Navigator.of(context).maybePop(),
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: GlassCircle.decoration,
              child: const TIcon('back', size: 18, color: Tk.ink),
            ),
          ),
        ),
        const Spacer(),
        if (topNote != null) Text(topNote!, style: bNote),
        for (final a in actions) ...[const SizedBox(width: 8), a],
      ]),
      if (title != null)
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (eyebrow != null) ...[
            Text(eyebrow!.toUpperCase(), style: TType.eyebrow.copyWith(color: eyebrowColor ?? context.accent.main)),
            const SizedBox(height: 6),
          ],
          Text(title!, style: Theme.of(context).textTheme.headlineLarge),
          if (sub != null) ...[const SizedBox(height: 6), Text(sub!, style: bNote.copyWith(fontSize: 13.5, height: 1.45))],
        ]),
      ...children.where((w) => w is! InfoNote),
    ];
    // Stage 7c: the small notes that used to sit fixed at the bottom of a
    // page ("Pep counts your try...") are left out for now.
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            // Each piece arrives in turn (staggered), like YesBut.
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
              for (final (i, w) in items.indexed) ...[if (i > 0) SizedBox(height: i == 1 ? 14 : gap), FadeInUp(index: i, child: w)],
            ]),
          ),
          if (bottom != null) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), child: bottom),
        ]),
      ),
    );
  }
}

/// A coloured block in a day (canvas: Your schedule): tinted background,
/// a 3 px edge in the thing's colour, title, time.
class BBlock extends StatelessWidget {
  const BBlock({super.key, required this.title, this.sub, required this.edge, required this.fill, this.onTap, this.done = false, this.faded = false});

  final String title;
  final String? sub;
  final Color edge;
  final Color fill;
  final VoidCallback? onTap;
  final bool done;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final box = Opacity(
      opacity: faded ? .4 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(16),
          border: Border(left: BorderSide(color: edge, width: 4)),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(
                    fontFamily: TType.display,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Tk.ink,
                    decoration: done ? TextDecoration.lineThrough : null,
                    decorationColor: Tk.muted,
                  )),
              if (sub != null && sub!.isNotEmpty) Text(sub!, style: const TextStyle(fontSize: 12, color: Tk.muted)),
            ]),
          ),
          if (done) TIcon('check', size: 14, color: context.accent.main, stroke: 6) else if (onTap != null) const TIcon('chevron', size: 12, color: Tk.faint),
        ]),
      ),
    );
    return onTap == null ? box : Pressable(onTap: onTap, child: box);
  }
}

/// A small dark chip with an icon ("+ School", "Team training").
class BGhostChip extends StatelessWidget {
  const BGhostChip({super.key, required this.icon, required this.label, required this.onTap});

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: Tk.btnSmall),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: Tk.pill, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            TIcon(icon, size: 14, color: Tk.ink),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: Tk.ink)),
          ]),
        ),
      );
}

/// A segmented choice in a dark pill (canvas `.seg`): the picked one fills
/// with your main colour.
class BSeg<V> extends StatelessWidget {
  const BSeg({super.key, required this.options, required this.value, required this.onChanged});

  final Map<V, String> options;
  final V value;
  final ValueChanged<V> onChanged;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    // Feedback 9: separate pills with a gap, not one joined bar.
    return Row(children: [
      for (final (i, e) in options.entries.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            button: true,
            selected: e.key == value,
            label: e.value,
            excludeSemantics: true,
            child: Pressable(
              onTap: () => onChanged(e.key),
              child: AnimatedContainer(
                duration: Motion.of(context, Motion.select),
                curve: Motion.change,
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: e.key == value ? a.main : Tk.field, borderRadius: BorderRadius.circular(999)),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(e.value,
                      maxLines: 1,
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: e.key == value ? a.on : const Color(0xFFC2C6BA))),
                ),
              ),
            ),
          ),
        ),
      ],
    ]);
  }
}

/// A switch like the canvas's (Settings): a 48 × 28 pill, your colour when on.
class BSwitch extends StatelessWidget {
  const BSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  // Stage 7f: the knob slides on a spring (widgets/tracka_switch.dart).
  @override
  Widget build(BuildContext context) => TSwitch(value: value, onChanged: onChanged);
}

/// One settings row: title, a note, and a switch, a value,
/// or an "Always on" lock (canvas: Settings sections).
class BSettingRow extends StatelessWidget {
  const BSettingRow({super.key, required this.title, this.sub, this.toggle, this.onToggle, this.value, this.onTap, this.always = false, this.divider = true, this.danger = false});

  final String title;
  final String? sub;
  final bool? toggle;
  final ValueChanged<bool>? onToggle;
  final String? value;
  final VoidCallback? onTap;
  final bool always;
  final bool divider;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(vertical: 12),
      // Round 6 (option E): lists have no lines; space and section titles
      // group the rows. [divider] is kept so callers needn't change.
      decoration: null,
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: TextStyle(fontFamily: TType.display, fontSize: 15, fontWeight: FontWeight.w600, color: danger ? Tk.gold : Tk.ink)),
            if (sub != null) ...[const SizedBox(height: 2), Text(sub!, style: bNote)],
          ]),
        ),
        const SizedBox(width: 12),
        if (toggle != null) BSwitch(value: toggle!, onChanged: onToggle),
        if (always)
          Row(mainAxisSize: MainAxisSize.min, children: const [
            TIcon('lock', size: 12, color: Tk.muted),
            SizedBox(width: 5),
            Text('Always on', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Tk.muted)),
          ]),
        if (value != null) Flexible(child: Text(value!, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, color: Tk.muted))),
      ]),
    );
    return onTap == null ? row : Pressable(onTap: onTap, child: row);
  }
}

/// A group of settings rows in a card.
class BGroup extends StatelessWidget {
  const BGroup(this.rows, {super.key});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Panel(flat: true, padding: EdgeInsets.zero, child: Column(children: rows));
}

/// Tabs as words with a short main-colour bar under the open one (Round 4,
/// option A): quieter than pills, so it reads as parts of one page rather
/// than buttons. The words share the width; the bar slides to the open tab.
class UnderlineTabs<V> extends StatelessWidget {
  const UnderlineTabs({super.key, required this.options, required this.value, required this.onChanged, this.scroll = false, this.line = true, this.controller});

  /// Stage 7g: the pages under the tabs ([SwipeTabs]). When set, the
  /// indicator and the label colours follow the page's position every
  /// frame, so they move WITH a swipe instead of after it.
  final PageController? controller;

  /// The thin line under all the tabs. Off on the skill page (Stage 7f,
  /// owner: "I don't like that divider line"); only the open tab's bar shows.
  final bool line;

  final Map<V, String> options;
  final V value;
  final ValueChanged<V> onChanged;

  /// Stage 7f: many or long tabs (Your videos): each tab as wide as its word,
  /// in a row you can swipe, the line under the open one.
  final bool scroll;

  Widget _scrolling(BuildContext context) {
    final a = context.accent;
    final keys = options.keys.toList();
    final at = _at(keys);
    final following = controller != null;
    return SizedBox(
      height: 48,
      child: Stack(children: [
        if (line) const Positioned(left: 0, right: 0, bottom: 0, child: Divider(height: 1, thickness: 1, color: Tk.line)),
        ListView(scrollDirection: Axis.horizontal, children: [
          for (final k in options.keys)
            Semantics(
              button: true,
              selected: k == value,
              label: options[k],
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (k != value) Haptic.tick();
                  onChanged(k);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    AnimatedDefaultTextStyle(
                      duration: following ? Duration.zero : Motion.of(context, Motion.select),
                      style: TextStyle(
                        fontFamily: TType.display,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: following ? Color.lerp(Tk.muted, Tk.ink, _open(at, keys.indexOf(k)))! : (k == value ? Tk.ink : Tk.muted),
                      ),
                      child: Text(options[k]!),
                    ),
                    const SizedBox(height: 12),
                    AnimatedContainer(
                      duration: following ? Duration.zero : Motion.of(context, Motion.component),
                      curve: Motion.emphasized,
                      height: 3,
                      // Following a swipe, the bar shrinks under the tab you
                      // leave and grows under the one you're moving to.
                      width: following ? 28 * _open(at, keys.indexOf(k)) : (k == value ? 28 : 0),
                      decoration: BoxDecoration(color: a.main, borderRadius: BorderRadius.circular(999)),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      ]),
    );
  }

  /// Where the pages are: a fractional tab index (1.5 = halfway between the
  /// second and third tab). Without a controller, the open tab.
  double _at(List<V> keys) {
    final c = controller;
    if (c != null && c.hasClients && c.position.haveDimensions && c.page != null) return c.page!;
    return keys.indexOf(value).clamp(0, keys.length - 1).toDouble();
  }

  /// How "open" tab [i] is right now (1 open, 0 not), for colour blending.
  double _open(double at, int i) => (1 - (at - i).abs()).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c == null) return _build(context);
    return AnimatedBuilder(animation: c, builder: (context, _) => _build(context));
  }

  Widget _build(BuildContext context) {
    if (scroll) return _scrolling(context);
    final a = context.accent;
    final keys = options.keys.toList();
    final at = _at(keys);
    final following = controller != null;
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth / keys.length;
      return SizedBox(
        height: 48,
        child: Stack(children: [
          if (line) const Positioned(left: 0, right: 0, bottom: 0, child: Divider(height: 1, thickness: 1, color: Tk.line)),
          Row(children: [
            for (final k in keys)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: k == value,
                  label: options[k],
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (k != value) Haptic.tick();
                      onChanged(k);
                    },
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: following ? Duration.zero : Motion.of(context, Motion.select),
                        style: TextStyle(
                          fontFamily: TType.display,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: following ? Color.lerp(Tk.muted, Tk.ink, _open(at, keys.indexOf(k)))! : (k == value ? Tk.ink : Tk.muted),
                        ),
                        child: Text(options[k]!, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
          AnimatedPositioned(
            // Following a swipe: no extra animation, it IS the finger.
            duration: following ? Duration.zero : Motion.of(context, Motion.component),
            curve: Motion.emphasized,
            left: at * w + w * .3,
            width: w * .4,
            bottom: 0,
            height: 3,
            child: DecoratedBox(decoration: BoxDecoration(color: a.main, borderRadius: BorderRadius.circular(999))),
          ),
        ]),
      );
    });
  }
}

/// The inner-page top bar for screens that keep their own Scaffold (Stage 7d):
/// the same glass back button and glass action buttons as [BPage], so every
/// inner page starts the same way.
class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassAppBar({super.key, this.actions = const [], this.title});

  final List<Widget> actions;
  final Widget? title;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: 64,
      leadingWidth: canPop ? 64 : 0,
      titleSpacing: canPop ? 4 : 16,
      leading: !canPop
          ? null
          : Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Center(
                child: Semantics(
                  button: true,
                  label: 'Back',
                  excludeSemantics: true,
                  child: Pressable(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: GlassCircle.decoration,
                      child: const TIcon('back', size: 18, color: Tk.ink),
                    ),
                  ),
                ),
              ),
            ),
      title: title,
      actions: [for (final a in actions) ...[a, const SizedBox(width: 8)], const SizedBox(width: 8)],
    );
  }
}
