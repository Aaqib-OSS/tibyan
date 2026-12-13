import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/prayer/presentation/prayer_widgets.dart';
import 'package:tibyan/l10n/app_localizations_ar.dart';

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
      expect(l.rmBefore(l.sgDaysObl(2, '٢')), 'قبل رمضان بـيومين');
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
}
