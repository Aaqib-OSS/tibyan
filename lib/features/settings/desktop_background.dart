// The desktop window (macOS, Windows, Linux) and the alerts: what closing
// and minimising the window do, and whether the app opens at login. Kept
// running, the app stays in the tray (the Mac's menu bar) so the full adhan
// plays and the reminders still come; Linux has no system schedule, so
// there every reminder needs it.
//
// Until the reader chooses, closing the window while an alert is on asks
// (with «تذكّر اختياري» ticked, the answer is kept). The choices live in
// «المظهر» › «على الكمبيوتر» and in the prayer times' settings. On the Mac,
// ⌘Q asks too while an alert is on; logging out or shutting down never asks
// (macos/Runner/AppDelegate.swift).
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

import 'dart:ui' show AppExitResponse;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/platform/desktop_shortcut.dart';
import '../../core/platform/in_app_notices.dart';
import '../../core/router/app_router.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/interface_style.dart';
import '../../core/ui/desktop_window.dart';
import '../../core/ui/responsive.dart';
import '../../l10n/app_localizations.dart';
import '../adhkar/adhkar_providers.dart';
import '../prayer/domain/prayer_settings.dart';
import '../prayer/prayer_providers.dart';
import '../prayer/services/prayer_desktop.dart';
import '../prayer/services/prayer_runtime.dart' show prayerDesktopProvider;
import '../../core/ui/app_toast.dart';

/// What closing the window does.
enum CloseAction {
  /// Asks while an alert is on (closes as before otherwise).
  ask,

  /// The window hides; the app stays in the tray.
  background,

  /// The app ends.
  quit,
}

typedef DesktopBackground = ({
  CloseAction close,
  bool launchAtLogin,

  /// Minimising hides the window into the tray instead of the taskbar
  /// (the Dock).
  bool minimizeToTray,
});

const desktopCloseKey = 'desktop.close.v1';
const desktopLoginKey = 'desktop.login.v1';
const desktopMinimizeKey = 'desktop.minimize.v1';

/// The kept choices. Before they existed the tray was a prayer-times
/// setting (asked when prayer times were turned on): «نعم» there carries
/// over as [CloseAction.background], with its launch at login.
DesktopBackground readDesktopBackground(SharedPreferences prefs) {
  final minimize = prefs.getBool(desktopMinimizeKey) ?? false;
  final kept = prefs.getString(desktopCloseKey);
  if (kept != null) {
    return (
      close: CloseAction.values.asNameMap()[kept] ?? CloseAction.ask,
      launchAtLogin: prefs.getBool(desktopLoginKey) ?? false,
      minimizeToTray: minimize,
    );
  }
  final prayer = PrayerSettings.decode(prefs.getString(prayerSettingsKey));
  return (
    close: prayer.tray ? CloseAction.background : CloseAction.ask,
    launchAtLogin: prayer.tray && prayer.launchAtLogin,
    minimizeToTray: minimize,
  );
}

/// Whether the tray icon is wanted: something hides the window into it.
bool desktopTrayWanted(DesktopBackground s) =>
    s.close == CloseAction.background || s.minimizeToTray;

final desktopBackgroundProvider =
    NotifierProvider<DesktopBackgroundController, DesktopBackground>(
      DesktopBackgroundController.new,
    );

class DesktopBackgroundController extends Notifier<DesktopBackground> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  DesktopBackground build() => readDesktopBackground(_prefs);

  /// Keeps [close]; staying in the background also opens the app at login
  /// (hidden in the tray) and quitting stops that.
  Future<void> choose(CloseAction close) async {
    await _prefs.setString(desktopCloseKey, close.name);
    state = (
      close: close,
      launchAtLogin: state.launchAtLogin,
      minimizeToTray: state.minimizeToTray,
    );
    if (close == CloseAction.background) await setLaunchAtLogin(true);
    if (close == CloseAction.quit) await setLaunchAtLogin(false);
  }

  Future<void> setMinimizeToTray(bool on) async {
    await _prefs.setBool(desktopMinimizeKey, on);
    state = (
      close: state.close,
      launchAtLogin: state.launchAtLogin,
      minimizeToTray: on,
    );
  }

  /// Opens the app at login; false when the system refused.
  Future<bool> setLaunchAtLogin(bool on) async {
    final ok = await ref.read(prayerDesktopProvider).setLaunchAtLogin(on);
    if (!ok) return false;
    await _prefs.setBool(desktopLoginKey, on);
    state = (
      close: state.close,
      launchAtLogin: on,
      minimizeToTray: state.minimizeToTray,
    );
    return true;
  }
}

/// Where the tray icon sits, in the interface language.
String desktopTrayPlace(AppLocalizations l) => switch (defaultTargetPlatform) {
  TargetPlatform.macOS => l.desktopPlaceMac,
  TargetPlatform.windows => l.desktopPlaceWindows,
  _ => l.desktopPlaceLinux,
};

/// Where a minimised window goes: the Dock or the taskbar.
String desktopTaskbar(AppLocalizations l) =>
    defaultTargetPlatform == TargetPlatform.macOS
    ? l.desktopTaskbarMac
    : l.desktopTaskbar;

