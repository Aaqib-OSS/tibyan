// Store screenshots (Play, App Store, AppGallery, Microsoft Store): the
// app's main screens on a real device or simulator, in the language given
// by --dart-define=SHOTS_LANG=ar|en (Arabic by default), the «هندسي» look
// and the light mode.
//
//   flutter test integration_test/store_shots_test.dart -d <device> \
//     --dart-define=SHOTS_LANG=en [--dart-define=SHOTS_SIZE=1600x2560]
//
// It changes the device's own app data (settings, reading place, prayer
// place): run it on a simulator or a test install made for it. Each
// picture is printed as base64 lines «PNG:<name>:<chunk>» and
// «PNGEND:<name>»; tools/store/join_shots.py joins them into files.
import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:tibyan/app.dart';
import 'package:tibyan/features/mushaf/mushaf_providers.dart'
    show userDatabaseProvider;
import 'package:tibyan/core/router/app_router.dart';
import 'package:tibyan/core/settings/app_settings.dart';
import 'package:tibyan/core/settings/settings_controller.dart';
import 'package:tibyan/core/theme/interface_style.dart';
import 'package:tibyan/features/adhkar/presentation/adhkar_screen.dart';
import 'package:tibyan/features/audio/recitation.dart';
import 'package:tibyan/features/hifz/data/memorize_prefs.dart';
import 'package:tibyan/features/khatm_dua/khatm_dua.dart';
import 'package:tibyan/features/khatma/khatma_providers.dart'
    show activityRepositoryProvider;
import 'package:tibyan/features/hifz/domain/memorize_session.dart';
import 'package:tibyan/features/mushaf/presentation/navigation.dart';
import 'package:tibyan/features/prayer/domain/prayer_settings.dart';
import 'package:tibyan/features/prayer/prayer_providers.dart';
import 'package:tibyan/features/prayer/presentation/prayer_times_screen.dart';
import 'package:tibyan/features/prayer/presentation/prayer_tracker_screen.dart';
import 'package:tibyan/features/prayer/presentation/qibla_screen.dart';
import 'package:tibyan/features/tasbih/presentation/tasbih_screen.dart';
import 'package:tibyan/main.dart' as app;

const _lang = String.fromEnvironment('SHOTS_LANG', defaultValue: 'ar');

// A tablet's or desktop window's pixel size (e.g. 1600x2560) laid out at 2
// pixels per point, drawn off screen on any device, with SHOTS_PAD pixels
// of status bar on top (0 for a desktop window). Empty: the device's own
// screen.
const _size = String.fromEnvironment('SHOTS_SIZE');
const _pad = int.fromEnvironment('SHOTS_PAD', defaultValue: 48);

// Only these pictures (comma-separated names, e.g. 09-qibla). Empty: all.
const _only = String.fromEnvironment('SHOTS_ONLY');

