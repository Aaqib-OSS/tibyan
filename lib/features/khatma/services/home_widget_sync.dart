import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../../../core/platform/watch_bridge.dart';
import '../domain/day.dart';

/// What the home screen widget shows on one day.
/// [surah] is the name of the surah the portion starts in and [to] its
/// last page (the watch shows «ص ٢٢ ← ص ٢٤»). [dayOf] is the plan's day
/// («اليوم ١٢ من ٣٠», empty without an end date) and [share] that day's
/// place in the plan (0 … 1), the widget's progress bar.
typedef WidgetDay = ({
  String portion,
  String reference,
  int page,
  String surah,
  int to,
  String dayOf,
  double share,
});

/// The widget's data: today's portion and a verse reference, written ahead
/// for the coming days so the widget stays right when the app is not
/// opened (it picks the entry of the current day).
class WidgetData {
  const WidgetData({
    required this.title,
    required this.edition,
    required this.days,
    required this.idle,
    this.progress = 0,
  });

  final String title;

  /// The khatma's progress, 0 to 1 (the watch's ring).
  final double progress;
  final String edition;
  final Map<Day, WidgetDay> days;

  /// Shown on days with nothing due, or with no khatma.
  final String idle;
}

/// The URI a tap on the widget opens: `tibyan://khatma?page=12&edition=…`.
/// `homeWidget` marks it as a widget tap for the plugin on iOS.
Uri widgetUri(int page, String edition) => Uri(
  scheme: 'tibyan',
  host: 'khatma',
  queryParameters: {'page': '$page', 'edition': edition, 'homeWidget': ''},
);

/// What the actions widget's buttons do. Each opens the app on [route]
/// (`tibyan://action/<name>`); `portion_done` does not open it: the widget
/// queues it and the app applies it the next time it runs (see
/// [HomeWidgetSync.takePending]).
enum WidgetAction {
  continueReading('continue', '/mushaf?entry=widget'),
  listen('listen', '/mushaf?listen=1&entry=widget'),
  search('search', '/search'),
  khatma('khatma', '/khatma'),
  hifz('hifz', '/hifz'),
  tasbih('tasbih', '/tasbih'),
  portionDone('portion_done', '/khatma');

  const WidgetAction(this.key, this.route);
  final String key;
  final String route;

  static WidgetAction? of(String key) =>
      WidgetAction.values.where((a) => a.key == key).firstOrNull;
}

/// The action a `tibyan://action/<name>` URI names, if it is one.
WidgetAction? widgetActionOf(Uri? uri) => uri == null || uri.host != 'action'
    ? null
    : WidgetAction.of(uri.pathSegments.firstOrNull ?? '');

/// The keys the platform widgets read, in one flat map: `title`, `idle`,
/// `edition`, `progress` (percent), `days`, and per day `portion_`, `ref_`,
/// `uri_`, `surah_`, `from_`, `to_`, `dayof_` and `share_` (percent).
Map<String, String> widgetEntries(WidgetData data) => {
  'title': data.title,
  'idle': data.idle,
  'edition': data.edition,
  'progress': '${(data.progress.clamp(0.0, 1.0) * 100).floor()}',
  // One entry per day: `portion_yyyy-MM-dd` and so on.
  'days': [for (final d in data.days.keys) d.key].join(','),
  for (final MapEntry(key: d, value: v) in data.days.entries) ...{
    'portion_${d.key}': v.portion,
    'ref_${d.key}': v.reference,
    'uri_${d.key}': widgetUri(v.page, data.edition).toString(),
    'surah_${d.key}': v.surah,
    'from_${d.key}': '${v.page}',
    'to_${d.key}': '${v.to}',
    'dayof_${d.key}': v.dayOf,
    'share_${d.key}': '${(v.share.clamp(0.0, 1.0) * 100).round()}',
  },
};

abstract interface class HomeWidgetSync {
  Future<void> write(WidgetData data);