/// Whether quitting now would lose an alert: prayer times (the app plays
/// the full adhan), the adhkar and salawat reminders, or on Linux any
/// reminder at all (only the running app shows them there).
bool desktopAlertsActive(
  PrayerSettings prayer,
  ({bool morningOn, bool eveningOn, bool salawatOn}) adhkar, {
  InAppNotices? inApp,
}) =>
    prayer.enabled ||
    adhkar.morningOn ||
    adhkar.eveningOn ||
    adhkar.salawatOn ||
    (inApp?.hasPending ?? false);

/// Keeps the tray, the close button, minimising and ⌘Q in line with the
/// choices; started once at launch on the desktop.
class DesktopBackgroundRuntime {
  DesktopBackgroundRuntime(this._c);

  final ProviderContainer _c;
  bool _asking = false;

  void start() {
    if (!isDesktopPlatform) return;
    unawaited(_apply());
    _c.listen(desktopBackgroundProvider, (_, _) => unawaited(_apply()));
    _c.listen(
      settingsProvider.select((s) => s.resolvedLocale),
      (_, _) => unawaited(_relabel()),
    );
    DesktopWindow.onClose = _onClose;
    DesktopWindow.onMinimize = _onMinimize;
    // The Mac's ⌘Q (and «إنهاء» in the Dock's menu).
    if (Platform.isMacOS) {
      AppLifecycleListener(onExitRequested: _onExitRequested);
    }
  }

  AppLocalizations get _l =>
      lookupAppLocalizations(_c.read(settingsProvider).resolvedLocale);

  PrayerDesktop get _desktop => _c.read(prayerDesktopProvider);

  void _labels() {
    final l = _l;
    _desktop
      ..labels = (
        show: l.prayerTrayShow,
        stop: l.adhanStop,
        quit: l.prayerTrayQuit,
      )
      ..tooltip = l.appTitle;
  }

  Future<void> _apply() async {
    _labels();
    await _desktop.setTray(
      desktopTrayWanted(_c.read(desktopBackgroundProvider)),
    );
  }

  Future<void> _relabel() async {
    _labels();
    await _desktop.relabel();
  }

  bool get _alertsActive {
    final a = _c.read(adhkarSettingsProvider);
    return desktopAlertsActive(_c.read(prayerSettingsProvider), (
      morningOn: a.morningOn,
      eveningOn: a.eveningOn,
      salawatOn: a.salawatOn,
    ), inApp: InAppNotices.instance);
  }

  /// Hides into the tray, showing the icon first when no setting keeps it
  /// (so the app is never left with no way back).
  Future<void> _toTray() async {
    await _desktop.setTray(true);
    await _desktop.hideToTray();
  }

  Future<void> _onMinimize() async {
    if (!_c.read(desktopBackgroundProvider).minimizeToTray) return;
    await _toTray();
  }

  Future<void> _onClose() async {
    if (_asking) return;
    switch (_c.read(desktopBackgroundProvider).close) {
      case CloseAction.background:
        await _toTray();
      case CloseAction.quit:
        await _desktop.quit();
      case CloseAction.ask:
        if (!_alertsActive) {
          // Nothing to lose: closes as it always did (the Mac keeps the app
          // in the Dock).
          if (Platform.isMacOS) {
            await windowManager.hide();
          } else {
            await _desktop.quit();
          }
          return;
        }
        final answer = await _askWith((context) => const DesktopCloseDialog());
        // Dismissed: the window stays open.
        if (answer == null) return;
        if (answer.remember) {
          await _c
              .read(desktopBackgroundProvider.notifier)
              .choose(answer.action);
        }
        if (answer.action == CloseAction.background) {
          await _toTray();
        } else {
          await _desktop.quit();
        }
    }
  }

  /// ⌘Q while an alert is on: quit, or keep running in the menu bar.
  Future<AppExitResponse> _onExitRequested() async {
    if (PrayerDesktop.quitting || _asking || !_alertsActive) {
      return AppExitResponse.exit;
    }
    // From the menu bar the window may be hidden: the question needs it.
    if (!await windowManager.isVisible()) await _desktop.showWindow();
    final answer = await _askWith((context) => const DesktopQuitDialog());
    switch (answer?.action) {
      case CloseAction.quit:
        return AppExitResponse.exit;
      case CloseAction.background:
        await _toTray();
        return AppExitResponse.cancel;
      default:
        return AppExitResponse.cancel;
    }
  }

  Future<DesktopCloseAnswer?> _askWith(WidgetBuilder dialog) async {
    final context = _c
        .read(appRouterProvider)
        .routerDelegate
        .navigatorKey
        .currentContext;
    if (context == null || !context.mounted) {
      return (action: CloseAction.quit, remember: false);
    }
    _asking = true;
    try {
      return await showDialog<DesktopCloseAnswer>(
        context: context,
        builder: dialog,
      );
    } finally {
      _asking = false;
    }
  }
}

typedef DesktopCloseAnswer = ({CloseAction action, bool remember});

