import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../prayer/domain/prayed_ask.dart' show prayedAskAction;
import '../../prayer/services/prayed_asks.dart'
    show keepPrayedFromPayload, prayedAskBackground, prayedAskCategory;

import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/platform/in_app_notices.dart';
import '../domain/reminder_plan.dart';

/// A reminder with its text, ready to schedule.
typedef ReminderNotice = ({
  PlannedReminder plan,
  String title,
  String body,
  String payload,
});

/// The Android channel of the khatma reminders (and one-off ones by
/// default).
const khatmaChannelId = 'app.tibyan.khatma';

/// Schedules the khatma reminders on the device.
abstract interface class ReminderScheduler {
  /// Replaces every scheduled khatma reminder with [notices].
  Future<void> replace(List<ReminderNotice> notices, {required String channel});

  /// Asks for permission to notify; false when refused.
  Future<bool> requestPermission();

  /// Whether notifying is already allowed, without asking.
  Future<bool> hasPermission();

  /// Called each time [requestPermission] is granted (reminders that wait
  /// for the permission are scheduled then).
  set onGranted(void Function()? handler);

  /// One reminder at [at] (a group khatma part); replaces one with [id].
  Future<void> scheduleOnce({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    required String payload,
    required String channel,
    String channelId = khatmaChannelId,
  });

  /// Cancels the one-off reminder [id].
  Future<void> cancelOnce(int id);

  /// The payload of the reminder that opened the app, if one did.
  Future<String?> launchPayload();

  /// Called with a reminder's payload when it is tapped while the app runs.
  set onTap(void Function(String payload)? handler);
}

/// Does nothing: tests, and platforms without notifications.
class NoReminders implements ReminderScheduler {
  final replaced = <List<ReminderNotice>>[];

  @override
  Future<void> replace(
    List<ReminderNotice> notices, {
    required String channel,
  }) async => replaced.add(notices);

  final once = <int, DateTime>{};

  /// What [hasPermission] answers (tests).
  bool permitted = true;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> hasPermission() async => permitted;

  @override
  set onGranted(void Function()? handler) {}

  @override
  Future<void> scheduleOnce({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    required String payload,
    required String channel,
    String channelId = khatmaChannelId,
  }) async {
    once[id] = at;
    onceChannels[id] = channelId;
  }

  /// Each one-off reminder's Android channel (tests).
  final onceChannels = <int, String>{};

  @override
  Future<void> cancelOnce(int id) async => once.remove(id);

  @override
  Future<String?> launchPayload() async => null;

  @override
  set onTap(void Function(String payload)? handler) {}
}

/// flutter_local_notifications: rolling per-plan reminders are inexact so
/// no exact-alarm permission is needed on Android.
class LocalReminderScheduler implements ReminderScheduler {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;
  void Function(String payload)? _onTap;

  /// After «نعم، صليت» was kept with the app running.
  static void Function()? onPrayed;

  /// The words of «نعم، صليت» on Apple, set before the first use (the
  /// category is registered once).
  static String prayedYesLabel = 'نعم، صليت';

  @override
  set onTap(void Function(String payload)? handler) => _onTap = handler;

  void Function()? _onGranted;

  @override
  set onGranted(void Function()? handler) => _onGranted = handler;

  @override
  Future<bool> hasPermission() async {
    if (!_supported) return false;
    // Windows and Linux ask nothing before notifying.
    if (_desktopNoAsk) return true;
    try {
      await _init();
      return switch (defaultTargetPlatform) {
        TargetPlatform.android =>
          await _plugin
                  .resolvePlatformSpecificImplementation<
                    AndroidFlutterLocalNotificationsPlugin
                  >()
                  ?.areNotificationsEnabled() ??
              false,
        TargetPlatform.macOS =>
          (await _plugin
                      .resolvePlatformSpecificImplementation<
                        MacOSFlutterLocalNotificationsPlugin
                      >()
                      ?.checkPermissions())
                  ?.isEnabled ??
              false,
        _ =>
          (await _plugin
                      .resolvePlatformSpecificImplementation<
                        IOSFlutterLocalNotificationsPlugin
                      >()
                      ?.checkPermissions())
                  ?.isEnabled ??
              false,
      };
    } catch (_) {
      return false;
    }
  }

  /// The plugin, initialised once: the prayer alerts share it (one
  /// initialisation keeps one tap handler for every notification).
  Future<FlutterLocalNotificationsPlugin> plugin() async {
    await _init();
    return _plugin;
  }

  /// «هل صليت؟»'s «نعم، صليت»: done in the background.
  static List<DarwinNotificationCategory> _categories() => [
    DarwinNotificationCategory(
      prayedAskCategory,
      actions: [
        DarwinNotificationAction.plain(prayedAskAction, prayedYesLabel),
      ],
    ),
  ];

