import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/theme/app_theme.dart';
import 'package:tibyan/core/theme/theme_registry.dart';
import 'package:tibyan/core/theme/theme_tokens.dart';
import 'package:tibyan/core/ui/settings_guide.dart';
import 'package:tibyan/core/ui/settings_guides.dart';
import 'package:tibyan/l10n/app_localizations.dart';
import 'package:tibyan/l10n/app_localizations_ar.dart';
import 'package:tibyan/l10n/app_localizations_en.dart';

/// The «كيف؟» sheet: light, night, 2x text and English. With
/// `RENDER_GUIDE=dir` it also saves each as a PNG there.
void main() {
  final renderTo = Platform.environment['RENDER_GUIDE'];

  test('every topic has steps on every platform and phone maker', () {
    for (final l in [AppLocalizationsAr(), AppLocalizationsEn()]) {
      for (final topic in GuideTopic.values) {
        for (final platform in GuidePlatform.values) {
          for (final oem in GuideOem.values) {
            final steps = guideSteps(l, topic, platform: platform, oem: oem);
            expect(steps, isNotEmpty, reason: '$topic $platform $oem');
            for (final s in steps) {
              expect(s.highlight, inInclusiveRange(0, s.rows.length - 1));
              expect(s.text.trim(), isNotEmpty);
            }
          }
        }
      }
    }
  });

  test('phone makers get their own battery wording', () {
    final l = AppLocalizationsAr();
    String last(GuideOem oem) => guideSteps(
      l,
      GuideTopic.battery,
      oem: oem,
    ).last.rows.firstWhere((r) => r.on).label;
    expect(last(GuideOem.aosp), l.gmUnrestricted);
    expect(last(GuideOem.samsung), 'غير مقيَّد');
    expect(last(GuideOem.xiaomi), 'لا قيود');
    expect(last(GuideOem.huawei), 'إدارة يدوية');
    expect(oemOf('samsung'), GuideOem.samsung);
    expect(oemOf('Xiaomi'), GuideOem.xiaomi);
    expect(oemOf('HUAWEI'), GuideOem.huawei);
    expect(oemOf('motorola'), GuideOem.aosp);
  });

  testWidgets('the guide sheet in light, night, 2x and English', (
    tester,
  ) async {
    if (renderTo != null) {
      await tester.runAsync(() async {
        final manifest = jsonDecode(
          await rootBundle.loadString('FontManifest.json'),
        ) as List<dynamic>;
        for (final f in manifest.cast<Map<String, dynamic>>()) {
          final loader = FontLoader(f['family'] as String);
          for (final a in (f['fonts'] as List).cast<Map<String, dynamic>>()) {
            loader.addFont(
              rootBundle.load(Uri.decodeFull(a['asset'] as String)),
            );
          }
          await loader.load();
        }
      });
    }
    final registry = (await tester.runAsync(
      () => ThemeRegistry.load(rootBundle),
    ))!;
    addTearDown(tester.view.reset);
    tester.view
      ..physicalSize = const Size(393, 852)
      ..devicePixelRatio = 1;

    Future<void> shot(
      String name, {
      bool night = false,
      double scale = 1,
      String locale = 'ar',
    }) async {
      final key = GlobalKey();
      var opened = 0;
      var checked = 0;
      final l = locale == 'ar' ? AppLocalizationsAr() : AppLocalizationsEn();
      final guide = SettingsGuide(
        steps: guideSteps(l, GuideTopic.battery),
        open: () async => opened++,
        isFixed: () async {
          checked++;
          return true;
        },
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: Locale(locale),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: buildTheme(
              style: registry.byId(registry.styles.first.id),
              mode: night ? ThemeModeId.night : ThemeModeId.light,
              uiFont: UiFont.changa,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => showSettingsGuide(context, guide),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('settings-guide-sheet')),
        findsOneWidget,
      );
      expect(find.text(l.guideOpen), findsOneWidget);
      expect(find.text(l.guideSheetTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (renderTo != null) {
        await tester.runAsync(() async {
          final object =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await object.toImage(pixelRatio: 2);
          final d = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          Directory(renderTo).createSync(recursive: true);
          File('$renderTo/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
        });
      }
      // «افتح الإعداد» opens the link; back from the settings, the check
      // runs again and «تمّ» closes the sheet.
      await tester.tap(find.byKey(const ValueKey('settings-guide-open')));
      await tester.pump();
      expect(opened, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(checked, 1);
      expect(find.byKey(const ValueKey('settings-guide-done')), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings-guide-sheet')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }

    await shot('guide_light');
    await shot('guide_night', night: true);
    await shot('guide_light_x2', scale: 2);
    await shot('guide_light_en', locale: 'en');
  });
}
