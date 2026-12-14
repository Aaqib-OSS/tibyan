import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/settings/settings_controller.dart';
import 'package:tibyan/core/theme/app_theme.dart';
import 'package:tibyan/core/theme/interface_style.dart';
import 'package:tibyan/core/theme/theme_tokens.dart';
import 'package:tibyan/core/ui/look_kit.dart';
import 'package:tibyan/features/suggestions/domain/hifz_plan.dart';
import 'package:tibyan/features/suggestions/domain/journey.dart';
import 'package:tibyan/features/suggestions/domain/mushaf_map.dart';
import 'package:tibyan/features/suggestions/domain/ramadan_plan.dart';
import 'package:tibyan/features/suggestions/domain/signals.dart';
import 'package:tibyan/features/suggestions/domain/suggestion.dart';
import 'package:tibyan/features/suggestions/presentation/compare_verses_screen.dart';
import 'package:tibyan/features/suggestions/presentation/hifz_plan_screen.dart';
import 'package:tibyan/features/suggestions/presentation/home_plans_card.dart';
import 'package:tibyan/features/suggestions/presentation/journey_screen.dart';
import 'package:tibyan/features/suggestions/presentation/mushaf_map_screen.dart';
import 'package:tibyan/features/suggestions/presentation/ramadan_plan_screen.dart';
import 'package:tibyan/features/suggestions/presentation/suggestion_card.dart';
import 'package:tibyan/features/suggestions/presentation/suggestion_text.dart';
import 'package:tibyan/features/suggestions/presentation/suggestions_settings_screen.dart';
import 'package:tibyan/l10n/app_localizations.dart';

import '../tasmee/tasmee_test_env.dart';