  /// The verse of the day's keys (verse_of_day.dart), and `lang`, which
  /// sets every widget's direction; all the widgets are redrawn.
  Future<void> writeVerses(Map<String, String> entries);

  /// Actions queued by the widget while the app was not running (a button
  /// that must not open it), oldest first; the queue is emptied.
  Future<List<WidgetAction>> takePending();

  /// The URI of the widget tap that opened the app, if one did.
  Future<Uri?> launchUri();

  /// Widget taps while the app runs.
  Stream<Uri?> get taps;

  /// Writes [bytes] as the file `<key>.<ext>` where the widgets can read
  /// it (the App Group on Apple platforms), and its path under [key]: the
  /// widgets' pictures and fonts (widget_look_sync.dart).
  Future<void> saveFile(String key, Uint8List bytes, String ext);

  /// Writes the looks' [entries] (the pictures' specs, `wl_app`) and
  /// redraws every widget.
  Future<void> writeLooks(Map<String, String> entries);

  /// Writes one picture's [spec] right after its picture, without
  /// redrawing: a widget drawn meanwhile never pairs the new picture with
  /// the old spec (the app may go to the background mid-way, where Android
  /// cannot draw and iOS suspends it).
  Future<void> saveLook(String key, String spec);

  /// «الصلاة القادمة»'s prayer times (prayer_widget_feed.dart), then that
  /// widget redrawn.
  Future<void> writePrayers(Map<String, String> entries);
}

class NoHomeWidget implements HomeWidgetSync {
  WidgetData? last;

  @override
  Future<void> write(WidgetData data) async => last = data;

  Map<String, String>? verses;

  @override
  Future<void> writeVerses(Map<String, String> entries) async =>
      verses = entries;

  @override
  Future<Uri?> launchUri() async => null;

  @override
  Stream<Uri?> get taps => const Stream.empty();

  final List<WidgetAction> pending = [];

  final Map<String, Uint8List> files = {};
  final Map<String, String> looks = {};

  @override
  Future<void> saveFile(String key, Uint8List bytes, String ext) async =>
      files['$key.$ext'] = bytes;

  final Map<String, String> prayers = {};

  @override
  Future<void> writePrayers(Map<String, String> entries) async =>
      prayers.addAll(entries);

  @override
  Future<void> writeLooks(Map<String, String> entries) async =>
      looks.addAll(entries);

  @override
  Future<void> saveLook(String key, String spec) async => looks[key] = spec;

  @override
  Future<List<WidgetAction>> takePending() async {
    final out = [...pending];
    pending.clear();
    return out;
  }
}

/// Whether [platform] has home screen widgets: Android and iOS through the
/// `home_widget` plugin, macOS through its own WidgetKit extension
/// ([MacHomeWidgetSync]). Windows, Linux and the web have none, and the
/// plugin has no implementation there (`MissingPluginException` on
/// `home_widget/updates`), so nothing may call it.
bool homeWidgetsSupported([TargetPlatform? platform, bool web = kIsWeb]) {
  if (web) return false;
  return switch (platform ?? defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.macOS => true,
    _ => false,
  };
}

/// Whether [platform] may call the `home_widget` plugin (Android, iOS).
bool homeWidgetPluginSupported([TargetPlatform? platform, bool web = kIsWeb]) {
  if (web) return false;
  final p = platform ?? defaultTargetPlatform;
  return p == TargetPlatform.android || p == TargetPlatform.iOS;
}

/// The widget sync for [platform]: the plugin on Android and iOS, the app's
/// own channel on macOS, and nothing on Windows, Linux and the web.
HomeWidgetSync homeWidgetSyncFor([
  TargetPlatform? platform,
  bool web = kIsWeb,
]) {
  if (homeWidgetPluginSupported(platform, web)) return PluginHomeWidgetSync();
  if (homeWidgetsSupported(platform, web)) return MacHomeWidgetSync();
  return NoHomeWidget();
}

