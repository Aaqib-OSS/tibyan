import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/theme/theme_tokens.dart';
import 'package:tibyan/core/ui/look_kit.dart';
import 'package:tibyan/features/prayer/domain/prayer_settings.dart';
import 'package:tibyan/features/prayer/presentation/adhan_screen.dart';
import 'package:tibyan/features/settings/settings_screen.dart';
import 'package:tibyan/features/prayer/prayer_providers.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import '../features/prayer/prayer_calc_test.dart' show cairo;
import '../tasmee/tasmee_test_env.dart';

/// Not a test: renders the app-queue changes (390x844, Arabic, the app's
/// own fonts) into RENDER_APP_QUEUE_OUT (default build/app_queue/).
/// Runs only with RENDER_APP_QUEUE=1.
void main() {
  final run = Platform.environment['RENDER_APP_QUEUE'] == '1';
  final outPath =
      Platform.environment['RENDER_APP_QUEUE_OUT'] ?? 'build/app_queue';
  const phone = Size(390, 844);
  late TasmeeTestData data;
  setUpAll(() {
    tzdata.initializeTimeZones();
    if (run) data = TasmeeTestData.open();
  });
  tearDownAll(() {
    if (run) data.close();
  });

  Future<void> loadFonts(WidgetTester tester) => tester.runAsync(() async {
    final manifest = jsonDecode(
      await rootBundle.loadString('FontManifest.json'),
    ) as List<dynamic>;
    for (final f in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(f['family'] as String);
      for (final a in (f['fonts'] as List).cast<Map<String, dynamic>>()) {
        loader.addFont(rootBundle.load(Uri.decodeFull(a['asset'] as String)));
      }
      await loader.load();
    }
  });

  /// Mounts [screen] and writes it to `<out>/<name>.png`.
  Future<void> shot(
    WidgetTester tester,
    String name,
    Widget screen, {
    bool night = false,
    Map<String, Object> prefs = const {},
    Future<void> Function()? then,
  }) async {
    tester.view
      ..physicalSize = phone
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = await tasmeeContainer(tester, data, prefs: prefs);
    final key = GlobalKey();
    await tester.pumpWidget(
      tasmeeApp(
        container,
        LookTheme(child: screen),
        theme: tasmeeTheme(
          container,
          mode: night ? ThemeModeId.night : ThemeModeId.light,
        ),
        boundary: key,
      ),
    );
    await settle(tester);
    if (then != null) {
      await then();
      await settle(tester);
    }
    final object =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await object.toImage(pixelRatio: 2);
      final d = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return d!.buffer.asUint8List();
    });
    Directory(outPath).createSync(recursive: true);
    File('$outPath/$name.png').writeAsBytesSync(bytes!);
    await tester.pumpWidget(const SizedBox());
  }

  final prayerPrefs = {
    prayerSettingsKey: const PrayerSettings(
      enabled: true,
      place: cairo,
    ).encode(),
  };

  testWidgets('render: one adhan scene naming the missed one', (tester) async {
    await loadFonts(tester);
    await shot(
      tester,
      'adhan-missed',
      AdhanScreen(
        prayer: PrayerKind.dhuhr,
        at: DateTime.now().subtract(const Duration(minutes: 20)),
        missed: PrayerKind.fajr,
        missedAt: DateTime.now().subtract(const Duration(hours: 7)),
      ),
      prefs: prayerPrefs,
    );
  }, skip: !run);

  testWidgets('render: settings cards', (tester) async {
    await loadFonts(tester);
    for (final night in [false, true]) {
      final tag = night ? 'dark' : 'light';
      await shot(
        tester,
        'settings-cards-$tag',
        const SettingsScreen(),
        night: night,
        prefs: prayerPrefs,
      );
      for (final card in ['adhan', 'adhkar']) {
        await shot(
          tester,
          'settings-$card-open-$tag',
          const SettingsScreen(),
          night: night,
          prefs: prayerPrefs,
          then: () async {
            await tester.tap(find.byKey(ValueKey('settings-card.$card')));
          },
        );
      }
    }
  }, skip: !run);
}
