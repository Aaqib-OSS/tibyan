import 'hijri_occasions.dart';
import 'prayer_calc.dart';

/// The occasions the home chip counts down to (fixed Hijri dates only; the
/// disputed ones are left out on purpose), and the calendar's marks.
enum CountdownOccasion {
  newYear(1, 1),
  ashura(1, 10),
  isra(7, 27, countdown: false),
  qiblaChange(8, 15, countdown: false),
  ramadan(9, 1),
  lastTen(9, 21, days: 10, span: 10),
  eidFitr(10, 1, span: 3),
  shawwalSix(10, 2, days: 6, span: 6),
  firstTen(12, 1, days: 10, span: 10),
  arafah(12, 9),
  eidAdha(12, 10, span: 4);

  const CountdownOccasion(
    this.month,
    this.day, {
    this.days = 1,
    this.span = 1,
    this.countdown = true,
  });

  final int month;
  final int day;
  final int days;

  /// The days it covers in the calendar (1: a single day). The last ten
  /// stop at the month's end, which the calendar has no cell past.
  final int span;

  /// Whether the chip counts down to it. False: named only on its own
  /// day («اليوم: …»), never counted to.
  final bool countdown;

  bool get isEid => this == eidFitr || this == eidAdha;

  bool covers(int m, int d) => m == month && d >= day && d < day + span;
}

/// The mark the calendar shows on Hijri [month]/[day], if any: an Eid
/// wins over the ranges it falls in, then a single-day occasion, then a
/// range (the first ten, the last ten, the six of Shawwal).
CountdownOccasion? occasionMarkOn(int month, int day) {
  final all = CountdownOccasion.values.where((o) => o.covers(month, day));
  return all.where((o) => o.isEid).firstOrNull ??
      all.where((o) => o.span == 1).firstOrNull ??
      all.firstOrNull;
}

/// Whether [month]/[day] lies in a multi-day occasion (the calendar's
/// darker, patterned cells).
bool inOccasionRange(int month, int day) =>
    CountdownOccasion.values.any((o) => o.span > 1 && o.covers(month, day));

/// The next occasion to count down to from [today] and how many days
/// remain (0: it starts today). [offset]: days added to the Umm al-Qura
/// date (the reader's setting, or the online calendar's difference). An
/// occasion that is never counted to comes only on its own day.
({CountdownOccasion occasion, DateTime start, int days}) nextCountdown(
  DateTime today,
  int offset,
) {
  final day = DateTime(today.year, today.month, today.day);
  final h = hijriOf(day, offset);
  for (final o in CountdownOccasion.values) {
    if (!o.countdown && h.hMonth == o.month && h.hDay == o.day) {
      return (occasion: o, start: day, days: 0);
    }
  }
  final year = h.hYear;
  ({CountdownOccasion occasion, DateTime start, int days})? best;
  for (var y = year; y <= year + 1; y++) {
    for (final o in CountdownOccasion.values) {
      if (!o.countdown) continue;
      final start = gregorianOf(y, o.month, o.day, offset);
      final left = daysUntil(day, start);
      if (left < 0) continue;
      if (best == null || left < best.days) {
        best = (occasion: o, start: start, days: left);
      }
    }
    if (best != null) break;
  }
  return best!;
}
