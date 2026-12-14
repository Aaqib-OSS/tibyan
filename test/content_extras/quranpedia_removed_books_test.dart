import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tibyan/core/settings/settings_controller.dart';
import 'package:tibyan/core/theme/theme_registry.dart';
import 'package:tibyan/features/content_extras/tafsir_library.dart';

/// The books Quranpedia removed on 30 Nov 2026 (329, 347, 468).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('no removed book is in the library', () {
    final ids = {for (final s in tafsirLibraryPacks) s.id};
    expect(ids.intersection(quranpediaRemovedPackIds), isEmpty);
    expect(lowCoverageAllowed.intersection(quranpediaRemovedPackIds), isEmpty);
  });

  test('an installed copy of a removed book is deleted on start', () async {
    final root = Directory.systemTemp.createTempSync('removed_books');
    addTearDown(() => root.deleteSync(recursive: true));
    for (final id in [...quranpediaRemovedPackIds, 'tafsir-qp-4']) {
      Directory('${root.path}/$id').createSync();
    }
    await removeStaleTafsirPacks(root, tafsirLibraryPacks);
    for (final id in quranpediaRemovedPackIds) {
      expect(Directory('${root.path}/$id').existsSync(), isFalse, reason: id);
    }
    expect(Directory('${root.path}/tafsir-qp-4').existsSync(), isTrue);
  });

  test('a chosen or hidden removed book is forgotten', () async {
    SharedPreferences.setMockInitialValues({
      'settings.tafsirChoice': 'pack:tafsir-qp-347',
      'settings.hiddenBookTafsirs': ['pack:tafsir-qp-329', 'pack:tafsir-qp-4'],
    });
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
    await forgetRemovedTafsirPacks(c.read(settingsProvider.notifier));
    final s = c.read(settingsProvider);
    expect(s.tafsirChoice, isNull);
    expect(s.hiddenBookTafsirs, {'pack:tafsir-qp-4'});
    expect(sp.getString('settings.tafsirChoice'), isNull);
  });

  test('another choice is kept', () async {
    SharedPreferences.setMockInitialValues({
      'settings.tafsirChoice': 'pack:tafsir-qp-4',
    });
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
    await forgetRemovedTafsirPacks(c.read(settingsProvider.notifier));
    expect(c.read(settingsProvider).tafsirChoice, 'pack:tafsir-qp-4');
  });

  test('the release check fails on a removed book', () async {
    final dir = Directory.systemTemp.createTempSync('qp_manifest');
    addTearDown(() => dir.deleteSync(recursive: true));
    final manifest = File('${dir.path}/manifest.json')
      ..writeAsStringSync('{"removed_books": [{"books": [329, 347, 468, 4]}]}');
    final r = await Process.run('python3', [
      'tools/build_quranpedia_tafsir_packs.py',
      'check',
      manifest.path,
    ]);
    // 4 (al-Tabari) is in the library: the check must fail.
    expect(r.exitCode, isNot(0));
    expect('${r.stderr}', contains('[4]'));
    manifest.writeAsStringSync(
      '{"removed_books": [{"books": [329, 347, 468]}]}',
    );
    final ok = await Process.run('python3', [
      'tools/build_quranpedia_tafsir_packs.py',
      'check',
      manifest.path,
    ]);
    expect(ok.exitCode, 0, reason: '${ok.stdout}${ok.stderr}');
  });
}
