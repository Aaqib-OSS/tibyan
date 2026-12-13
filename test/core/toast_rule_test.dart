import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every toast goes through appToast(): it always has a close (×) button
/// and a swipe dismisses it.
void main() {
  test('no SnackBar is built outside appToast', () {
    final bare = RegExp(r'(?<![A-Za-z_])SnackBar\(');
    final offenders = <String>[
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.endsWith('app_toast.dart') &&
            bare.hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(offenders, isEmpty);
  });
}
