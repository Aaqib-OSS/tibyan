import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/settings/app_settings.dart';
import 'package:tibyan/features/mushaf/mushaf_providers.dart';
import 'package:tibyan/l10n/app_localizations_ar.dart';

void main() {
  // The reciter list showed «رواية رواية ورش عن نافع»: the name carries
  // the word, so it is shown as is.
  test('every riwaya name already says «رواية»', () {
    final l = AppLocalizationsAr();
    for (final r in Riwaya.values) {
      final name = riwayaName(l, r);
      expect(name, startsWith('رواية '));
      expect(name, isNot(contains('رواية رواية')));
    }
  });
}
