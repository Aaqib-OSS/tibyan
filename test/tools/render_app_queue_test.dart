import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/suggestions/suggestion_providers.dart';
import 'package:tibyan/features/suggestions/presentation/home_plans_card.dart';
import 'package:tibyan/features/adhkar/presentation/adhkar_settings_screen.dart';
import 'package:tibyan/features/prayer/domain/hijri_occasions.dart'
    show gregorianOf;
import 'package:tibyan/features/prayer/presentation/hijri_calendar_screen.dart';
import 'package:tibyan/core/theme/theme_tokens.dart';
import 'package:tibyan/core/ui/look_kit.dart';
import 'package:tibyan/features/prayer/domain/prayer_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tibyan/features/prayer/presentation/adhan_screen.dart';
import 'package:tibyan/features/settings/settings_screen.dart';
import 'package:tibyan/features/prayer/presentation/prayer_settings_screen.dart';
import 'package:tibyan/features/prayer/services/prayer_native.dart';
import 'package:tibyan/features/prayer/services/prayer_runtime.dart';
import 'package:tibyan/features/hifz/hifz_providers.dart';
import 'package:tibyan/features/home/hijri_chip.dart';
import 'package:tibyan/features/home/home_screen.dart';
import 'package:tibyan/features/home/occasion_icons.dart';
import 'package:tibyan/features/prayer/domain/countdown_occasions.dart';
import 'package:tibyan/l10n/app_localizations.dart';
import 'package:tibyan/features/home/whats_new.dart';
import 'package:tibyan/features/khatma/khatma_providers.dart';
import 'package:tibyan/features/mushaf/mushaf_providers.dart';
import 'package:tibyan/features/prayer/prayer_providers.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import 'old_occasion_icons.dart';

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
    List overrides = const [],
    Future<void> Function()? then,
    double pixelRatio = 2,
  }) async {
    tester.view
      ..physicalSize = phone
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = await tasmeeContainer(
      tester,
      data,
      prefs: prefs,
      overrides: overrides,
    );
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
      final image = await object.toImage(pixelRatio: pixelRatio);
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
          card == 'adhan'
              ? const PrayerSettingsScreen()
              : const AdhkarSettingsScreen(),
          night: night,
          prefs: prayerPrefs,
        );
      }
    }
  }, skip: !run);

  final homeOverrides = [
    suggestionsProvider.overrideWith((ref) async => const []),
    homePlansProvider.overrideWith((ref, s) async => const HomePlans()),
    khatmaStatusProvider.overrideWith((ref) async => null),
    srsItemsProvider.overrideWith((ref) => Stream.value(const [])),
    journeyProvider.overrideWithValue((memorized: 0, mastered: 0)),
    juzLadderProvider.overrideWithValue((
      memorized: List.filled(30, 0.0),
      mastered: List.filled(30, 0.0),
    )),
    bookmarkSetsProvider.overrideWith((ref) => Stream.value(const [])),
  ];
  final homePrefs = <String, Object>{
    whatsNewSeenKey: whatsNewId,
    'crash.consentAsked': true,
    'settings.interfaceStyle': 'handasi',
    ...prayerPrefs,
  };

  testWidgets('render: the pinned home bar', (tester) async {
    await loadFonts(tester);
    debugHijriChipNow = DateTime(2026, 12, 8, 9, 41);
    addTearDown(() => debugHijriChipNow = null);
    for (final night in [false, true]) {
      final tag = night ? 'dark' : 'light';
      for (final scrolled in [false, true]) {
        await shot(
          tester,
          'home-bar-${scrolled ? 'scrolled' : 'top'}-$tag',
          const HomeScreen(),
          night: night,
          prefs: homePrefs,
          overrides: homeOverrides,
          then: scrolled
              ? () async {
                  final list = find
                      .descendant(
                        of: find.byType(PinnedHomeBar),
                        matching: find.byType(Scrollable),
                      )
                      .first;
                  tester.state<ScrollableState>(list).position.jumpTo(420);
                  await tester.pump(const Duration(milliseconds: 300));
                }
              : null,
        );
      }
    }
  }, skip: !run);

  testWidgets('render: salawat with the adhan', (tester) async {
    await loadFonts(tester);
    for (final night in [false, true]) {
      final tag = night ? 'dark' : 'light';
      for (final place in [SalawatPlacement.before, SalawatPlacement.after]) {
        final prefs = {
          prayerSettingsKey: PrayerSettings(
            enabled: true,
            place: cairo,
            salawatAdhan: place,
            salawatSkip: const {PrayerKind.fajr},
          ).encode(),
        };
        await shot(
          tester,
          'salawat-${place.name}-$tag',
          const PrayerSettingsScreen(),
          night: night,
          prefs: prefs,
          then: () async {
            final sw = find.byKey(const ValueKey('prayer-salawat'));
            await tester.scrollUntilVisible(sw, 200);
            await Scrollable.ensureVisible(tester.element(sw), alignment: .1);
          },
        );
      }
      await shot(
        tester,
        'salawat-per-prayer-$tag',
        const PrayerSettingsScreen(),
        night: night,
        prefs: {
          prayerSettingsKey: const PrayerSettings(
            enabled: true,
            place: cairo,
            salawatAdhan: SalawatPlacement.before,
            salawatSkip: {PrayerKind.fajr},
          ).encode(),
        },
        then: () async {
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('prayer-salawat-isha')),
            200,
          );
        },
      );
    }
  }, skip: !run);

  testWidgets('render: the order after the adhan', (tester) async {
    await loadFonts(tester);
    for (final night in [false, true]) {
      await shot(
        tester,
        'order-${night ? 'dark' : 'light'}',
        const PrayerSettingsScreen(),
        night: night,
        prefs: {
          prayerSettingsKey: const PrayerSettings(
            enabled: true,
            place: cairo,
            duaAfter: true,
            salawatAdhan: SalawatPlacement.after,
          ).encode(),
        },
        then: () async {
          final sw = find.byKey(const ValueKey('prayer-salawat'));
          await tester.scrollUntilVisible(sw, 200);
          await Scrollable.ensureVisible(tester.element(sw), alignment: .1);
        },
      );
    }
  }, skip: !run);

  testWidgets('render: the adhan scene names what plays', (tester) async {
    await loadFonts(tester);
    const minute = Duration(minutes: 1);
    for (final night in [false, true]) {
      for (final (name, ago) in [
        ('adhan', Duration.zero),
        ('dua', const Duration(seconds: 70)),
        ('salawat', const Duration(seconds: 130)),
      ]) {
        await shot(
          tester,
          '194-$name-${night ? 'dark' : 'light'}',
          AdhanScreen(
            prayer: PrayerKind.maghrib,
            at: DateTime(2026, 12, 8, 17),
          ),
          night: night,
          prefs: {
            prayerSettingsKey: const PrayerSettings(
              enabled: true,
              place: cairo,
              duaAfter: true,
              salawatAdhan: SalawatPlacement.after,
            ).encode(),
          },
          then: () async {
            final c = ProviderScope.containerOf(
              tester.element(find.byType(AdhanScreen)),
            );
            c.read(prayerNativeProvider).session.value = AdhanSession([
              (kind: AdhanPartKind.adhan, slug: 'refaat', length: minute),
              (kind: AdhanPartKind.dua, slug: 'refaat', length: minute),
              (kind: AdhanPartKind.salawat, slug: 'refaat', length: minute),
            ], DateTime.now().subtract(ago));
          },
        );
      }
    }
  }, skip: !run);

  testWidgets('render: the occasion marks', (tester) async {
    await loadFonts(tester);
    for (final night in [false, true]) {
      await shot(
        tester,
        'occasion-icons-${night ? 'dark' : 'light'}',
        Builder(
          builder: (context) {
            final l = AppLocalizations.of(context);
            return Scaffold(
              body: SafeArea(
                child: GridView.count(
                  crossAxisCount: 3,
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final o in CountdownOccasion.values)
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          OccasionIcon(o, size: 48),
                          const SizedBox(height: 6),
                          OccasionIcon(o, size: 14),
                          const SizedBox(height: 6),
                          Text(
                            countdownName(l, o),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        pixelRatio: 1,
        night: night,
      );
    }
  }, skip: !run);

  testWidgets('render: old and new marks', (tester) async {
    await loadFonts(tester);
    await shot(
      tester,
      'icons-compare',
      Builder(
        builder: (context) {
          final l = AppLocalizations.of(context);
          return Scaffold(
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  for (final o in CountdownOccasion.values)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 110,
                            child: Text(
                              countdownName(l, o),
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                          OldOccasionIcon(o, size: 48),
                          const SizedBox(width: 6),
                          OldOccasionIcon(o, size: 14),
                          const Spacer(),
                          const Icon(Icons.arrow_back, size: 16),
                          const Spacer(),
                          OccasionIcon(o, size: 48),
                          const SizedBox(width: 6),
                          OccasionIcon(o, size: 14),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
      pixelRatio: 1,
    );
  }, skip: !run);

  testWidgets('render: an occasion today', (tester) async {
    await loadFonts(tester);
    debugHijriChipNow = DateTime(2027, 2, 8, 9, 41); // 1 Ramadan 1448
    addTearDown(() => debugHijriChipNow = null);
    for (final night in [false, true]) {
      await shot(
        tester,
        'home-bar-today-${night ? 'dark' : 'light'}',
        const HomeScreen(),
        night: night,
        prefs: homePrefs,
        overrides: homeOverrides,
      );
    }
  }, skip: !run);

  testWidgets('render: al-Isra today on the chip', (tester) async {
    await loadFonts(tester);
    final isra = gregorianOf(1448, 7, 27, 0);
    debugHijriChipNow = DateTime(isra.year, isra.month, isra.day, 9, 41);
    addTearDown(() => debugHijriChipNow = null);
    for (final night in [false, true]) {
      await shot(
        tester,
        'home-bar-isra-${night ? 'dark' : 'light'}',
        const HomeScreen(),
        night: night,
        prefs: homePrefs,
        overrides: homeOverrides,
      );
    }
  }, skip: !run);

  testWidgets('render: the calendar with ranges and marks', (tester) async {
    await loadFonts(tester);
    final eid = gregorianOf(1448, 10, 5, 0);
    for (final night in [false, true]) {
      await shot(
        tester,
        'calendar-${night ? 'dark' : 'light'}',
        HijriCalendarScreen(
          now: DateTime.utc(eid.year, eid.month, eid.day, 10),
        ),
        night: night,
        prefs: prayerPrefs,
        then: () async {
          final grid = find.byKey(const ValueKey('hijri-month-title'));
          await Scrollable.ensureVisible(tester.element(grid), alignment: .02);
        },
      );
    }
  }, skip: !run);
}
