import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Android's Back (the button and the predictive gesture) on a screen:
///
/// * while [busy] (an overlay of the screen's own is up: the reader's
///   menus, a selection), Back calls [onUnwind] and stays on the screen;
/// * on a screen with nothing under it (opened with `go`, not on top of
///   home), Back goes to home instead of closing the app;
/// * otherwise Back pops the screen as usual.
///
/// Other platforms are unchanged: iOS has no Back, the desktop's Escape and
/// iOS's swipe keep their own behaviour.
class AppBackScope extends StatelessWidget {
  const AppBackScope({
    super.key,
    required this.child,
    this.busy = false,
    this.onUnwind,
  });

  final Widget child;
  final bool busy;
  final VoidCallback? onUnwind;

  @override
  Widget build(BuildContext context) {
    final android = defaultTargetPlatform == TargetPlatform.android;
    // Follows the route: rebuilt when a screen comes or goes under it.
    final root = !(ModalRoute.of(context)?.canPop ?? true);
    return PopScope(
      canPop: !(android && (busy || root)),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !android) return;
        if (busy) {
          onUnwind?.call();
        } else if (root) {
          GoRouter.maybeOf(context)?.go('/');
        }
      },
      child: child,
    );
  }
}
