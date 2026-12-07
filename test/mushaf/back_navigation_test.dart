import 'dart:io';

import 'package:drift/native.dart';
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
import 'package:tibyan/features/mushaf/data/page_pack.dart';
import 'package:tibyan/features/mushaf/mushaf_providers.dart';
import 'package:tibyan/core/settings/app_settings.dart';
import 'package:flutter/foundation.dart';

import '../testing/bundled_pages.dart';

/// Android's Back on the mushaf opened on its own (nothing under it):
/// the menus go first, then home; the app is never closed. Both editions.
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
    root = Directory.systemTemp.createTempSync('mushaf_back');
    // The bundled pages stand in for both Madina editions' packs.
    final zip = bundledPagesArchive();
    for (final id in [PagePackSpec.madina1441.id, PagePackSpec.madina1405.id]) {
      final dir = Directory(p.join(root.path, 'packs', id))
        ..createSync(recursive: true);
      for (final entry in zip.files) {
        File(p.join(dir.path, entry.name)).writeAsBytesSync(entry.content);
      }
      File(p.join(dir.path, '.installed')).writeAsStringSync('test');
    }
  });
  tearDownAll(() => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<ProviderContainer> open(
    WidgetTester tester,
    Size size,
    int page, {
    Map<String, Object> prefs = const {},
  }) async {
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
      ...prefs,
    });
    final registry = (await tester.runAsync(
      () => ThemeRegistry.load(rootBundle),
    ))!;
    final flags = (await tester.runAsync(() => FeatureFlags.load(rootBundle)))!;
    final sp = await SharedPreferences.getInstance();
    final user = UserDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(user.close));
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        themeRegistryProvider.overrideWithValue(registry),
        featureFlagsProvider.overrideWithValue(flags),
        sharedPreferencesProvider.overrideWithValue(sp),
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
    container.read(appRouterProvider).go('/mushaf?page=$page');
    await settle(tester);
    return container;
  }

  bool chromeShown() => find
      .byWidgetPredicate((w) => w.runtimeType.toString() == '_BottomControls')
      .evaluate()
      .isNotEmpty;

  // The two Madina editions behave the same.
  for (final edition in [MushafEdition.madina1441, MushafEdition.madina1405]) {
    testWidgets('${edition.name}: back hides the menus, then goes home', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final exits = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') exits.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      const size = Size(412, 915);
      final container = await open(
        tester,
        size,
        50,
        prefs: {'settings.edition': edition.name},
      );
      final router = container.read(appRouterProvider);
      String at() => router.routerDelegate.currentConfiguration.uri.path;
      expect(at(), '/mushaf');
      if (!chromeShown()) {
        await tester.tapAt(const Offset(206, 4));
        await settle(tester);
      }
      expect(chromeShown(), isTrue);

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(chromeShown(), isFalse, reason: 'back hides the menus');
      expect(at(), '/mushaf', reason: 'and stays on the page');

      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(at(), '/', reason: 'then goes home');
      expect(exits, isEmpty);
      // Home's own delayed work runs out before the test ends.
      await tester.pump(const Duration(seconds: 7));
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
