import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tibyan/core/theme/interface_style.dart';
import 'package:tibyan/core/theme/theme_tokens.dart';
import 'package:tibyan/features/home_widgets/widget_art.dart';
import 'package:tibyan/features/home_widgets/widget_look_sync.dart';
import 'package:tibyan/features/khatma/services/home_widget_sync.dart';
import 'package:tibyan/features/prayer/domain/prayer_settings.dart';
import 'package:tibyan/l10n/app_localizations.dart';

/// The faces drawn per look; «الصلاة القادمة» is drawn per prayer.
final _lookFaces = WidgetFace.values.where((f) => f != WidgetFace.prayer);

void main() {
  final ar = lookupAppLocalizations(const Locale('ar'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('variants: every style light and night, and the app\'s white', () {
    final base = widgetVariants(InterfaceStyle.handasi, ThemeModeId.night);
    expect(base, hasLength(6));
    final white = widgetVariants(InterfaceStyle.layli, ThemeModeId.white);
    expect(white, hasLength(7));
    expect(white.last, (InterfaceStyle.layli, ThemeModeId.white));
    expect(
      widgetArtKey(
        WidgetFace.verse,
        WidgetShape.medium,
        InterfaceStyle.makhtuta,
        ThemeModeId.light,
      ),
      'wl_verse_medium_makhtuta_light',
    );
  });

  test('specs: slots inside the picture, buttons at the reading end', () {
    for (final style in InterfaceStyle.values) {
      for (final mode in ThemeModeId.values) {
        final look = widgetLook(style, mode);
        for (final face in _lookFaces) {
          for (final shape in widgetShapesFor(face)) {
            for (final l in [ar, en]) {
              final art = buildWidgetArt(face, shape, look, l);
              final spec = jsonDecode(art.spec('x.png')) as Map;
              for (final s in spec['slots'] as List) {
                final m = s as Map;
                final x = m['x'] as double, y = m['y'] as double;
                final w = m['w'] as double, h = m['h'] as double;
                expect(x >= 0 && y >= 0 && w > 0 && h > 0, isTrue);
                expect(x + w <= 1.0001 && y + h <= 1.0001, isTrue);
              }
              expect(art.taps, isNotEmpty);
            }
          }
        }
      }
    }
    // The verse reads right to left even in English; its «استمع» is at
    // the end, the left.
    final verse = buildWidgetArt(
      WidgetFace.verse,
      WidgetShape.medium,
      widgetLook(InterfaceStyle.handasi, ThemeModeId.light),
      en,
    );
    expect(verse.rtl, isTrue);
    expect(verse.taps['button']!.center.dx, lessThan(182));
    // The khatma in English: left to right, the whole widget opens the
    // portion; its share is a ring around the panel's star and a percent.
    final khatma = buildWidgetArt(
      WidgetFace.khatma,
      WidgetShape.medium,
      widgetLook(InterfaceStyle.layli, ThemeModeId.night),
      en,
    );
    expect(khatma.rtl, isFalse);
    expect(khatma.taps['button'], Offset.zero & WidgetShape.medium.size);
    expect(
      khatma.slots.map((s) => s.id),
      containsAll(['ring', 'pct', 'portion', 'day']),
    );
    // Every look's verse has its star for the verse number, the surah
    // and the verse; the large one too.
    for (final shape in widgetShapesFor(WidgetFace.verse)) {
      final verse = buildWidgetArt(
        WidgetFace.verse,
        shape,
        widgetLook(InterfaceStyle.makhtuta, ThemeModeId.light),
        ar,
      );
      expect(
        verse.slots.map((s) => s.id),
        containsAll(['num', 'surah', 'text']),
      );
    }
    // The misbaha counts wherever it is touched, in both shapes.
    for (final shape in widgetShapesFor(WidgetFace.tasbih)) {
      final tasbih = buildWidgetArt(
        WidgetFace.tasbih,
        shape,
        widgetLook(InterfaceStyle.layli, ThemeModeId.light),
        ar,
      );
      expect(tasbih.taps, {'count': Offset.zero & shape.size});
    }
    expect(widgetShapesFor(WidgetFace.verse), contains(WidgetShape.large));
    expect(
      widgetShapesFor(WidgetFace.tasbih),
      isNot(contains(WidgetShape.large)),
    );
    // The ground a resized Android widget is filled with around the picture.
    final night = widgetLook(InterfaceStyle.layli, ThemeModeId.night);
    final spec = jsonDecode(
      buildWidgetArt(
        WidgetFace.tasbih,
        WidgetShape.small,
        night,
        ar,
      ).spec('x.png'),
    ) as Map;
    expect(
      spec['ground'],
      '#${night.surface.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}',
    );
  });

  testWidgets('every picture lays out without overflow', (tester) async {
    for (final style in InterfaceStyle.values) {
      for (final mode in const [ThemeModeId.light, ThemeModeId.black]) {
        for (final face in _lookFaces) {
          for (final shape in widgetShapesFor(face)) {
            final art = buildWidgetArt(
              face,
              shape,
              widgetLook(style, mode),
              ar,
            );
            await tester.pumpWidget(Center(child: art.art));
            expect(tester.takeException(), isNull);
          }
        }
      }
    }
  });

  test('follow: draws once per look and language, writes wl_app', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final widgets = NoHomeWidget();
    var drawn = 0;
    final sync = WidgetLookSync(
      widgets,
      prefs,
      painter: (_, _, _) async {
        drawn++;
        return Uint8List.fromList([1, 2, 3]);
      },
    );
    final pictures =
        6 * _lookFaces.fold<int>(0, (n, f) => n + widgetShapesFor(f).length);
    await sync.follow(
      style: InterfaceStyle.handasi,
      mode: ThemeModeId.light,
      l: ar,
    );
    expect(drawn, pictures);
    expect(widgets.looks['wl_app'], 'handasi_light');
    final spec =
        jsonDecode(widgets.looks['wl_tasbih_small_layli_night']!) as Map;
    expect(spec['file'], 'wl_tasbih_small_layli_night_png.png');
    expect(widgets.files, contains('wl_tasbih_small_layli_night_png.png'));

    // Another light/night look: only wl_app changes.
    await sync.follow(
      style: InterfaceStyle.layli,
      mode: ThemeModeId.night,
      l: ar,
    );
    expect(drawn, pictures);
    expect(widgets.looks['wl_app'], 'layli_night');

    // «أبيض زاهي» needs its own pictures, and a new language all again.
    await sync.follow(
      style: InterfaceStyle.layli,
      mode: ThemeModeId.white,
      l: ar,
    );
    expect(drawn, pictures * 2 + pictures ~/ 6);
    expect(widgets.looks, contains('wl_verse_small_layli_white'));
  });

  group('«الصلاة القادمة»: the adhan scene before each prayer', () {
    test('its words and countdown, in both languages and shapes', () {
      for (final scene in prayerWidgetScenes) {
        for (final shape in widgetShapesFor(WidgetFace.prayer)) {
          for (final l in [ar, en]) {
            final art = buildPrayerArt(scene, shape, l, hijriDay: 9);
            final spec = jsonDecode(art.spec('x.png')) as Map;
            final slots = {
              for (final s in spec['slots'] as List) (s as Map)['id']: s,
            };
            expect(slots.keys, containsAll(['prayer', 'adhan', 'countdown']));
            // The wide one names the two after it.
            expect(slots.containsKey('rest'), shape == WidgetShape.medium);
            for (final s in slots.values) {
              final x = s['x'] as double, y = s['y'] as double;
              final w = s['w'] as double, h = s['h'] as double;
              expect(x >= 0 && y >= 0 && x + w <= 1.0001, isTrue);
              expect(y + h <= 1.0001, isTrue);
              expect(s['shadow'], isTrue);
            }
            // The whole widget opens the prayer times.
            expect(art.taps, {'button': Offset.zero & shape.size});
            expect(spec['rtl'], l == ar);
          }
        }
      }
      // The countdown sits at the far side of the wide one: the left in
      // Arabic.
      final wide = buildPrayerArt(
        PrayerKind.asr,
        WidgetShape.medium,
        ar,
        hijriDay: 9,
      );
      final count = wide.slots.firstWhere((s) => s.id == 'countdown');
      expect(count.end, isTrue);
      expect(count.rect.center.dx, lessThan(182));
      expect(
        prayerArtKey(WidgetShape.medium, PrayerKind.asr),
        'wl_prayer_medium_asr',
      );
    });

    testWidgets('every scene lays out without overflow', (tester) async {
      for (final scene in prayerWidgetScenes) {
        for (final shape in widgetShapesFor(WidgetFace.prayer)) {
          final art = buildPrayerArt(scene, shape, ar, hijriDay: 14);
          await tester.pumpWidget(Center(child: art.art));
          expect(tester.takeException(), isNull);
        }
      }
    });

    test('drawn once per language and Hijri day', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final widgets = NoHomeWidget();
      var drawn = 0;
      final sync = WidgetLookSync(
        widgets,
        prefs,
        painter: (_, _, _) async {
          drawn++;
          return Uint8List.fromList([1, 2, 3]);
        },
      );
      await sync.drawPrayers(l: ar, hijriDay: 9);
      expect(drawn, 10);
      expect(
        (jsonDecode(widgets.looks['wl_prayer_small_isha']!) as Map)['file'],
        'wl_prayer_small_isha_png.png',
      );
      await sync.drawPrayers(l: ar, hijriDay: 9);
      expect(drawn, 10);
      // The next day's moon.
      await sync.drawPrayers(l: ar, hijriDay: 10);
      expect(drawn, 20);
    });
  });
}
