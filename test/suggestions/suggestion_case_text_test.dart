import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/prayer/presentation/prayer_widgets.dart';
import 'package:tibyan/l10n/app_localizations_ar.dart';
import 'package:tibyan/l10n/app_localizations_en.dart';
import 'package:tibyan/core/ui/meta_separator.dart';

void main() {
  final l = AppLocalizationsAr();

  test(
    'two pages and two days take the oblique case after a verb or preposition',
    () {
      expect(
        l.sgLateBody(l.sgPagesObl(2, '٢')),
        'أنت متأخر صفحتين، ويمكنك تعديل الوتيرة.',
      );
      expect(l.sgRsNoReading(l.sgDaysObl(2, '٢')), 'لم تقرأ منذ يومين.');
      expect(l.rmBefore(l.sgDaysBy(2, '٢')), 'قبل رمضان بيومين');
      // «بـيوم واحد» joined a word with a tatweel; only digits take «بـ».
      expect(
        l.sgLateTitle(l.sgDaysBy(1, '١')),
        'على سرعتك ستختم بعد موعدك بيوم واحد',
      );
      expect(l.rmBefore(l.sgDaysBy(14, '١٤')), 'قبل رمضان بـ١٤ يومًا');
      // The subject stays nominative.
      expect(l.sgWirdTitleNoJuz(l.sgPages(2, '٢')), 'بقيت صفحتان من ورد اليوم');
    },
  );

  test('room count reads naturally, never «٠ من الغرف»', () {
    expect(l.qiblaRooms(0, '٠'), 'لا غرف بعد');
    expect(l.qiblaRooms(1, '١'), 'غرفة واحدة');
    expect(l.qiblaRooms(2, '٢'), 'غرفتان');
    expect(l.qiblaRooms(3, '٣'), '٣ غرف');
  });

  test('the next-prayer countdown counts hours and minutes properly', () {
    String until(int h, int m) => untilLine(l, Duration(hours: h, minutes: m));
    expect(until(3, 5), 'بعد ٣ ساعات و٥ دقائق');
    expect(until(1, 12), 'بعد ساعة و١٢ دقيقة');
    expect(until(2, 2), 'بعد ساعتين ودقيقتين');
    expect(until(2, 0), 'بعد ساعتين');
    expect(until(0, 1), 'بعد دقيقة');
    expect(until(0, 7), 'بعد ٧ دقائق');
  });

  // The mushaf map read «٢ صفحة» and «٠ صفحة».
  test('the mushaf map counts pages and surahs with their plural forms', () {
    final l = AppLocalizationsAr();
    expect(l.mapPagesValue(0, '٠'), 'لا صفحات');
    expect(l.mapPagesValue(2, '٢'), 'صفحتان');
    expect(l.mapPagesValue(3, '٣'), '٣ صفحات');
    expect(l.mapPagesValue(11, '١١'), '١١ صفحة');
    expect(l.mapSurahsValue(2, '٢'), 'سورتان');
    expect(l.mapSurahsValue(5, '٥'), '٥ سور');
  });

  // The English chip read «5 Rajab 1448، Ramadan In 56 days».
  test('the Hijri chip countdown reads naturally in both languages', () {
    final en = AppLocalizationsEn();
    expect(en.occasionNameIn(56, 'Ramadan', '56'), 'Ramadan in 56 days');
    expect(en.occasionNameIn(1, 'Ramadan', '1'), 'Ramadan tomorrow');
    final ar = AppLocalizationsAr();
    expect(ar.occasionNameIn(56, 'رمضان', '٥٦'), 'رمضان بعد ٥٦ يومًا');
    expect(ar.occasionNameIn(2, 'رمضان', '٢'), 'رمضان بعد يومين');
    expect(
      spokenMeta('5 Rajab 1448 · Ramadan in 56 days'),
      '5 Rajab 1448, Ramadan in 56 days',
    );
  });

  // «1 saved places» in English, «١ من الأماكن المحفوظة» in Arabic.
  test('saved Qibla places are counted with their plural forms', () {
    final en = AppLocalizationsEn();
    expect(en.qiblaPlacesCount(1, '1'), '1 saved place');
    expect(en.qiblaPlacesCount(3, '3'), '3 saved places');
    final ar = AppLocalizationsAr();
    expect(ar.qiblaPlacesCount(1, '١'), 'مكان واحد محفوظ');
    expect(ar.qiblaPlacesCount(2, '٢'), 'مكانان محفوظان');
    expect(ar.qiblaPlacesCount(4, '٤'), '٤ أماكن محفوظة');
    expect(ar.qiblaPlacesCount(11, '١١'), '١١ مكانًا محفوظًا');
  });

  // App copy is MSA: «تقدر تسمع أي شيخ أونلاين…» slipped into onboarding.
  test('Arabic app copy has no colloquial words', () {
    final arb = File('lib/l10n/app_ar.arb').readAsStringSync();
    final hits = RegExp(r'تقدر|عشان|علشان|الموبايل|أونلاين|دلوقتي|إزاي|هتلاقي')
        .allMatches(arb)
        .map((m) => m.group(0));
    expect(hits, isEmpty);
  });
}
