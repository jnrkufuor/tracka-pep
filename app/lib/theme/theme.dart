import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'motion.dart';
import 'tokens.dart';

export 'tokens.dart';
export 'motion.dart';

/// Type (canvas "Visual identity"): Clash Display for titles, buttons and
/// numbers; General Sans for everything you read, the details next to icons
/// and the tab labels.
class TType {
  static const display = 'Clash Display';
  static const text = 'General Sans';

  /// Small uppercase labels on cards and above a section ("CHALLENGE OF THE WEEK").
  static const eyebrow = TextStyle(
    fontFamily: display,
    fontSize: 11.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.1,
    color: Tk.faint,
  );

  /// A card's title (Clash, 20).
  static const cardTitle = TextStyle(fontFamily: display, fontSize: 20, fontWeight: FontWeight.w600, height: 1.05, letterSpacing: -0.2);

  /// A row's title in lists and pill rows (Clash, 16).
  static const rowTitle = TextStyle(fontFamily: display, fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.1);

  /// Details next to an icon ("Sat 29 Nov, 4:00 pm"): General Sans Regular.
  static const detail = TextStyle(fontFamily: text, fontSize: 13, fontWeight: FontWeight.w400);

  /// A big measured number (4.6 s, 19 passes).
  static const stat = TextStyle(fontFamily: display, fontSize: 34, fontWeight: FontWeight.w600, letterSpacing: -0.5, height: 1);
}

/// The app theme, coloured with the player's main colour.
///
/// Rebuilt when the colour changes (MaterialApp gets a new theme and animates
/// between them). Everything Material draws (buttons, switches, fields,
/// progress bars) picks the colour up from here; our own widgets read
/// `context.accent`.
ThemeData trackaTheme({MainColour colour = MainColour.volt}) {
  final a = Accent(colour);
  const d = TType.display;
  const t = TextTheme(
    displayLarge: TextStyle(fontFamily: d, fontSize: 46, fontWeight: FontWeight.w600, letterSpacing: -1.8, height: 1.0),
    // Clash Display 600 with slightly tight tracking, like the canvas's .v-h1.
    displayMedium: TextStyle(fontFamily: d, fontSize: 38, fontWeight: FontWeight.w600, letterSpacing: -0.95, height: 1.04),
    headlineLarge: TextStyle(fontFamily: d, fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: -0.75, height: 1.1),
    headlineMedium: TextStyle(fontFamily: d, fontSize: 26, fontWeight: FontWeight.w600, letterSpacing: -0.65, height: 1.1),
    titleLarge: TextStyle(fontFamily: d, fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4),
    titleMedium: TextStyle(fontFamily: d, fontSize: 16, fontWeight: FontWeight.w600),
    titleSmall: TextStyle(fontFamily: d, fontSize: 14.5, fontWeight: FontWeight.w600),
    bodyLarge: TextStyle(fontSize: 15.5, height: 1.45, fontWeight: FontWeight.w400),
    bodyMedium: TextStyle(fontSize: 14, height: 1.45),
    bodySmall: TextStyle(fontSize: 12.5, height: 1.4, color: Tk.muted),
    labelLarge: TextStyle(fontFamily: d, fontSize: 15, fontWeight: FontWeight.w600),
  );
  final scheme = ColorScheme.dark(
    primary: a.main,
    onPrimary: a.on,
    secondary: Tk.pep,
    surface: Tk.card,
    onSurface: Tk.ink,
    error: Tk.gold,
    onError: Tk.bg,
  );
  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(Tk.rField),
        // Quiet edges: a thin line at rest, your colour when you type.
        borderSide: BorderSide(color: c, width: c == Tk.lineStrong ? 1 : 1.5),
      );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: TType.text,
    scaffoldBackgroundColor: Tk.bg,
    extensions: [a],
    textTheme: t.apply(bodyColor: Tk.ink, displayColor: Tk.ink),
    appBarTheme: const AppBarTheme(
      backgroundColor: Tk.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: Tk.ink,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Tk.bg,
      ),
      titleTextStyle: TextStyle(fontFamily: d, fontSize: 20, fontWeight: FontWeight.w600, color: Tk.ink),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Tk.field,
      hintStyle: const TextStyle(color: Tk.faint),
      labelStyle: const TextStyle(color: Tk.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: border(Tk.lineStrong),
      enabledBorder: border(Tk.lineStrong),
      focusedBorder: border(a.main),
      errorBorder: border(Tk.gold),
      focusedErrorBorder: border(Tk.gold),
      errorStyle: const TextStyle(color: Tk.gold),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: a.main,
        foregroundColor: a.on,
        disabledBackgroundColor: Tk.field,
        disabledForegroundColor: Tk.faint,
        minimumSize: const Size(64, Tk.btnMain),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: TType.display, fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    // Secondary buttons are dark pills (no outline), like the canvas's .v-ghost.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Tk.ink,
        backgroundColor: Tk.pill,
        side: BorderSide.none,
        minimumSize: const Size(64, Tk.btnInCard),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontFamily: TType.display, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Tk.muted,
        textStyle: const TextStyle(fontFamily: TType.text, fontWeight: FontWeight.w600),
      ),
    ),
    // Toasts sit at the bottom, above the tabs (see widgets/toast.dart).
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF1A1A1A),
      contentTextStyle: const TextStyle(fontFamily: TType.text, color: Tk.ink, fontWeight: FontWeight.w600, fontSize: 14),
      actionTextColor: a.main,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tk.rTile),
        side: BorderSide.none,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Tk.bg,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: Tk.bg,
      showDragHandle: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Tk.rSheet))),
    ),
    dividerTheme: const DividerThemeData(color: Tk.line, thickness: 1, space: 1),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? a.on : Tk.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? a.main : Tk.field),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: a.main, linearTrackColor: Tk.line),
    // Canvas: a new screen's content fades in (0.35 s, ease-out). Same on
    // every phone, so Android and iPhone feel like the design.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      // The iPhone way on every phone: the new page slides in from the right
      // over the old one (which drifts left, dimmed), and you can swipe from
      // the left edge to go back. It follows your finger, so it feels smooth.
      TargetPlatform.android: SmoothPageTransitionsBuilder(),
      TargetPlatform.iOS: SmoothPageTransitionsBuilder(),
      TargetPlatform.linux: SmoothPageTransitionsBuilder(),
      TargetPlatform.macOS: SmoothPageTransitionsBuilder(),
      TargetPlatform.windows: SmoothPageTransitionsBuilder(),
      TargetPlatform.fuchsia: SmoothPageTransitionsBuilder(),
    }),
  );
}