/// The card, «لماذا؟», the settings, the hifz plan, the journey, the map,
/// the Ramadan plan and the two similar verses, in light and dark, and at
/// text size 200%: each draws without an overflow or an error. With
/// `SUGGESTIONS_SHOTS=<folder>`, each is also saved there as a picture.
void main() {
  final shots = Platform.environment['SUGGESTIONS_SHOTS'];
  late TasmeeTestData data;
  setUpAll(() => data = TasmeeTestData.open(pages: const []));
  tearDownAll(() => data.close());

  final now = DateTime(2026, 12, 10, 20);
  final samples = <Suggestion>[
    Suggestion(
      kind: SuggestionKind.memoryReview,
      subject: '67',
      route: '/tasmee?fs=67&fa=1&ts=67&ta=30',
      score: 1,
      args: const {'surah': 67, 'days': 9},
      reasons: const [
        SuggestionReason(ReasonId.srsDue, {'days': 9}),
      ],
    ),
    const Suggestion(
      kind: SuggestionKind.mutashabihat,
      subject: 'p',
      route: '/hifz/similar?a=2:48&b=2:123',
      score: 0.9,
      args: {
        'surahA': 2,
        'ayahA': 48,
        'surahB': 2,
        'ayahB': 123,
        'sessions': 3,
      },
      reasons: [
        SuggestionReason(ReasonId.confusedTwice, {'sessions': 3}),
      ],
    ),
    const Suggestion(
      kind: SuggestionKind.weeklySummary,
      subject: 'w',
      route: '/tasmee?fs=36&fa=1&ts=36&ta=83',
      secondaryRoute: '/khatma/reports/weekly',
      score: 0.8,
      args: {'pages': 32, 'days': 5, 'surahs': 4, 'weakest': 36},
      reasons: [SuggestionReason(ReasonId.friday)],
    ),
  ];

  final plan = buildHifzPlan(
    now: now,
    sessions: [
      for (var w = 0; w < 6; w++)
        (
          at: now.subtract(Duration(days: 7 * w + 1)),
          accuracy: [0.82, 0.72, 0.9, 0.86, 0.8, 0.84][w],
        ),
    ],
    memorized: {for (var a = 1; a <= 12; a++) '78:$a'},
    surahAyahs: {for (var s = 1; s <= 114; s++) s: 30, 78: 40},
    due: [
      DueReview(
        from: (surah: 67, ayah: 1),
        to: (surah: 67, ayah: 30),
        dueAt: now.subtract(const Duration(hours: 3)),
      ),
      DueReview(
        from: (surah: 68, ayah: 1),
        to: (surah: 68, ayah: 52),
        dueAt: now.subtract(const Duration(hours: 1)),
      ),
    ],
    weakVerses: 9,
  );
  final journey = buildJourney(
    surah: 67,
    ayahs: 30,
    readSessions: 3,
    readShare: 1,
    listened: 2,
    tafsirOpened: 1,
    notes: 0,
    memorized: 0,
    recited: 0,
  );
  final map = buildMushafMap(
    cellsOfVerse: [
      for (var i = 0; i < 604; i++) [i + 1],
    ],
    verses: [for (var i = 0; i < 604; i++) (surah: 1, ayah: 1)],
    firstCell: 1,
    lastCell: 604,
    bySurah: false,
    readIds: {for (var i = 1; i <= 412; i++) i},
    memorizedIds: {for (var i = 582; i <= 604; i++) i},
    reviewIds: {for (var i = 1; i <= 412; i += 23) i, 585, 590, 600},
  );
  final ramadan = buildRamadanPlan(
    khatmas: 2,
    start: DateTime(2027, 2, 8),
    daysBefore: 14,
    hijriYear: 1448,
    minutesPerPage: 2,
  );

  final screens = <String, Widget Function()>{
    'card': () => Builder(
      builder: (context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SuggestionPager(
            suggestions: samples,
            surface: (child) => Material(
              color: context.look.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.look.radius),
                side: BorderSide(color: context.look.line),
              ),
              child: child,
            ),
          ),
          HomePlansCard(
            surah: 67,
            surface: (child) => Material(
              color: context.look.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.look.radius),
                side: BorderSide(color: context.look.line),
              ),
              child: child,
            ),
          ),
        ],
      ),
    ),
    'plans': () => Builder(
      builder: (context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          HomePlansCard(
            surah: 2,
            surface: (child) => Material(
              color: context.look.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.look.radius),
                side: BorderSide(color: context.look.line),
              ),
              child: child,
            ),
          ),
        ],
      ),
    ),
    'why': () => Builder(
      builder: (context) => Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          color: context.look.surface,
          child: WhySheet(
            suggestion: samples.first,
            text: suggestionText(context, samples.first, null),
          ),
        ),
      ),
    ),
    'settings': () => const SuggestionsSettingsScreen(),
    'hifz_plan': () => Builder(
      builder: (context) => Scaffold(
        backgroundColor: context.look.bg,
        body: SafeArea(child: HifzPlanView(plan: plan)),
      ),
    ),
    'journey': () => Builder(
      builder: (context) => Scaffold(
        backgroundColor: context.look.bg,
        body: SafeArea(child: JourneyView(journey: journey)),
      ),
    ),
    'map': () => Builder(
      builder: (context) => Scaffold(
        backgroundColor: context.look.bg,
        body: SafeArea(child: MushafMapView(map: map)),
      ),
    ),
    'ramadan': () => Builder(
      builder: (context) => Scaffold(
        backgroundColor: context.look.bg,
        body: SafeArea(child: RamadanPlanView(plan: ramadan)),
      ),
    ),
    'similar': () => const CompareVersesScreen(
      a: (surah: 2, ayah: 48),
      b: (surah: 2, ayah: 123),
    ),
  };

  for (final MapEntry(key: name, value: screen) in screens.entries) {
    for (final (mode, scale, lang, style) in [
      (ThemeModeId.light, 1.0, 'ar', defaultInterfaceStyle),
      (ThemeModeId.night, 1.0, 'ar', defaultInterfaceStyle),
      (ThemeModeId.light, 2.0, 'ar', defaultInterfaceStyle),
      if (name == 'plans' || name == 'card')
        (ThemeModeId.light, 1.0, 'en', defaultInterfaceStyle),
      if (name == 'plans' || name == 'settings') ...[
        (ThemeModeId.night, 1.0, 'ar', InterfaceStyle.makhtuta),
        (ThemeModeId.light, 1.0, 'ar', InterfaceStyle.layli),
        (ThemeModeId.night, 2.0, 'ar', InterfaceStyle.layli),
      ],
    ]) {
      final label =
          '${name}_${mode.name}${scale > 1 ? '_x2' : ''}'
          '${lang == 'en' ? '_en' : ''}'
          '${style == defaultInterfaceStyle ? '' : '_${style.name}'}';
      testWidgets(label, (tester) async {
        final container = await tasmeeContainer(
          tester,
          data,
          overrides: [
            homePlansProvider.overrideWith(
              (ref, surah) async => const HomePlans(
                due: 2,
                newVerses: 5,
                readShare: .12,
                strip: [
                  1, 1, .8, .4, .2, 0, 0, .1, 0, 0, 0, 0, 0, 0, 0, //
                  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, .5, 1, 1,
                ],
                journeyDone: 2,
                journeySteps: 6,
              ),
            ),
          ],
        );
        if (shots != null) {
          await tester.runAsync(() async {
            final manifest = jsonDecode(
              await rootBundle.loadString('FontManifest.json'),
            ) as List<dynamic>;
            for (final f in manifest.cast<Map<String, dynamic>>()) {
              final loader = FontLoader(f['family'] as String);
              for (final a
                  in (f['fonts'] as List).cast<Map<String, dynamic>>()) {
                loader.addFont(
                  rootBundle.load(Uri.decodeFull(a['asset'] as String)),
                );
              }
              await loader.load();
            }
          });
        }
        // The settings whole, down to its buttons.
        tester.view.physicalSize =
            Size(393, name == 'settings' ? 1900 : 852) * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        final theme = buildTheme(
          style: container.read(themeRegistryProvider).byId('zakhrafa'),
          mode: mode,
          uiFont: container.read(settingsProvider).uiFont,
          interfaceStyle: style,
        );
        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                locale: Locale(lang),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                theme: theme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: LookTheme(child: screen()),
              ),
            ),
          ),
        );
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
        if (shots == null) return;
        final object =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final bytes = await tester.runAsync(() async {
          final image = await object.toImage(pixelRatio: 2);
          final d = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          return d!.buffer.asUint8List();
        });
        Directory(shots).createSync(recursive: true);
        File('$shots/$label.png').writeAsBytesSync(bytes!);
      });
    }
  }
}
