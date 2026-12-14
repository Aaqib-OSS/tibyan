import 'dart:async';

import 'package:flutter/material.dart';

/// A card that pages between [count] items: it follows the finger, turns to
/// the next or previous one past a short drag or a fling, springs back on a
/// short nudge, and turns by itself every [autoEvery] while the reader is
/// not touching it.
///
/// A horizontal drag pages, so anything that also dismisses must use a
/// button (or a vertical drag) — never the same gesture doing both.
class SwipePager extends StatefulWidget {
  const SwipePager({
    super.key,
    required this.count,
    required this.itemBuilder,
    required this.identity,
    this.autoEvery = const Duration(seconds: 10),
    this.onShown,
    this.footer,
  });

  final int count;

  /// The page at [index]. It should carry `ValueKey(identity(index))` so
  /// the pager can tell the incoming page from the outgoing one.
  final Widget Function(BuildContext context, int index) itemBuilder;

  /// A page's identity (its key), used for the slide animation.
  final String Function(int index) identity;

  /// Turn by itself this often; null turns the turning off. It never runs
  /// with one page, while the reader is dragging, or with animations off.
  final Duration? autoEvery;

  /// Called when [index] becomes the page shown.
  final ValueChanged<int>? onShown;

  /// Built under the card with the page shown, for the dots.
  final Widget Function(BuildContext context, int index, void Function(int) go)
  ? footer;

  @override
  State<SwipePager> createState() => SwipePagerState();
}

class SwipePagerState extends State<SwipePager> {
  int _at = 0;

  /// How far the card follows the finger, in logical pixels.
  double _drag = 0;

  /// The side the new card slides in from: +1 from the right, -1 from
  /// the left (screen sides, whatever the text direction).
  int _from = 1;

  Timer? _auto;

  /// A drag past this (or a fling) turns to the next or previous page.
  static const turnAt = 56.0;

  @override
  void initState() {
    super.initState();
    _restartAuto();
  }

  @override
  void didUpdateWidget(SwipePager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.count != widget.count) _at = _at % widget.count;
    if (oldWidget.count != widget.count ||
        oldWidget.autoEvery != widget.autoEvery) {
      _restartAuto();
    }
  }

  @override
  void dispose() {
    _auto?.cancel();
    super.dispose();
  }

  /// Whether the page may turn by itself: two or more pages, animations
  /// on (a reader who asked for less motion keeps the card still), and no
  /// finger on it.
  bool get _mayTurn =>
      _drag == 0 &&
      widget.count > 1 &&
      widget.autoEvery != null &&
      !(MediaQuery.maybeOf(context)?.disableAnimations ?? false);

  void _restartAuto() {
    _auto?.cancel();
    _auto = null;
    final every = widget.autoEvery;
    if (every == null) return;
    _auto = Timer.periodic(every, (_) {
      if (mounted && _mayTurn) _go(1, 1);
    });
  }

  void _go(int step, int from) {
    final n = widget.count;
    if (n < 2) return;
    setState(() {
      _from = from;
      _drag = 0;
      _at = (_at + step + n) % n;
    });
    widget.onShown?.call(_at);
    // The reader moved it: the clock starts over.
    _restartAuto();
  }

  /// Shows the page at [i], sliding in from the side it comes from.
  void goTo(int i) {
    if (i == _at || i < 0 || i >= widget.count) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    _go(i - _at, (i > _at) != rtl ? 1 : -1);
  }

  void _dragEnd(DragEndDetails d, bool rtl) {
    final v = d.primaryVelocity ?? 0;
    final dx = _drag;
    if (dx.abs() < turnAt && v.abs() < 300) {
      setState(() => _drag = 0);
      _restartAuto();
      return;
    }
    // Leftward (negative) is «next» in LTR; in RTL, rightward is.
    final leftward = (dx.abs() >= turnAt ? dx : v) < 0;
    final next = leftward != rtl;
    // The new card comes in from the side opposite the swipe.
    _go(next ? 1 : -1, leftward ? 1 : -1);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.count == 0) return const SizedBox.shrink();
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final w = MediaQuery.sizeOf(context).width;
    final from = _from.toDouble();
    final slideKey = ValueKey('slide:${widget.identity(_at)}');
    final card = widget.itemBuilder(context, _at);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Builder(
          builder: (context) => GestureDetector(
            // The card follows the finger; past a short distance or a fling
            // it turns to the next or previous page.
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: widget.count < 2
                ? null
                : (_) => _auto?.cancel(),
            onHorizontalDragUpdate: widget.count < 2
                ? null
                : (d) => setState(
                    () => _drag = (_drag + d.delta.dx).clamp(-w, w),
                  ),
            onHorizontalDragCancel: () {
              setState(() => _drag = 0);
              _restartAuto();
            },
            onHorizontalDragEnd: widget.count < 2
                ? null
                : (d) => _dragEnd(d, rtl),
            child: ClipRect(
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, a) {
                  final incoming = child.key == slideKey;
                  final dir = incoming ? from : -from;
                  return SlideTransition(
                    position: Tween(
                      begin: Offset(dir, 0),
                      end: Offset.zero,
                    ).animate(a),
                    child: FadeTransition(opacity: a, child: child),
                  );
                },
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [...previous, ?current],
                ),
                child: Transform.translate(
                  key: slideKey,
                  offset: Offset(_drag, 0),
                  child: Opacity(
                    opacity: (1 - _drag.abs() / (w * 1.2)).clamp(.3, 1),
                    child: card,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (widget.footer case final f?)
          f(context, _at, (i) {
            final current = _at;
            if (i == current) return;
            final forward = (i > current) != rtl;
            _go(i - current, forward ? 1 : -1);
          }),
      ],
    );
  }
}

/// Dots under a [SwipePager]: the page shown is the wide one.
class PagerDots extends StatelessWidget {
  const PagerDots({
    super.key,
    required this.count,
    required this.at,
    required this.onPick,
    required this.accent,
    required this.idle,
  });

  final int count;
  final int at;
  final void Function(int) onPick;
  final Color accent;
  final Color idle;

  @override
  Widget build(BuildContext context) {
    if (count < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            Semantics(
              button: true,
              selected: i == at,
              label: '${i + 1}/$count',
              child: GestureDetector(
                onTap: () => onPick(i),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: i == at ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == at ? accent : idle,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
