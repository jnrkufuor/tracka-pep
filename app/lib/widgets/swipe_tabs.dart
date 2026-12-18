import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'board.dart' show UnderlineTabs;

/// Stage 7g: THE tab component. Every screen with peer tabs (tabs that
/// show different views of the same thing) uses it; nothing else switches
/// content with `if (tab == …)`.
///
/// What it does, and the concept behind each part:
/// - The pages sit side by side in a [PageView], so the content moves with
///   your finger and you can stop, reverse or flick at any moment. That's a
///   *direct manipulation* gesture: the screen tracks the finger instead of
///   playing an animation after the fact.
/// - The tab indicator reads the page's position every frame, so it slides
///   continuously with the swipe (not after it).
/// - Once a page has been seen it is kept alive ([AutomaticKeepAliveClientMixin]):
///   its state, loaded data and scroll stay when you come back. Pages are
///   built lazily; the one next to the open page is prepared
///   (`allowImplicitScrolling`), never all of them, and videos inside them
///   never autoplay, so nothing heavy is preloaded.
/// - The height follows the page (measured, then blended while you swipe),
///   so the tabs work inside our ordinary scrolling pages.
/// - Each tab remembers how far down the page you were; coming back to a
///   tab puts you there again.
/// - A swipe past the first or last tab is handed up as a [TabEdgeSwipe]
///   notification: the app shell uses it to move to the next main tab. A
///   sideways list inside a page (a carousel) still wins first, because the
///   innermost scroller takes the drag.
/// - Reduced motion: taps jump straight to the page.
///
/// See docs/DESIGN.md › Tabs, and handbook ch. 9 (workbook 72).
class SwipeTabs<V> extends StatefulWidget {
  const SwipeTabs({
    super.key,
    required this.tabs,
    required this.page,
    this.initial,
    this.value,
    this.onChanged,
    this.scroll = false,
    this.line = true,
    this.gap = 14,
  });

  /// The tabs, in order: value → label.
  final Map<V, String> tabs;

  /// Builds one tab's content. Called lazily, once per tab while it's alive.
  final Widget Function(BuildContext context, V tab) page;

  /// The tab to open on (first if null).
  final V? initial;

  /// Optional: drive the open tab from outside (e.g. a link that opens the
  /// Saved tab). When it changes, the tabs move to it.
  final V? value;

  /// Told when the open tab changes (by a tap or a swipe).
  final ValueChanged<V>? onChanged;

  /// Many or long tabs: a row of tabs you can swipe.
  final bool scroll;

  /// The thin line under all the tabs.
  final bool line;

  /// Space between the tabs and the page.
  final double gap;

  @override
  State<SwipeTabs<V>> createState() => _SwipeTabsState<V>();

  /// A tab page made of several blocks, spaced like a [BPage] (12 apart).
  static Widget stack(List<Widget> children, {double gap = 12}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, c) in children.indexed) ...[if (i > 0) SizedBox(height: gap), c],
        ],
      );
}

/// Sent up the tree when a swipe goes past the first ([forward] false) or
/// last ([forward] true) tab. The shell listens for it.
class TabEdgeSwipe extends Notification {
  TabEdgeSwipe({required this.forward});
  final bool forward;
}

class _SwipeTabsState<V> extends State<SwipeTabs<V>> {
  late final List<V> _keys = widget.tabs.keys.toList();
  late int _index = _start();
  late final PageController _pages = PageController(initialPage: _index);
  final _heights = <int, double>{};
  final _offsets = <int, double>{};
  final _barKey = GlobalKey();
  double _overscroll = 0;
  bool _handedUp = false;

  int _start() {
    final v = widget.value ?? widget.initial;
    final i = v == null ? 0 : _keys.indexOf(v);
    return i < 0 ? 0 : i;
  }

