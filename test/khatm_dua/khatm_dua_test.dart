import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/db/content_database.dart';
import 'package:tibyan/core/flags/feature_flags.dart';
import 'package:tibyan/core/theme/app_theme.dart';
import 'package:tibyan/core/theme/theme_registry.dart';
import 'package:tibyan/core/theme/theme_tokens.dart';
import 'package:tibyan/features/khatm_dua/khatm_dua.dart';
import 'package:tibyan/features/mushaf/data/mushaf_repository.dart';
import 'package:tibyan/features/mushaf/mushaf_providers.dart';
import 'package:tibyan/l10n/app_localizations.dart';

/// «دعاء ختم القرآن»: the approved text verbatim, the ayah from content.db.
void main() {
  test('the bundled dua is SOURCE.md paragraph for paragraph', () {
    final source = File('assets/khatm_dua/SOURCE.md').readAsLinesSync();
    final paras = [
      for (final l in source.skip(4))
        if (l.trim().isNotEmpty) l,
    ];
    expect(paras, hasLength(12));
    final dua = KhatmDua.fromJson(
      jsonDecode(File('assets/khatm_dua/ar.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    expect(dua.before, paras.sublist(0, 10));
    expect(dua.after, paras.sublist(11));
    expect((dua.ayahSurah, dua.ayahNumber, dua.fromWord), (2, 201, 4));
    // The ayah is not taken from the file.
    expect(dua.before.any((p) => p.contains('﴿')), isFalse);
    expect(dua.after.any((p) => p.contains('﴿')), isFalse);
  });

  KhatmDua bundled() => KhatmDua.fromJson(
    jsonDecode(File('assets/khatm_dua/ar.json').readAsStringSync())
        as Map<String, dynamic>,
  );

  late ContentDatabase db;
  setUpAll(() {
    db = ContentDatabase(
      NativeDatabase(
        File('assets/db/content.db'),
        setup: (raw) => raw.execute('PRAGMA query_only = ON'),
      ),
    );
  });
  tearDownAll(() => db.close());

  Future<void> pump(
    WidgetTester tester, {
    required String lang,
    ThemeModeId mode = ThemeModeId.light,
    double scale = 1,
    bool audio = false,
  }) async {
    final registry = (await tester.runAsync(
      () => ThemeRegistry.load(rootBundle),
    ))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contentDatabaseProvider.overrideWithValue(db),
          khatmDuaProvider.overrideWith((ref) => bundled()),
          featureFlagsProvider.overrideWithValue(
            FeatureFlags({'khatm_dua_audio': audio}),
          ),
        ],
        child: MaterialApp(
          locale: Locale(lang),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: buildTheme(
            style: registry.byId(registry.defaultStyleId),
            mode: mode,
            uiFont: UiFont.changa,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(body: KhatmDuaPage()),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  for (final lang in ['ar', 'en']) {
    for (final mode in [ThemeModeId.light, ThemeModeId.night]) {
      testWidgets('$lang ${mode.name}: the dua, the ayah and the source line', (
        tester,
      ) async {
        await pump(tester, lang: lang, mode: mode, scale: 2);
        final l = await AppLocalizations.delegate.load(Locale(lang));
        expect(find.text(l.khatmDuaTitle), findsOneWidget);
        expect(
          find.textContaining('اللَّهُمَّ ارْحَمْنِي بِالقُرْءَانِ'),
          findsOneWidget,
        );
        // The dua stays Arabic in English too.
        final first = tester.widget<Text>(
          find.textContaining('اللَّهُمَّ ارْحَمْنِي'),
        );
        expect(
          Directionality.of(
            tester.element(find.textContaining('اللَّهُمَّ ارْحَمْنِي')),
          ),
          TextDirection.rtl,
        );
        expect(first.style?.fontFamily, isNull); // the app's font, unchanged
        final row = await tester.runAsync(
          () => MushafRepository(db).ayah(2, 201),
        );
        final ayah = tester.widget<Text>(
          find.byKey(const ValueKey('khatm-dua-ayah')),
        );
        final words = row!.displayBody.split(' ');
        expect(ayah.data, '﴿${words.sublist(3).join(' ')}﴾');
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('khatm-dua-source')),
          300,
        );
        expect(find.text(l.khatmDuaSource), findsOneWidget);
        expect(find.byKey(const ValueKey('khatm-dua-play')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the play button waits behind its flag', (tester) async {
    await pump(tester, lang: 'ar', audio: true);
    expect(find.byKey(const ValueKey('khatm-dua-play')), findsOneWidget);
  });
}
