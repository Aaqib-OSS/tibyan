import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/ui/desktop_window.dart';

void main() {
  test(
    'the desktop window title is the full app name in the system language',
    () {
      expect(
        desktopWindowTitle(system: const [Locale('ar', 'EG')]),
        'تبيان - القرآن الكريم',
      );
      expect(
        desktopWindowTitle(system: const [Locale('en', 'US')]),
        'Tibyan - The Holy Quran',
      );
      expect(
        desktopWindowTitle(system: const [Locale('fr'), Locale('ar')]),
        'تبيان - القرآن الكريم',
      );
      expect(
        desktopWindowTitle(system: const [Locale('fr'), Locale('en')]),
        'Tibyan - The Holy Quran',
      );
    },
  );
}