  @override
  void didUpdateWidget(SwipeTabs<V> old) {
    super.didUpdateWidget(old);
    final v = widget.value;
    if (v != null && v != old.value) {
      final i = _keys.indexOf(v);
      if (i >= 0 && i != _index) _go(i);
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  ScrollPosition? get _outer {
    final s = Scrollable.maybeOf(context);
    return s?.position;
  }

  void _go(int i) {
    if (!_pages.hasClients) return;
    if (Motion.reduced(context)) {
      _pages.jumpToPage(i);
    } else {
      _pages.animateToPage(i, duration: Motion.of(context, Motion.component), curve: Motion.change);
    }
  }

  void _changed(int i) {
    if (i == _index) return;
    // Remember where this tab was scrolled to, then go back to where the
    // new tab was (or keep the tabs in view if it's the first visit).
    final outer = _outer;
    if (outer != null) _offsets[_index] = outer.pixels;
    setState(() => _index = i);
    Haptic.tick();
    widget.onChanged?.call(_keys[i]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final o = _outer;
      if (o == null) return;
      final bar = _barKey.currentContext?.findRenderObject() as RenderBox?;
      final saved = _offsets[i];
      if (saved != null) {
        o.jumpTo(saved.clamp(o.minScrollExtent, o.maxScrollExtent));
      } else if (bar != null && bar.attached) {
        // First visit: if the tabs were scrolled off the top, bring them
        // back so the new page starts at its beginning.
        final top = bar.localToGlobal(Offset.zero).dy;
        if (top < MediaQuery.paddingOf(context).top) {
          o.jumpTo((o.pixels + top - MediaQuery.paddingOf(context).top - 8).clamp(o.minScrollExtent, o.maxScrollExtent));
        }
      }
    });
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false; // a scroller inside a page
    if (n is OverscrollNotification && n.dragDetails != null) {
      _overscroll += n.overscroll;
      if (!_handedUp && _overscroll.abs() > 36) {
        _handedUp = true;
        TabEdgeSwipe(forward: _overscroll > 0).dispatch(context);
      }
    } else if (n is ScrollEndNotification) {
      _overscroll = 0;
      _handedUp = false;
    }
    return false;
  }

  double _height(double page) {
    final a = page.floor().clamp(0, _keys.length - 1);
    final b = page.ceil().clamp(0, _keys.length - 1);
    final ha = _heights[a] ?? _heights[_index] ?? 0;
    final hb = _heights[b] ?? ha;
    return ha + (hb - ha) * (page - a);
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.tabs;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      KeyedSubtree(
        key: _barKey,
        child: UnderlineTabs<V>(
          options: options,
          value: _keys[_index],
          scroll: widget.scroll,
          line: widget.line,
          controller: _pages,
          onChanged: (v) => _go(_keys.indexOf(v)),
        ),
      ),
      SizedBox(height: widget.gap),
      AnimatedBuilder(
        animation: _pages,
        builder: (context, child) {
          final page = _pages.hasClients && _pages.position.haveDimensions ? (_pages.page ?? _index.toDouble()) : _index.toDouble();
          final h = _height(page);
          // Until the first page is measured, give it room to lay out once.
          return SizedBox(height: h == 0 ? 1 : h, child: child);
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: PageView.builder(
            controller: _pages,
            allowImplicitScrolling: true,
            onPageChanged: _changed,
            itemCount: _keys.length,
            itemBuilder: (context, i) => _KeepAlive(
              child: _Measured(
                onHeight: (h) {
                  if (_heights[i] != h) setState(() => _heights[i] = h);
                },
                child: widget.page(context, _keys[i]),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});
  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Lays its child out at its natural height (whatever the page view gives
/// it) and reports that height.
class _Measured extends StatelessWidget {
  const _Measured({required this.child, required this.onHeight});
  final Widget child;
  final ValueChanged<double> onHeight;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: 0,
          maxHeight: double.infinity,
          child: _SizeReporter(onHeight: onHeight, child: child),
        ),
      );
}

class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required super.child, required this.onHeight});
  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSizeReporter(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderSizeReporter r) => r.onHeight = onHeight;
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onHeight);
  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h != _last) {
      _last = h;
      WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(h));
    }
  }
}
