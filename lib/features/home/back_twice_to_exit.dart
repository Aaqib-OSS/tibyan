import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/background_exit_choice.dart';

import '../../core/ui/app_toast.dart';
import '../../l10n/app_localizations.dart';

/// How long a second Back still exits after the first.
const kBackToExitWindow = Duration(seconds: 2);

/// On Android, when home is the root with nothing under it, the first Back
/// shows a toast and the second asks whether to send the app to the background.
class BackTwiceToExit extends ConsumerStatefulWidget {
  const BackTwiceToExit({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<BackTwiceToExit> createState() => _BackTwiceToExitState();
}

class _BackTwiceToExitState extends ConsumerState<BackTwiceToExit> {
  /// Running while a second Back exits.
  Timer? _window;
  bool _asking = false;

  Future<void> _background() async {
    final saved = ref.read(backgroundExitChoiceProvider);
    var keep = saved;
    if (saved == null) {
      _asking = true;
      try {
        final l = AppLocalizations.of(context);
        final answer = await showDialog<({bool keep, bool remember})>(
          context: context,
          builder: (_) => RememberBackgroundChoice(
            title: l.backgroundExitTitle,
            body: l.backgroundExitBody,
            otherAction: l.cancel,
          ),
        );
        if (!mounted || answer == null) return;
        keep = answer.keep;
        if (answer.remember) {
          await ref.read(backgroundExitChoiceProvider.notifier).remember(keep);
        }
      } finally {
        _asking = false;
      }
    }
    if (mounted && keep == true) {
      await const MethodChannel('app.tibyan/settings')
          .invokeMethod<bool>('moveTaskToBackground');
    }
  }

  @override
  void dispose() {
    _window?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Home is always at the bottom of the stack, so its own Back only
    // comes when nothing is above it. The scope is always there (built
    // while a screen covered home, it used to be left out, and Back on
    // home then closed the app at once).
    final guard = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return PopScope(
      canPop: !guard,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !guard || _asking) return;
        if (_window?.isActive ?? false) {
          _window!.cancel();
          ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
          unawaited(_background());
          return;
        }
        _window = Timer(kBackToExitWindow, () {});
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.hideCurrentSnackBar();
        messenger?.showSnackBar(
          appToast(
            content: Text(AppLocalizations.of(context).backAgainToExit),
            duration: kBackToExitWindow,
          ),
        );
      },
      child: widget.child,
    );
  }
}
