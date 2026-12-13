import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/l10n/app_localizations_ar.dart';

void main() {
  // Every use of sgMinutes follows «نحو», so two minutes take the genitive.
  test('two minutes read «دقيقتين» after «نحو»', () {
    final l = AppLocalizationsAr();
    expect(l.sgMinutes(2, '٢'), 'دقيقتين');
    expect(
      l.sgIqamaTitle(l.sgMinutes(2, '٢'), l.sgPages(1, '١')),
      'لديك نحو دقيقتين: صفحة واحدة من وردك',
    );
  });
}
