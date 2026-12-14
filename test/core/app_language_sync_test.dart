import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/settings/app_language_sync.dart';

void main() {
  test('the language is written at once, again on a change, '
      'and again after a failed write', () async {
    final written = <String>[];
    var fail = false;
    final sync = AppLanguageSync((v) async {
      if (fail) throw Exception('no prefs');
      written.add(v);
    });
    await sync.set('ar');
    await sync.set('ar');
    expect(written, ['ar']);
    await sync.set('en');
    expect(written, ['ar', 'en']);
    fail = true;
    await sync.set('ar');
    fail = false;
    await sync.set('ar');
    expect(written, ['ar', 'en', 'ar']);
  });
}
