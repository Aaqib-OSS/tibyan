import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tibyan/app.dart';
import 'package:tibyan/core/db/content_database.dart';
import 'package:tibyan/core/db/user_database.dart';
import 'package:tibyan/core/flags/feature_flags.dart';
import 'package:tibyan/core/router/app_router.dart';
import 'package:tibyan/core/settings/settings_controller.dart';
import 'package:tibyan/core/theme/theme_registry.dart';
import 'package:tibyan/features/home/whats_new.dart';
import 'package:tibyan/features/khatm_dua/khatm_dua.dart';
import 'package:tibyan/features/mushaf/mushaf_providers.dart';

import '../testing/bundled_pages.dart';

/// The khatm dua past the last page, and back from «ابدأ الحفظ».
void main() {
  late ContentDatabase db;
  late Directory root;
  setUpAll(() {
    db = ContentDatabase(
      NativeDatabase(
        File('assets/db/content.db'),
        setup: (raw) => raw.execute('PRAGMA query_only = ON'),
      ),
    );
    // The new Madina edition's last pages, as an installed pack.
    root = Directory.systemTemp.createTempSync('flows');
    final dir = Directory(p.join(root.path, 'packs', 'pages-hafs-1441-v1'))
      ..createSync(recursive: true);
    final zip = bundledPagesArchive();
    for (final name in ['602.svg.xz', '603.svg.xz', '604.svg.xz']) {
      final entry = zip.findFile(name)!;
      File(p.join(dir.path, entry.name)).writeAsBytesSync(entry.content);
    }
    File(p.join(dir.path, '.installed')).writeAsStringSync('test');
  });
  tearDownAll(() => db.close());

  Future<(ProviderContainer, UserDatabase)> start(WidgetTester tester) async {
    // The screen stays on while reading: answer the wakelock plugin.
    for (final m in ['toggle', 'isEnabled']) {
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.$m',
        (_) async => const StandardMessageCodec().encodeMessage(<Object?>[
          m == 'isEnabled' ? false : null,
        ]),
      );
    }
    SharedPreferences.setMockInitialValues({
      'settings.onboardingDone': true,
      'settings.language': 'ar',
      whatsNewSeenKey: whatsNewId,
    });
    final registry = (await tester.runAsync(
      () => ThemeRegistry.load(rootBundle),
    ))!;
    final flags = (await tester.runAsync(() => FeatureFlags.load(rootBundle)))!;
    final prefs = await SharedPreferences.getInstance();
    final user = UserDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(user.close));
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(
      overrides: [
        themeRegistryProvider.overrideWithValue(registry),
        featureFlagsProvider.overrideWithValue(flags),
        sharedPreferencesProvider.overrideWithValue(prefs),
        contentDatabaseProvider.overrideWithValue(db),
        userDatabaseProvider.overrideWithValue(user),
        packRootProvider.overrideWithValue(root),
        readingPositionProvider.overrideWith((ref) => Stream.value(null)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const TibyanApp()),
    );
    await tester.pump(const Duration(seconds: 2));
    return (container, user);
  }

  Future<void> settle(WidgetTester tester, [Finder? until]) async {
    for (var i = 0; i < 40; i++) {
      if (until != null && until.evaluate().isNotEmpty) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('past the last page: the khatm dua; the place stays 604', (
    tester,
  ) async {
    final (container, user) = await start(tester);
    container.read(appRouterProvider).go('/mushaf?page=604');
    await settle(tester);
    expect(find.byType(KhatmDuaPage), findsNothing);
    // The mushaf opens from the right: the left arrow goes forward.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    // Turning onto al-Nas: the congratulation sheet, with the dua.
    await settle(tester, find.byKey(const ValueKey('khatm-congrats-dua')));
    expect(find.byKey(const ValueKey('khatm-congrats-dua')), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    expect(find.byKey(const ValueKey('khatm-congrats')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await settle(tester);
    // The dua is the page on screen now.
    expect(
      tester.getRect(find.byType(KhatmDuaPage)).center.dx,
      closeTo(215, 2),
    );
    final position = await tester.runAsync(user.position);
    expect(position?.page, 604);
  });

  testWidgets('back from «ابدأ الحفظ» returns to the hifz plan', (
    tester,
  ) async {
    final (container, _) = await start(tester);
    final router = container.read(appRouterProvider);
    router.go('/');
    await settle(tester);
    unawaited(router.push('/hifz/plan'));
    await settle(tester);
    // What «ابدأ الحفظ» pushes (hifz_plan_screen.dart).
    unawaited(
      router.push(
        '/mushaf?s=114&a=1&memorize=1&from=114:1&to=114:6&entry=home',
      ),
    );
    await settle(tester);
    expect(router.state.uri.path, '/mushaf');
    // Android's Back.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(router.state.uri.path, '/hifz/plan');
  });
}
