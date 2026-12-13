import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/prayer/services/prayer_native.dart';
import 'package:tibyan/features/suggestions/domain/engine.dart';
import 'package:tibyan/features/suggestions/domain/signals.dart';
import 'package:tibyan/features/suggestions/domain/suggestion.dart';
import 'package:tibyan/features/suggestions/presentation/adhan_fix.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const engine = SuggestionEngine();
  final now = DateTime(2026, 12, 11, 20);
  final due = [
    DueReview(
      from: (surah: 67, ayah: 1),
      to: (surah: 67, ayah: 30),
      dueAt: now.subtract(const Duration(days: 9)),
    ),
  ];

  test('«الأذان» fires on a blocking check and names it', () {
    final s = SuggestionSignals(
      now: now,
      adhanHealth: const AdhanHealth(exact: false, fullScreen: false),
    );
    final list = engine.rank(s, const {});
    expect(list.first.kind, SuggestionKind.adhanHealth);
    expect(list.first.args['problem'], 'exact');
    expect(
      engine.adhanHealth(
        SuggestionSignals(now: now, adhanHealth: const AdhanHealth()),
      ),
      isNull,
    );
    // The battery alone is a soft warning: no card.
    expect(
      engine.adhanHealth(
        SuggestionSignals(
          now: now,
          adhanHealth: const AdhanHealth(battery: false),
        ),
      ),
      isNull,
    );
    // The adhan off: nothing to check.
    expect(engine.adhanHealth(SuggestionSignals(now: now)), isNull);
  });

  test('its priority wins; it is not switched off or snoozed away', () {
    final s = SuggestionSignals(
      now: now,
      due: due,
      adhanHealth: const AdhanHealth(fullScreen: false),
    );
    final key = engine.adhanHealth(s)!.key;
    final list = engine.rank(s, {
      SuggestionKind.adhanHealth.switchKey: const LearnedState(enabled: false),
      key: LearnedState(snoozeUntil: now.add(const Duration(days: 1))),
    });
    expect(list.first.kind, SuggestionKind.adhanHealth);
    expect(
      list.where((x) => x.kind == SuggestionKind.adhanHealth),
      hasLength(1),
    );
    expect(list.map((x) => x.kind), contains(SuggestionKind.memoryReview));
    expect(list.first.score, greaterThan(list[1].score));
  });

  test('the order of the problems', () {
    expect(
      const AdhanHealth(notifications: false, exact: false).blocking,
      AdhanProblem.notifications,
    );
    expect(
      const AdhanHealth(channel: false, fullScreen: false).blocking,
      AdhanProblem.channel,
    );
    expect(const AdhanHealth(battery: false).first, AdhanProblem.battery);
    // A missing recording blocks (a tone instead of the adhan), after
    // the system checks.
    expect(const AdhanHealth(audio: false).blocking, AdhanProblem.audio);
    expect(
      const AdhanHealth(fullScreen: false, audio: false).blocking,
      AdhanProblem.fullScreen,
    );
  });

  test('each fix button calls its own channel method', () async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('app.tibyan/prayer'), (
          c,
        ) async {
          calls.add(c.method);
          return null;
        });
    PrayerNative.androidForTest = true;
    addTearDown(() => PrayerNative.androidForTest = null);
    final native = PrayerNative(nativeForTest: true);
    var downloads = 0;
    for (final p in AdhanProblem.values) {
      await fixAdhanProblem(native, p, download: () async => downloads++);
    }
    // «حمِّل»: the recording, no system page.
    expect(downloads, 1);
    expect(calls, [
      'openNotificationSettings',
      'requestExact',
      'openChannelSettings',
      'requestFullScreen',
      'openBatterySettings',
    ]);
  });
}
