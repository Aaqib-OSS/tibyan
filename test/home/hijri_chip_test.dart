import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tibyan/features/prayer/data/hijri_online.dart';
import 'package:tibyan/features/prayer/domain/countdown_occasions.dart';
import 'package:tibyan/features/prayer/domain/hijri_occasions.dart'
    show gregorianOf;
import 'package:tibyan/features/prayer/domain/prayer_calc.dart';

void main() {
  final dec8 = DateTime(2026, 12, 8);

  test('8 Dec 2026: 28 Jumada al-Akhirah 1448, Ramadan in 62 days', () {
    final h = hijriOf(dec8, 0);
    expect((h.hDay, h.hMonth, h.hYear), (28, 6, 1448));
    final next = nextCountdown(dec8, 0);
    expect(next.occasion, CountdownOccasion.ramadan);
    expect(next.days, 62);
    // The reader's ± days move it.
    expect(nextCountdown(dec8, 1).days, 61);
  });

  test('every occasion comes in its order through the year', () {
    final seen = <CountdownOccasion>[];
    var day = dec8;
    for (var i = 0; i < 12; i++) {
      final n = nextCountdown(day, 0);
      seen.add(n.occasion);
      day = n.start.add(const Duration(days: 1));
    }
    expect(seen.take(9), [
      CountdownOccasion.ramadan,
      CountdownOccasion.lastTen,
      CountdownOccasion.eidFitr,
      CountdownOccasion.shawwalSix,
      CountdownOccasion.firstTen,
      CountdownOccasion.arafah,
      CountdownOccasion.eidAdha,
      CountdownOccasion.newYear,
      CountdownOccasion.ashura,
    ]);
  });

  test('the online date as days added to the calculation', () {
    expect(offsetBetween(dec8, 1448, 6, 28), 0);
    expect(offsetBetween(dec8, 1448, 6, 29), 1);
    expect(offsetBetween(dec8, 1448, 6, 27), -1);
    expect(offsetBetween(dec8, 1448, 3, 1), isNull);
    expect(aladhanMethodFor('TR'), 'DIYANET');
    expect(aladhanMethodFor('EG'), 'UAQ');
  });

  test('fetched once a day and kept; offline gives none', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var calls = 0;
    final client = MockClient((req) async {
      calls++;
      expect(req.url.host, 'api.aladhan.com');
      expect(req.url.path, '/v1/gToH/08-12-2026');
      expect(req.url.queryParameters['calendarMethod'], 'DIYANET');
      return http.Response(
        jsonEncode({
          'data': {
            'hijri': {
              'day': '29',
              'month': {'number': 6},
              'year': '1448',
            },
          },
        }),
        200,
      );
    });
    final online = HijriOnline(prefs, client: client, now: () => dec8);
    expect(await online.offsetFor('TR'), 1);
    expect(await online.offsetFor('TR'), 1);
    expect(calls, 1);
    final offline = HijriOnline(
      prefs,
      client: MockClient((_) async => throw Exception('offline')),
      now: () => dec8.add(const Duration(days: 1)),
    );
    expect(await offline.offsetFor('TR'), isNull);
  });

  test('rolls over day by day through two Hijri years: today on a start, '
      'then the next one, never stuck', () {
    final order = CountdownOccasion.values.where((o) => o.countdown).toList()
      ..sort((a, b) => (a.month * 40 + a.day).compareTo(b.month * 40 + b.day));
    var day = DateTime(2026, 6, 1); // before the 1448 New Year
    CountdownOccasion? last;
    final seen = <CountdownOccasion>[];
    for (
      var i = 0;
      i < 2 * 356;
      i++, day = DateTime(day.year, day.month, day.day + 1)
    ) {
      final n = nextCountdown(day, 0);
      expect(n.days, greaterThanOrEqualTo(0));
      final h = hijriOf(day, 0);
      if (n.days == 0) {
        // Only on its first day.
        expect((h.hMonth, h.hDay), (n.occasion.month, n.occasion.day));
      } else {
        expect(n.days, lessThan(240)); // Ashura to Ramadan is the longest gap
      }
      seen.add(n.occasion);
      // Never counted to: only its own day, outside the order.
      if (!n.occasion.countdown) continue;
      if (n.occasion != last) {
        if (last != null) {
          // Always on to the following one in the year, wrapping.
          final want = order[(order.indexOf(last) + 1) % order.length];
          expect(n.occasion, want, reason: '$day');
        }
        last = n.occasion;
      }
    }
    expect(seen.toSet(), CountdownOccasion.values.toSet());
  });

  test('al-Isra and the Qibla change: named only on their day, never '
      'counted to; Ramadan before and after', () {
    for (final (o, m, d) in [
      (CountdownOccasion.isra, 7, 27),
      (CountdownOccasion.qiblaChange, 8, 15),
    ]) {
      final on = gregorianOf(1448, m, d, 0);
      final n = nextCountdown(on, 0);
      expect(n.occasion, o);
      expect(n.days, 0);
      for (final other in [
        on.subtract(const Duration(days: 1)),
        on.add(const Duration(days: 1)),
      ]) {
        expect(nextCountdown(other, 0).occasion, CountdownOccasion.ramadan);
      }
    }
    // Every other day of Rajab and Sha'ban counts to Ramadan.
    var day = gregorianOf(1448, 7, 1, 0);
    final end = gregorianOf(1448, 9, 1, 0);
    while (day.isBefore(end)) {
      final h = hijriOf(day, 0);
      final n = nextCountdown(day, 0);
      final own =
          (h.hMonth == 7 && h.hDay == 27) || (h.hMonth == 8 && h.hDay == 15);
      if (!own) expect(n.occasion, CountdownOccasion.ramadan, reason: '$day');
      day = DateTime(day.year, day.month, day.day + 1);
    }
  });

  test('Ramadan 1448: today on day 1, then the last ten, then Eid', () {
    final r1 = DateTime(2027, 2, 8);
    expect(hijriOf(r1, 0).hMonth, 9);
    expect(hijriOf(r1, 0).hDay, 1);
    expect(nextCountdown(r1, 0).occasion, CountdownOccasion.ramadan);
    expect(nextCountdown(r1, 0).days, 0);
    final r2 = nextCountdown(DateTime(2027, 2, 9), 0);
    expect(r2.occasion, CountdownOccasion.lastTen);
    expect(r2.days, 19);
    final l = nextCountdown(r2.start, 0);
    expect((l.occasion, l.days), (CountdownOccasion.lastTen, 0));
    expect(
      nextCountdown(r2.start.add(const Duration(days: 1)), 0).occasion,
      CountdownOccasion.eidFitr,
    );
  });
}