  Future<void> _init() => _ready ??= () async {
    tzdata.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      // Unknown zone name: UTC offsets still follow the device's clock
      // closely enough for a daily reminder.
    }
    await _plugin.initialize(
      settings: InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_tibyan'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: _categories(),
        ),
        macOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: _categories(),
        ),
        linux: LinuxInitializationSettings(defaultActionName: 'Open'),
        windows: WindowsInitializationSettings(
          appName: 'Tibyan',
          appUserModelId: 'AhmedHelal.Tibyan',
          guid: '5b0f3c1e-8a4d-4c55-9a7e-2f6c1d9e4b21',
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        // «نعم، صليت» with the app running: kept, then taken in; no screen.
        if (r.actionId == prayedAskAction) {
          keepPrayedFromPayload(r.payload);
          onPrayed?.call();
          return;
        }
        final p = r.payload;
        if (p != null) _onTap?.call(p);
      },
      onDidReceiveBackgroundNotificationResponse: prayedAskBackground,
    );
  }();

  /// Reminders are scheduled by the system on the phones, the Mac and
  /// Windows (scheduled toasts). Linux has no system schedule: the running
  /// app shows them itself ([InAppNotices]), so they need it kept in the
  /// tray.
  bool get _supported => switch (defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.macOS ||
    TargetPlatform.windows => true,
    TargetPlatform.linux => InAppNotices.instance != null,
    _ => false,
  };

  bool get _desktopNoAsk =>
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;

  /// Linux: the app's own schedule.
  InAppNotices? get _inApp => defaultTargetPlatform == TargetPlatform.linux
      ? InAppNotices.instance
      : null;

  @override
  Future<bool> requestPermission() async {
    final granted = await _request();
    if (granted) _onGranted?.call();
    return granted;
  }

  Future<bool> _request() async {
    if (!_supported) return false;
    if (_desktopNoAsk) return true;
    await _init();
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          false;
    }
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                MacOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, sound: true) ??
          false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true) ??
        false;
  }

  /// Shows [n] now (Linux: an in-app notice whose time came).
  Future<void> showNow(InAppNotice n) async {
    await _init();
    await _plugin.show(
      id: n.id,
      title: n.title,
      body: n.body,
      notificationDetails: const NotificationDetails(
        linux: LinuxNotificationDetails(),
      ),
      payload: n.payload,
    );
  }

  @override
  Future<String?> launchPayload() async {
    if (!_supported) return null;
    await _init();
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp == true
        ? d?.notificationResponse?.payload
        : null;
  }

  @override
  Future<void> replace(
    List<ReminderNotice> notices, {
    required String channel,
  }) async {
    if (!_supported) return;
    bool mine(int id) =>
        (id >= reminderIdBase && id < reminderIdBase + reminderDaysAhead) ||
        (id >= khatmaReminderIdBase && id < khatmaReminderIdLimit);
    final inApp = _inApp;
    if (inApp != null) {
      inApp.cancelWhere(mine);
      for (final n in notices) {
        inApp.schedule(
          InAppNotice(
            id: n.plan.id,
            at: n.plan.at,
            title: n.title,
            body: n.body,
            payload: n.payload,
          ),
        );
      }
      return;
    }
    await _init();
    final pending = await _plugin.pendingNotificationRequests();
    for (final request in pending) {
      if (mine(request.id)) await _plugin.cancel(id: request.id);
    }
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'app.tibyan.khatma',
        channel,
        icon: 'ic_stat_tibyan',
        largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
        color: const Color(0xFF0F6660),
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(),
      macOS: const DarwinNotificationDetails(),
    );
    for (final n in notices) {
      try {
        await _plugin.zonedSchedule(
          id: n.plan.id,
          scheduledDate: tz.TZDateTime.from(n.plan.at, tz.local),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: n.title,
          body: n.body,
          payload: n.payload,
        );
      } catch (e) {
        // One the system refused (Windows: a time already past): the
        // others still go.
        debugPrint('reminder ${n.plan.id}: $e');
      }
    }
  }

  @override
  Future<void> scheduleOnce({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    required String payload,
    required String channel,
    String channelId = khatmaChannelId,
  }) async {
    if (!_supported) return;
    final inApp = _inApp;
    if (inApp != null) {
      inApp.schedule(
        InAppNotice(id: id, at: at, title: title, body: body, payload: payload),
      );
      return;
    }
    await _init();
    await _plugin.cancel(id: id);
    await _plugin.zonedSchedule(
      id: id,
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channel,
          icon: 'ic_stat_tibyan',
          color: const Color(0xFF0F6660),
        ),
        iOS: const DarwinNotificationDetails(),
        macOS: const DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
      payload: payload,
    );
  }

  @override
  Future<void> cancelOnce(int id) async {
    if (!_supported) return;
    final inApp = _inApp;
    if (inApp != null) return inApp.cancel(id);
    await _init();
    await _plugin.cancel(id: id);
  }
}
