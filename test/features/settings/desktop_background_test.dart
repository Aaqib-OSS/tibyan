import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tibyan/core/platform/in_app_notices.dart';
import 'package:tibyan/core/settings/settings_controller.dart';
import 'package:tibyan/features/prayer/domain/prayer_settings.dart';
import 'package:tibyan/features/prayer/prayer_providers.dart';
import 'package:tibyan/features/prayer/services/prayer_desktop.dart';
import 'package:tibyan/features/prayer/services/prayer_native.dart';
import 'package:tibyan/features/prayer/services/prayer_runtime.dart';
import 'package:tibyan/features/settings/desktop_background.dart';
import 'package:tibyan/l10n/app_localizations.dart';

class _FakeDesktop extends PrayerDesktop {
  _FakeDesktop() : super(PrayerNative());

  final login = <bool>[];

  @override
  Future<bool> setLaunchAtLogin(bool on) async {
    login.add(on);
    return true;
  }
}

const _off = (morningOn: false, eveningOn: false, salawatOn: false);

void main() {
  group('readDesktopBackground', () {
    test('nothing kept and no earlier tray: asks', () async {
      SharedPreferences.setMockInitialValues({});
      final s = readDesktopBackground(await SharedPreferences.getInstance());
      expect(s.close, CloseAction.ask);
      expect(s.launchAtLogin, isFalse);
    });

    test(
      'the prayer times\' tray carries over, with launch at login',
      () async {
        SharedPreferences.setMockInitialValues({
          prayerSettingsKey: const PrayerSettings(
            desktopAsked: true,
            tray: true,
            launchAtLogin: true,
          ).encode(),
        });
        final s = readDesktopBackground(await SharedPreferences.getInstance());
        expect(s.close, CloseAction.background);
        expect(s.launchAtLogin, isTrue);
      },
    );

    test('«ليس الآن» there leaves the question for the first close', () async {
      SharedPreferences.setMockInitialValues({
        prayerSettingsKey: const PrayerSettings(desktopAsked: true).encode(),
      });
      final s = readDesktopBackground(await SharedPreferences.getInstance());
      expect(s.close, CloseAction.ask);
    });

    test('a kept choice wins', () async {
      SharedPreferences.setMockInitialValues({
        desktopCloseKey: 'quit',
        desktopLoginKey: false,
        prayerSettingsKey: const PrayerSettings(tray: true).encode(),
      });
      final s = readDesktopBackground(await SharedPreferences.getInstance());
      expect(s.close, CloseAction.quit);
      expect(s.minimizeToTray, isFalse);
    });
  });

  group('desktopAlertsActive', () {
    test('nothing on: nothing to lose', () {
      expect(desktopAlertsActive(const PrayerSettings(), _off), isFalse);
    });

    test('prayer times or an adhkar reminder count', () {
      expect(
        desktopAlertsActive(const PrayerSettings(enabled: true), _off),
        isTrue,
      );
      expect(
        desktopAlertsActive(const PrayerSettings(), (
          morningOn: false,
          eveningOn: false,
          salawatOn: true,
        )),
        isTrue,
      );
    });

    test('Linux: any reminder the app keeps counts', () {
      final inApp = InAppNotices(show: (_) async {})
        ..schedule(
          InAppNotice(
            id: 1,
            at: DateTime.now().add(const Duration(days: 1)),
            title: 'k',
          ),
        );
      addTearDown(inApp.dispose);
      expect(
        desktopAlertsActive(const PrayerSettings(), _off, inApp: inApp),
        isTrue,
      );
    });
  });

  Future<(ProviderContainer, _FakeDesktop)> pump(
    WidgetTester tester,
    Widget child,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final fake = _FakeDesktop();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sp),
        prayerDesktopProvider.overrideWithValue(fake),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        ),
      ),
    );
    return (container, fake);
  }

  testWidgets('the first-close question returns the choice', (tester) async {
    // platform: windows
    DesktopCloseAnswer? got;
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => got = await showDialog<DesktopCloseAnswer>(
            context: context,
            builder: (_) => const DesktopCloseDialog(),
          ),
          child: const Text('close'),
        ),
      ),
    );
    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();
    expect(find.text('إبقاء تبيان يعمل في الخلفية؟'), findsOneWidget);
    expect(find.textContaining('بجانب الساعة'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('desktop-close-keep')));
    await tester.pumpAndSettle();
    expect(got, (action: CloseAction.background, remember: true));

    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();
    // «تذكّر اختياري» untouched: asked again next time.
    await tester.tap(find.byKey(const ValueKey('desktop-close-remember')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('desktop-close-quit')));
    await tester.pumpAndSettle();
    expect(got, (action: CloseAction.quit, remember: false));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('the choices are kept; staying opens the app at login', (
    tester,
  ) async {
    final (container, fake) = await pump(
      tester,
      const SingleChildScrollView(child: DesktopBackgroundTiles()),
    );
    DesktopBackground state() => container.read(desktopBackgroundProvider);
    final prefs = container.read(sharedPreferencesProvider);

    await tester.tap(find.byKey(const ValueKey('desktop-close.background')));
    await tester.pumpAndSettle();
    expect(state().close, CloseAction.background);
    expect(state().launchAtLogin, isTrue);
    expect(prefs.getString(desktopCloseKey), 'background');

    await tester.tap(find.byKey(const ValueKey('desktop-close.quit')));
    await tester.pumpAndSettle();
    expect(state().close, CloseAction.quit);
    expect(state().launchAtLogin, isFalse);

    await tester.tap(find.byKey(const ValueKey('desktop-close.ask')));
    await tester.pumpAndSettle();
    expect(state().close, CloseAction.ask);
    expect(fake.login, [true, false]);

    expect(desktopTrayWanted(state()), isFalse);
    await tester.tap(find.byKey(const ValueKey('desktop-minimize.tray')));
    await tester.pumpAndSettle();
    expect(state().minimizeToTray, isTrue);
    expect(prefs.getBool(desktopMinimizeKey), isTrue);
    expect(desktopTrayWanted(state()), isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('no switches on a phone', (tester) async {
    // platform: android
    await pump(tester, const DesktopBackgroundTiles());
    expect(find.byType(SwitchListTile), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
