// «إضافة اختصار على سطح المكتب» on Windows. The Store's build offers it on
// the last first-run step, ticked; Setup.exe asks in its own wizard. The
// settings' «على الكمبيوتر» has it for every Windows install. The shortcut
// itself is made in windows/runner/flutter_window.cpp.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_store.dart';

class DesktopShortcut {
  const DesktopShortcut();

  static const _channel = MethodChannel('app.tibyan/desktop_shortcut');

  /// Puts «[name]» on the desktop; false when Windows refused.
  Future<bool> create(String name) async {
    try {
      return await _channel.invokeMethod<bool>('create', {'name': name}) ??
          false;
    } on Object {
      return false;
    }
  }
}

final desktopShortcutProvider = Provider<DesktopShortcut>(
  (ref) => const DesktopShortcut(),
);

/// Whether there is a desktop shortcut to make: on Windows.
final desktopShortcutSupportedProvider = Provider<bool>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows,
);

/// Whether the first run offers it: the Store's Windows build, whose
/// install has no wizard of its own.
final desktopShortcutAtFirstRunProvider = Provider<bool>(
  (ref) => ref.watch(desktopShortcutSupportedProvider) && isMsStoreBuild,
);

/// The first run's tick: on until the reader takes it off.
final desktopShortcutWantedProvider =
    NotifierProvider<DesktopShortcutWanted, bool>(DesktopShortcutWanted.new);

class DesktopShortcutWanted extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool on) => state = on;
}