/// Pages open the iPhone way on every phone: the new page slides in from
/// the right over the old one, which drifts left and dims (Flutter's own
/// CupertinoPageTransition, so it's tuned and smooth).
class SmoothPageTransitionsBuilder extends PageTransitionsBuilder {
  const SmoothPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondary, Widget child) {
    // Stage 7c: swipe from the left edge to go back, on every phone.
    child = route.isFirst ? child : EdgeSwipeBack(route: route, child: child);
    if (Motion.reduced(context)) return child;
    // Round 5 (motion review): one move for every page. It fades in and
    // rises 8 px, quick (the route's own timing), and the page under it dims
    // a touch. Only swipe-back moves sideways.
    final a = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final under = CurvedAnimation(parent: secondary, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: Tween(begin: 1.0, end: .6).animate(under),
      child: FadeTransition(
        opacity: a,
        child: AnimatedBuilder(
          animation: a,
          builder: (_, c) => Transform.translate(offset: Offset(0, 8 * (1 - a.value)), child: c),
          child: child,
        ),
      ),
    );
  }
}

/// Page transition: the new screen fades in while gliding in from the right;
/// the old one drifts left underneath. With reduce motion the
/// route still changes, just without movement.
class FadeInPageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeInPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondary, Widget child) {
    if (Motion.reduced(context)) return child;
    // Feedback: "more fluid". The new screen glides in from the right as it
    // fades up, and the one under it drifts a little left, so you feel where
    // you went (and Back reverses it). easeOutCubic: fast start, soft landing.
    final a = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final under = CurvedAnimation(parent: secondary, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return SlideTransition(
      position: Tween(begin: Offset.zero, end: const Offset(-.06, 0)).animate(under),
      child: FadeTransition(
        opacity: a,
        child: SlideTransition(position: Tween(begin: const Offset(.12, 0), end: Offset.zero).animate(a), child: child),
      ),
    );
  }
}


/// Swipe from the left edge to go back (Stage 7c). The page follows your
/// finger; let go past a third of the screen (or flick) and it goes back,
/// otherwise it springs into place. Only the first 24 px from the edge
/// listen, so sideways scrolling inside a page (the Trending row) still works.
class EdgeSwipeBack extends StatefulWidget {
  const EdgeSwipeBack({super.key, required this.route, required this.child});

  final PageRoute<dynamic> route;
  final Widget child;

  @override
  State<EdgeSwipeBack> createState() => _EdgeSwipeBackState();
}

class _EdgeSwipeBackState extends State<EdgeSwipeBack> with SingleTickerProviderStateMixin {
  double _dx = 0;
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 200))
    ..addListener(() => setState(() => _dx = _from * (1 - Curves.easeOut.transform(_back.value))));
  double _from = 0;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _end(DragEndDetails d) {
    final w = MediaQuery.sizeOf(context).width;
    if (_dx > w / 3 || (d.primaryVelocity ?? 0) > 700) {
      Navigator.of(context).maybePop();
      return;
    }
    _from = _dx;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        Transform.translate(offset: Offset(_dx, 0), child: widget.child),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 24,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragUpdate: (d) => setState(() => _dx = (_dx + d.delta.dx).clamp(0, MediaQuery.sizeOf(context).width)),
            onHorizontalDragEnd: _end,
          ),
        ),
      ]);
}