/// «إبقاء تبيان يعمل في الخلفية؟», asked on closing the window while an
/// alert is on, until the reader keeps an answer.
class DesktopCloseDialog extends StatefulWidget {
  const DesktopCloseDialog({super.key});

  @override
  State<DesktopCloseDialog> createState() => _DesktopCloseDialogState();
}

class _DesktopCloseDialogState extends State<DesktopCloseDialog> {
  bool _remember = true;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    void answer(CloseAction a) => Navigator.pop<DesktopCloseAnswer>(context, (
      action: a,
      remember: _remember,
    ));
    return AlertDialog(
      key: const ValueKey('desktop-close-ask'),
      title: Text(l.desktopCloseAskTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.desktopCloseAskBody(desktopTrayPlace(l))),
          const SizedBox(height: 8),
          CheckboxListTile(
            key: const ValueKey('desktop-close-remember'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _remember,
            onChanged: (v) => setState(() => _remember = v ?? true),
            title: Text(l.desktopRememberChoice),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('desktop-close-quit'),
          onPressed: () => answer(CloseAction.quit),
          child: Text(l.desktopCloseQuit),
        ),
        FilledButton(
          key: const ValueKey('desktop-close-keep'),
          autofocus: true,
          onPressed: () => answer(CloseAction.background),
          child: Text(l.desktopCloseKeep),
        ),
      ],
    );
  }
}

/// «إنهاء تبيان؟», the Mac's ⌘Q while an alert is on.
class DesktopQuitDialog extends StatelessWidget {
  const DesktopQuitDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    void answer(CloseAction a) => Navigator.pop<DesktopCloseAnswer>(context, (
      action: a,
      remember: false,
    ));
    return AlertDialog(
      key: const ValueKey('desktop-quit-ask'),
      title: Text(l.desktopQuitAskTitle),
      content: Text(l.desktopQuitAskBody(desktopTrayPlace(l))),
      actions: [
        TextButton(
          key: const ValueKey('desktop-quit-quit'),
          onPressed: () => answer(CloseAction.quit),
          child: Text(l.prayerTrayQuit),
        ),
        FilledButton(
          key: const ValueKey('desktop-quit-keep'),
          autofocus: true,
          onPressed: () => answer(CloseAction.background),
          child: Text(l.desktopCloseKeep),
        ),
      ],
    );
  }
}

/// «على الكمبيوتر»: on closing the window, on minimising it, and opening
/// at login. In «المظهر» and in the prayer times' settings.
class DesktopBackgroundTiles extends ConsumerWidget {
  const DesktopBackgroundTiles({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isDesktopPlatform) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final muted = TextStyle(color: context.look.sub);
    final heading = Theme.of(context).textTheme.titleMedium;
    final s = ref.watch(desktopBackgroundProvider);
    final ctrl = ref.read(desktopBackgroundProvider.notifier);
    final place = desktopTrayPlace(l);
    Widget label(String text) => Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 0),
      child: Text(text, style: heading),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        label(l.desktopOnClose),
        RadioGroup<CloseAction>(
          groupValue: s.close,
          onChanged: (v) => v == null ? null : ctrl.choose(v),
          child: Column(
            children: [
              for (final (v, name, hint) in [
                (
                  CloseAction.background,
                  l.desktopCloseBackground,
                  l.desktopCloseBackgroundHint(place),
                ),
                (
                  CloseAction.quit,
                  l.desktopCloseQuitOption,
                  l.desktopCloseQuitHint,
                ),
                (
                  CloseAction.ask,
                  l.desktopCloseAskOption,
                  l.desktopCloseAskHint,
                ),
              ])
                RadioListTile<CloseAction>(
                  key: ValueKey('desktop-close.${v.name}'),
                  value: v,
                  title: Text(name),
                  subtitle: Text(hint, style: muted),
                ),
            ],
          ),
        ),
        label(l.desktopOnMinimize),
        RadioGroup<bool>(
          groupValue: s.minimizeToTray,
          onChanged: (v) => v == null ? null : ctrl.setMinimizeToTray(v),
          child: Column(
            children: [
              RadioListTile<bool>(
                key: const ValueKey('desktop-minimize.taskbar'),
                value: false,
                title: Text(l.desktopMinimizeNormal(desktopTaskbar(l))),
              ),
              RadioListTile<bool>(
                key: const ValueKey('desktop-minimize.tray'),
                value: true,
                title: Text(l.desktopMinimizeTray(place)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SwitchListTile(
          key: const ValueKey('desktop-launch-at-login'),
          secondary: const Icon(Icons.power_settings_new),
          title: Text(l.prayerLaunchAtLogin),
          value: s.launchAtLogin,
          onChanged: ctrl.setLaunchAtLogin,
        ),
        if (ref.watch(desktopShortcutSupportedProvider))
          ListTile(
            key: const ValueKey('desktop-shortcut-add'),
            leading: const Icon(Icons.shortcut),
            title: Text(l.desktopShortcutAdd),
            onTap: () async {
              final ok = await ref
                  .read(desktopShortcutProvider)
                  .create(l.appTitle);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                appToast(
                  content: Text(
                    ok ? l.desktopShortcutDone : l.desktopShortcutFailed,
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
