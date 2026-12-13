import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/downloads/background_downloads.dart';
import 'package:tibyan/features/prayer/data/adhan_downloads.dart';
import 'package:tibyan/features/prayer/domain/prayer_settings.dart';
import 'package:tibyan/features/prayer/prayer_providers.dart';
import 'package:tibyan/features/prayer/services/prayer_native.dart';
import 'package:tibyan/features/prayer/services/prayer_runtime.dart';
import 'package:tibyan/features/suggestions/suggestion_providers.dart';

import '../downloads/background_downloads_test.dart' show FakeDownloader;
import '../features/prayer/prayer_calc_test.dart' show cairo;
import '../tasmee/tasmee_test_env.dart';

class _Adhan extends AdhanDownloads {
  _Adhan(Directory tmp)
    : super(
        downloads: BackgroundDownloads(downloader: FakeDownloader()),
        supportDir: () async => tmp,
        apple: false,
      );

  bool ready = false;

  @override
  Future<void> refresh() async {}

  @override
  bool isInstalled(String slug) => ready;
}

class _Native extends PrayerNative {
  @override
  Future<Map<String, bool>?> adhanHealth() async => const {};
}

void main() {
  late TasmeeTestData data;
  setUpAll(() => data = TasmeeTestData.open());
  tearDownAll(() => data.close());

  // After first setup the default adhan downloads quietly; the home card
  // «صوت الأذان غير محمَّل» stayed until the app was opened again.
  testWidgets('the adhan audio check reads again when a download ends', (
    tester,
  ) async {
    final tmp = Directory.systemTemp.createTempSync('adhan-card');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final adhan = _Adhan(tmp);
    const s = PrayerSettings(enabled: true, place: cairo);
    final container = await tasmeeContainer(
      tester,
      data,
      prefs: {prayerSettingsKey: s.encode()},
      overrides: [
        adhanDownloadsProvider.overrideWithValue(adhan),
        prayerNativeProvider.overrideWithValue(_Native()),
      ],
    );
    final sub = container.listen(adhanHealthProvider, (_, _) {});
    addTearDown(sub.close);
    final before = await tester.runAsync(
      () => container.read(adhanHealthProvider.future),
    );
    expect(before!.audio, isFalse);

    adhan.ready = true;
    adhan.changes.value++;
    final after = await tester.runAsync(
      () => container.read(adhanHealthProvider.future),
    );
    expect(after!.audio, isTrue);
    sub.close();
    container.dispose();
    await tester.pump(const Duration(minutes: 1));
  });
}