/// The `home_widget` plugin: Android's `KhatmaWidgetProvider` and the iOS
/// `TibyanWidget` extension read these keys.
class PluginHomeWidgetSync implements HomeWidgetSync {
  /// iOS App Group shared with the widget extension (docs/HOME_WIDGET.md).
  static const appGroup = 'group.app.tibyan.tibyan';
  static const androidProvider = 'app.tibyan.tibyan.KhatmaWidgetProvider';
  static const iosKind = 'TibyanWidget';

  /// The actions widget: its own provider and extension.
  static const androidActionsProvider =
      'app.tibyan.tibyan.ActionsWidgetProvider';
  static const iosActionsKind = 'TibyanActionsWidget';

  /// «آية اليوم».
  static const androidVerseProvider = 'app.tibyan.tibyan.VerseWidgetProvider';
  static const iosVerseKind = 'TibyanVerseWidget';

  /// «المسبحة» (tasbih_platform.dart writes its count).
  static const androidTasbihProvider = 'app.tibyan.tibyan.TasbihWidgetProvider';
  static const iosTasbihKind = 'TibyanTasbihWidget';

  /// «الصلاة القادمة».
  static const androidPrayerProvider = 'app.tibyan.tibyan.PrayerWidgetProvider';
  static const iosPrayerKind = 'TibyanPrayerWidget';

  @override
  Future<void> writePrayers(Map<String, String> entries) async {
    if (!_supported) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await HomeWidget.setAppGroupId(appGroup);
      }
      for (final MapEntry(key: k, value: v) in entries.entries) {
        await HomeWidget.saveWidgetData<String>(k, v);
      }
      await HomeWidget.updateWidget(
        qualifiedAndroidName: androidPrayerProvider,
        iOSName: iosPrayerKind,
      );
    } catch (_) {
      // No widget support (or the extension is not set up yet).
    }
  }

  /// The plugin exists on Android and iOS only; elsewhere every call is a
  /// no-op (no `MissingPluginException`).
  bool get _supported => homeWidgetPluginSupported();

  @override
  Future<void> saveFile(String key, Uint8List bytes, String ext) async {
    if (!_supported) return;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await HomeWidget.setAppGroupId(appGroup);
    }
    await HomeWidget.saveFile(key, bytes, extension: ext);
  }

  @override
  Future<void> saveLook(String key, String spec) async {
    if (!_supported) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await HomeWidget.setAppGroupId(appGroup);
      }
      await HomeWidget.saveWidgetData<String>(key, spec);
    } on Object {
      // Written again with the rest at the end.
    }
  }

  @override
  Future<void> writeLooks(Map<String, String> entries) async {
    if (!_supported) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await HomeWidget.setAppGroupId(appGroup);
      }
      for (final MapEntry(key: k, value: v) in entries.entries) {
        await HomeWidget.saveWidgetData<String>(k, v);
      }
      for (final (android, ios) in [
        (androidVerseProvider, iosVerseKind),
        (androidProvider, iosKind),
        (androidActionsProvider, iosActionsKind),
        (androidTasbihProvider, iosTasbihKind),
        (androidPrayerProvider, iosPrayerKind),
      ]) {
        await HomeWidget.updateWidget(
          qualifiedAndroidName: android,
          iOSName: ios,
        );
      }
    } catch (_) {
      // No widget support (or the extension is not set up yet).
    }
  }

  @override
  Future<void> writeVerses(Map<String, String> entries) async {
    if (!_supported) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await HomeWidget.setAppGroupId(appGroup);
      }
      for (final MapEntry(key: k, value: v) in entries.entries) {
        await HomeWidget.saveWidgetData<String>(k, v);
      }
      for (final (android, ios) in [
        (androidVerseProvider, iosVerseKind),
        (androidProvider, iosKind),
        (androidActionsProvider, iosActionsKind),
      ]) {
        await HomeWidget.updateWidget(
          qualifiedAndroidName: android,
          iOSName: ios,
        );
      }
    } catch (_) {
      // No widget support (or the extension is not set up yet).
    }
  }

  @override
  Future<void> write(WidgetData data) async {
    // The watch shows today's portion from the same keys.
    await WatchBridge.push(widgetEntries(data));
    if (!_supported) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await HomeWidget.setAppGroupId(appGroup);
      }
      for (final MapEntry(key: k, value: v) in widgetEntries(data).entries) {
        await HomeWidget.saveWidgetData<String>(k, v);
      }
      await HomeWidget.updateWidget(
        qualifiedAndroidName: androidProvider,
        iOSName: iosKind,
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName: androidActionsProvider,
        iOSName: iosActionsKind,
      );
    } catch (_) {
      // No widget support (or the iOS extension is not set up yet).
    }
  }

  @override
  Future<Uri?> launchUri() async {
    if (!_supported) return null;
    try {
      return await HomeWidget.initiallyLaunchedFromHomeWidget();
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<Uri?> get taps =>
      _supported ? HomeWidget.widgetClicked : const Stream<Uri?>.empty();

  @override
  Future<List<WidgetAction>> takePending() async {
    if (!_supported) return const [];
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await HomeWidget.setAppGroupId(appGroup);
      }
      final raw = await HomeWidget.getWidgetData<String>(pendingKey);
      if (raw == null || raw.isEmpty) return const [];
      await HomeWidget.saveWidgetData<String>(pendingKey, '');
      return parsePending(raw);
    } catch (_) {
      return const [];
    }
  }
}