Future<void> pumpFor(WidgetTester t, Duration d) async {
  final end = DateTime.now().add(d);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

Future<void> snap(
  WidgetTester t,
  String name, {
  Duration wait = const Duration(seconds: 3),
}) async {
  if (_only.isNotEmpty && !_only.split(',').contains(name)) {
    await pumpFor(t, const Duration(milliseconds: 300));
    return;
  }
  await pumpFor(t, wait);
  final view = t.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  final px = view.flutterView.physicalSize;
  final image = await layer.toImage(Offset.zero & px, pixelRatio: 1);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final b64 = base64Encode(bytes!.buffer.asUint8List());
  for (var i = 0; i < b64.length; i += 2000) {
    // ignore: avoid_print
    print(
      'PNG:$_lang-$name:${b64.substring(i, (i + 2000).clamp(0, b64.length))}',
    );
    if (i % 200000 == 0) await Future<void>.delayed(Duration.zero);
  }
  // ignore: avoid_print
  print('PNGEND:$_lang-$name');
}

String lookupIqamaTitle(String lang) => lang == 'en' ? 'Iqama' : 'الإقامة';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store screenshots', (t) async {
    if (_size.isNotEmpty) {
      final wh = _size.split('x').map(double.parse).toList();
      t.view.physicalSize = Size(wh[0], wh[1]);
      t.view.devicePixelRatio = 2;
      t.view.padding = FakeViewPadding(top: _pad.toDouble());
      t.view.viewPadding = FakeViewPadding(top: _pad.toDouble());
    }
    unawaited(app.main());
    while (find.byType(TibyanApp).evaluate().isEmpty) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await pumpFor(t, const Duration(seconds: 3));
    final skip = find.byKey(const ValueKey('onboarding-skip-all'));
    if (skip.evaluate().isNotEmpty) {
      await t.tap(skip);
      await pumpFor(t, const Duration(seconds: 2));
    }
    final c = ProviderScope.containerOf(t.element(find.byType(TibyanApp)));
    final s = c.read(settingsProvider.notifier);
    final router = c.read(appRouterProvider);

    await s.setLanguage(
      _lang == 'en' ? LanguageSetting.en : LanguageSetting.ar,
    );
    await s.setInterfaceStyle(InterfaceStyle.handasi);
    await s.setMode(ModeSetting.light);
    await s.setEdition(MushafEdition.madina1441);
    // The «تبيان» heritage page frame.
    await s.setStyle('zakhrafa');
    // Reading Surah Al-Kahf, so home shows where the reader stopped.
    await c
        .read(userDatabaseProvider)
        .savePosition(
          edition: 'madina1441',
          view: 'page',
          surah: 18,
          ayah: 1,
          page: 293,
        );
    // Prayer times (and the qibla) for Cairo.
    await c
        .read(prayerSettingsProvider.notifier)
        .update(
          (x) => x.copyWith(
            enabled: true,
            place: const PrayerPlace(
              name: 'Cairo',
              arabicName: 'القاهرة',
              country: 'EG',
              lat: 30.0444,
              lon: 31.2357,
              timeZone: 'Africa/Cairo',
            ),
          ),
        );

    router.go('/');
    await snap(t, '01-home', wait: const Duration(seconds: 5));
    final list = find.byType(Scrollable).first;
    await t.drag(list, const Offset(0, -900));
    await snap(t, '02-home-sections');

    router.go(mushafLocation(293));
    await snap(t, '03-mushaf', wait: const Duration(seconds: 5));

    // The recitation with the verse lit, then stopped.
    final rec = c.read(recitationProvider.notifier);
    unawaited(rec.play(18, from: 1));
    router.go(mushafLocation(293));
    await snap(t, '04-listen', wait: const Duration(seconds: 12));
    await rec.stop();

    router.go('/mushaf/tafsir?s=18&a=10');
    await snap(t, '05-tafsir', wait: const Duration(seconds: 4));

    // Memorization: the words hidden but the first of each verse.
    await c.read(memorizePrefsProvider.notifier).setStyle(MaskStyle.firstWord);
    router.go('/mushaf?page=293&memorize=1&n=1');
    await snap(t, '06-memorize', wait: const Duration(seconds: 4));

    router.go(prayerTimesLocation);
    await snap(t, '07-prayer-times', wait: const Duration(seconds: 4));

    router.go('$prayerTimesLocation/adhan?p=maghrib');
    await snap(t, '08-adhan', wait: const Duration(seconds: 5));

    router.go(qiblaLocation);
    await snap(t, '09-qibla', wait: const Duration(seconds: 4));

    router.go(tasbihLocation);
    await snap(t, '10-tasbih', wait: const Duration(seconds: 5));

    router.go('$adhkarLocation?tab=morning');
    await snap(t, '11-adhkar');

    router.go(prayerTrackerLocation);
    await snap(t, '12-my-prayers');

    router.go('/settings');
    await snap(t, '13-settings');

    // 2.0: the suggestions card on home.
    router.go('/');
    await snap(t, '16-suggestions', wait: const Duration(seconds: 5));

    // The study view on a verse of al-Kahf.
    router.go('/mushaf?s=18&a=10&study=1&entry=home');
    await snap(t, '17-study', wait: const Duration(seconds: 5));

    // The iqama delays in the prayer settings.
    router.go('$prayerTimesLocation/settings');
    await pumpFor(t, const Duration(seconds: 2));
    final iqama = find.byKey(const ValueKey('iqama-value-fajr'));
    for (var i = 0; i < 30 && iqama.evaluate().isEmpty; i++) {
      final lists = find.byType(Scrollable).evaluate().toList();
      for (final e in lists) {
        await t.drag(find.byWidget(e.widget).first, const Offset(0, -300),
            warnIfMissed: false);
      }
      await pumpFor(t, const Duration(milliseconds: 200));
    }
    final title = find.text(lookupIqamaTitle(_lang));
    if (title.evaluate().isNotEmpty) {
      await t.ensureVisible(title.first);
    }
    await snap(t, '18-iqama');

    // A reader's own note on a verse: the verse lit on the page. The note
    // is a plain reminder, not a religious text.
    await c
        .read(activityRepositoryProvider)
        .addReflection(
          surah: 18,
          ayah: 2,
          text: _lang == 'en' ? 'Come back to this verse' : 'أعود إلى هذه الآية',
        );
    router.go(mushafLocation(293));
    await snap(t, '19-reflection', wait: const Duration(seconds: 5));

    // «دعاء ختم القرآن».
    router.go(khatmDuaLocation);
    await snap(t, '20-khatm', wait: const Duration(seconds: 3));

    // The home in the two other interface styles.
    for (final (style, tag) in [
      (InterfaceStyle.makhtuta, '14-home-makhtuta'),
      (InterfaceStyle.layli, '15-home-layli'),
    ]) {
      await s.setInterfaceStyle(style);
      router.go('/');
      await snap(t, tag, wait: const Duration(seconds: 4));
    }
    await s.setInterfaceStyle(InterfaceStyle.handasi);
  });
}
