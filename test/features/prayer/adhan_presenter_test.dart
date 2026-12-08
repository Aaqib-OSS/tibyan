import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/prayer/domain/prayer_settings.dart';
import 'package:tibyan/features/prayer/services/adhan_presenter.dart';

void main() {
  final fajr = DateTime.utc(2026, 12, 8, 3, 0);
  final dhuhr = DateTime.utc(2026, 12, 8, 9, 50);

  test('two adhans due together after an idle show one scene, the latest, '
      'naming the earlier as missed', () async {
    final shown = <String>[];
    final gate = Completer<void>();
    final p = AdhanPresenter(
      show: (loc) async {
        shown.add(loc);
        if (shown.length == 1) await gate.future;
      },
    );
    final first = p.present('/prayer/adhan', PrayerKind.fajr, fajr);
    final second = p.present('/prayer/adhan', PrayerKind.dhuhr, dhuhr);
    gate.complete();
    await Future.wait([first, second]);
    // Shown one after the other (each replaces what is there), never
    // pushed at the same time.
    expect(shown, hasLength(2));
    expect(shown.last, contains('p=dhuhr'));
    expect(shown.last, contains('missed=fajr'));
    expect(shown.last, contains('missedAt=${fajr.millisecondsSinceEpoch}'));
  });

  test(
    'a late tap on an earlier alert does not stack over the newer scene',
    () async {
      final shown = <String>[];
      final p = AdhanPresenter(show: (loc) async => shown.add(loc));
      await p.present('/prayer/adhan', PrayerKind.dhuhr, dhuhr);
      await p.present('/prayer/adhan', PrayerKind.fajr, fajr);
      await p.present('/prayer/adhan', PrayerKind.dhuhr, dhuhr);
      expect(shown, hasLength(1));
      expect(p.missed?.prayer, PrayerKind.fajr);
    },
  );

  test(
    'closing the replaced scene keeps the newer one; closing it resets',
    () async {
      final shown = <String>[];
      final p = AdhanPresenter(show: (loc) async => shown.add(loc));
      await p.present('/prayer/adhan', PrayerKind.fajr, fajr);
      await p.present('/prayer/adhan', PrayerKind.dhuhr, dhuhr);
      p.closed(fajr); // the old scene's dispose
      await p.present('/prayer/adhan', PrayerKind.fajr, fajr);
      expect(shown, hasLength(2));
      p.closed(dhuhr);
      expect(p.missed, isNull);
      await p.present('/prayer/adhan', PrayerKind.dhuhr, dhuhr);
      expect(shown, hasLength(3));
      expect(shown.last, isNot(contains('missed=')));
    },
  );
}