/// The key the widgets append queued actions to (comma separated).
const pendingKey = 'pending_actions';

List<WidgetAction> parsePending(String raw) => [
  for (final k in raw.split(',')) ?WidgetAction.of(k.trim()),
];

/// macOS: the system's WidgetKit widgets read the same keys from the App
/// Group, written through the app's own channel (`home_widget` has no
/// macOS support), and the app's `tibyan://` links arrive on it too.
class MacHomeWidgetSync implements HomeWidgetSync {
  MacHomeWidgetSync() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'link') {
        _links.add(Uri.tryParse(call.arguments as String? ?? ''));
      }
    });
  }

  static const _channel = MethodChannel('app.tibyan/widget');
  final _links = StreamController<Uri?>.broadcast();

  @override
  Future<void> write(WidgetData data) async {
    try {
      await _channel.invokeMethod<void>('save', widgetEntries(data));
    } catch (_) {
      // No widget extension in this build.
    }
  }

  @override
  Future<void> writeVerses(Map<String, String> entries) async {
    try {
      await _channel.invokeMethod<void>('save', entries);
    } catch (_) {
      // No widget extension in this build.
    }
  }

  @override
  Future<Uri?> launchUri() async {
    try {
      final link = await _channel.invokeMethod<String>('initialLink');
      return link == null ? null : Uri.tryParse(link);
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<Uri?> get taps => _links.stream;

  // The Mac app is not suspended mid-way, and each `save` here reloads
  // every widget: the specs go together at the end (writeLooks).
  @override
  Future<void> saveLook(String key, String spec) async {}

  @override
  Future<void> saveFile(String key, Uint8List bytes, String ext) => _channel
      .invokeMethod<void>('saveFile', {'key': key, 'ext': ext, 'bytes': bytes});

  @override
  Future<void> writeLooks(Map<String, String> entries) => writeVerses(entries);

  @override
  Future<void> writePrayers(Map<String, String> entries) =>
      writeVerses(entries);

  @override
  Future<List<WidgetAction>> takePending() async {
    try {
      final raw = await _channel.invokeMethod<String>('takePending');
      return raw == null ? const [] : parsePending(raw);
    } catch (_) {
      return const [];
    }
  }
}
