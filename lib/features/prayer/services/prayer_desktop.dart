import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../../../core/platform/app_store.dart';
import '../../../core/ui/responsive.dart';
import 'prayer_native.dart';

/// The desktop's tray icon and launch at login. With «البقاء في الخلفية»
/// (lib/features/settings/desktop_background.dart) closing the window
/// leaves the app here, so the adhan and the reminders still come.
class PrayerDesktop with TrayListener {
  PrayerDesktop(this.native);

  final PrayerNative native;
  bool _tray = false;
  bool _listening = false;

  /// The tray menu's labels, in the interface language.
  ({String show, String stop, String quit}) labels = (
    show: 'Show',
    stop: 'Stop',
    quit: 'Quit',
  );

  /// Tray title shown on hover.
  String tooltip = 'Tibyan';

  static bool get supported => isDesktopPlatform;

  /// The app is ending by the reader's own choice (the tray's «إنهاء», or
  /// an answer already given): nothing asks again.
  static bool quitting = false;

  bool get trayShown => _tray;

  /// Shows or removes the tray icon.
  Future<void> setTray(bool on) async {
    if (!supported || on == _tray) return;
    _tray = on;
    try {
      if (on) {
        await _setIcon();
        if (!Platform.isLinux) await trayManager.setToolTip(tooltip);
        await _menu();
        if (!_listening) {
          trayManager.addListener(this);
          _listening = true;
        }
      } else {
        await trayManager.destroy();
      }
    } catch (_) {
      _tray = false;
    }
  }

  /// The wordmark alone, in one colour, like the system's own icons: a
  /// template image on the Mac (the menu bar tints it), dark or light on
  /// Windows as the taskbar is, light on Linux (its panels are dark).
  Future<void> _setIcon() async {
    if (Platform.isMacOS) {
      await trayManager.setIcon(
        'assets/prayer/tray_mac.png',
        isTemplate: true,
        iconSize: 22,
      );
    } else if (Platform.isWindows) {
      await trayManager.setIcon(
        await _windowsLightTaskbar()
            ? 'assets/prayer/tray_light.ico'
            : 'assets/prayer/tray_dark.ico',
      );
    } else {
      await trayManager.setIcon('assets/prayer/tray_linux.png');
    }
  }

  /// Windows: whether the taskbar is light («SystemUsesLightTheme»);
  /// unknown counts as dark, the older default.
  static Future<bool> _windowsLightTaskbar() async {
    try {
      final r = await Process.run('reg', [
        'query',
        r'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize',
        '/v',
        'SystemUsesLightTheme',
      ]);
      return RegExp(r'0x0*1\b').hasMatch('${r.stdout}');
    } catch (_) {
      return false;
    }
  }

  Future<void> _menu() => trayManager.setContextMenu(
    Menu(
      items: [
        MenuItem(key: 'show', label: labels.show),
        MenuItem(key: 'stop', label: labels.stop),
        MenuItem.separator(),
        MenuItem(key: 'quit', label: labels.quit),
      ],
    ),
  );

  /// Refreshes the menu after the language changed.
  Future<void> relabel() async {
    if (_tray) await _menu();
  }

  @override
  void onTrayIconMouseDown() => unawaited(_show());

  @override
  void onTrayIconRightMouseDown() => unawaited(trayManager.popUpContextMenu());

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        unawaited(_show());
      case 'stop':
        unawaited(native.stop());
      case 'quit':
        unawaited(_quit());
    }
  }

  /// Brings the window back (and the Mac's Dock icon with it).
  Future<void> showWindow() => _show();

  /// Hides the window; the app keeps running in the tray (on the Mac it
  /// leaves the Dock too, staying in the menu bar).
  Future<void> hideToTray() async {
    await windowManager.hide();
    if (Platform.isMacOS) await windowManager.setSkipTaskbar(true);
  }

  Future<void> _show() async {
    if (Platform.isMacOS) await windowManager.setSkipTaskbar(false);
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.show();
    await windowManager.focus();
  }

  /// Ends the app (the tray's «إنهاء», or closing with «إغلاق تمامًا»).
  Future<void> quit() async {
    quitting = true;
    try {
      await trayManager.destroy();
    } catch (_) {}
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  Future<void> _quit() => quit();

  /// Starts the app when the user logs in (hidden in the tray).
  Future<bool> setLaunchAtLogin(bool on) async {
    if (!supported) return false;
    try {
      if (Platform.isMacOS) return await native.setMacLoginItem(on);
      final exe = Platform.resolvedExecutable;
      if (Platform.isWindows && appStore == 'msstore') {
        // The Store package declares a StartupTask (pubspec msix_config):
        // Windows runs it at login; the user manages it in Task Manager.
        return true;
      }
      if (Platform.isWindows) {
        const key = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
        final r = on
            ? await Process.run('reg', [
                'add',
                key,
                '/v',
                'Tibyan',
                '/t',
                'REG_SZ',
                '/d',
                '"$exe" --tray',
                '/f',
              ])
            : await Process.run('reg', ['delete', key, '/v', 'Tibyan', '/f']);
        return r.exitCode == 0;
      }
      // Linux: an XDG autostart entry.
      final home = Platform.environment['HOME'];
      if (home == null) return false;
      final config =
          Platform.environment['XDG_CONFIG_HOME'] ?? p.join(home, '.config');
      final file = File(p.join(config, 'autostart', 'app.tibyan.desktop'));
      if (on) {
        await file.parent.create(recursive: true);
        await file.writeAsString(
          '[Desktop Entry]\nType=Application\nName=Tibyan\n'
          'Exec="$exe" --tray\nX-GNOME-Autostart-enabled=true\n',
        );
      } else if (await file.exists()) {
        await file.delete();
      }
      return true;
    } catch (e) {
      debugPrint('launch at login: $e');
      return false;
    }
  }
}
