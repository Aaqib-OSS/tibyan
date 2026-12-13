import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tibyan/core/settings/settings_controller.dart';
import 'package:tibyan/core/theme/theme_registry.dart';
import 'package:tibyan/features/suggestions/domain/journey.dart';
import 'package:tibyan/features/suggestions/presentation/mushaf_map_screen.dart';
import 'package:tibyan/features/suggestions/suggestion_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // al-Fatiha: verse ids 1..7.
  test('a reading counts only when one session reaches the last verse', () {
    expect(wholeReadings([], 1, 7), 0);
    // Opened twenty times, never to the end: no reading.
    expect(wholeReadings(List.filled(20, {1, 2, 3}), 1, 7), 0);
    // Read to the end twice, opened once more.
    expect(
      wholeReadings(
        [
          {1, 2, 3, 4, 5, 6, 7},
          {1, 2},
          {5, 6, 7},
        ],
        1,
        7,
      ),
      2,
    );
  });

  test('the read step is done after one whole reading', () {
    final j = buildJourney(
      surah: 1,
      ayahs: 7,
      readSessions: 1,
      readShare: 1,
      listened: 0,
      tafsirOpened: 0,
      notes: 0,
      memorized: 0,
      recited: 0,
    );
    expect(j.steps.first.done, isTrue);
    expect(j.steps.first.count, 1);
  });

  test(
    'the plans card has its own switch, apart from the suggestions',
    () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          themeRegistryProvider.overrideWithValue(
            await ThemeRegistry.load(rootBundle),
          ),
        ],
      );
      addTearDown(c.dispose);
      await c.read(suggestionsCardProvider.notifier).set(false);
      expect(c.read(homePlansCardProvider), isTrue);
      await c.read(homePlansCardProvider.notifier).set(false);
      expect(c.read(homePlansCardProvider), isFalse);
      expect(sp.getBool(homePlansCardKey), isFalse);
    },
  );

  test('night map: read cells are brighter than unread ones', () {
    // Night looks: a dark-teal accent and a dim line.
    for (final (accent, line) in [
      (const Color(0xFF2E7D6B), const Color(0xFF3A3F44)),
      (const Color(0xFFC9A45C), const Color(0xFF2B2B2B)),
      (const Color(0xFF1F4E79), const Color(0xFF34383C)),
    ]) {
      final read = readCellColor(accent, line, dark: true);
      expect(
        read.computeLuminance(),
        greaterThan(line.computeLuminance()),
        reason: '$accent',
      );
      expect(read.a, 1.0);
    }
  });
}
