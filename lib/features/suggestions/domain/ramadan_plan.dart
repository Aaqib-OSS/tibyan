/// «خطة رمضان»: shown this many days before Ramadan.
const ramadanLead = 14;

/// Reading days before the last ten nights, which are for review.
const ramadanReadingDays = 20;

/// During Ramadan the plan hides when fewer days than this are left.
const ramadanMinDaysLeft = 3;

/// When «خطة رمضان» shows: [days] before 1 Ramadan (0 during it); [start]
/// is the first reading day (1 Ramadan, or today during it); [readingDays]
/// is 20 before Ramadan (the last ten are review), and the days left in
/// Ramadan, today included, during it.
typedef RamadanWindow = ({int days, DateTime start, int year, int readingDays});

/// The five prayers' times of day as the plan groups them.
enum RamadanSlot { fajr, dhuhrAsr, maghribIsha }

class RamadanPlan {
  const RamadanPlan({
    required this.khatmas,
    required this.start,
    required this.daysBefore,
    required this.hijriYear,
    required this.minutesPerPage,
    required this.pagesPerDay,
    required this.perPrayer,
    this.readingDays = ramadanReadingDays,
  });

  /// One or two.
  final int khatmas;

  /// 1 Ramadan (local date).
  final DateTime start;
  final int daysBefore;
  final int hijriYear;
  final double minutesPerPage;
  final int pagesPerDay;
  final int perPrayer;

  /// Days the khatma(s) are read over.
  final int readingDays;

  /// Opened during Ramadan: the reading runs to its last day, no review.
  bool get during => daysBefore == 0;

  /// The last reading day (20 Ramadan before it; its last day during it).
  DateTime get readingEnd => start.add(Duration(days: readingDays - 1));

  /// Pages for each part of the day.
  int pagesAt(RamadanSlot s) => switch (s) {
    RamadanSlot.fajr => perPrayer,
    RamadanSlot.dhuhrAsr => perPrayer * 2,
    RamadanSlot.maghribIsha => perPrayer * 2,
  };

  int get minutesEach => (perPrayer * minutesPerPage).round();
}

/// The plan for [khatmas] of [pages] each, from the reader's own speed
/// ([minutesPerPage], 2 when unknown), read in the first twenty days after
/// the five prayers.
RamadanPlan buildRamadanPlan({
  required int khatmas,
  required DateTime start,
  required int daysBefore,
  required int hijriYear,
  double? minutesPerPage,
  int pages = 604,
  int readingDays = ramadanReadingDays,
}) {
  final perDay = (pages * khatmas / readingDays).ceil();
  return RamadanPlan(
    khatmas: khatmas,
    start: start,
    daysBefore: daysBefore,
    hijriYear: hijriYear,
    minutesPerPage: minutesPerPage ?? 2,
    pagesPerDay: perDay,
    perPrayer: (perDay / 5).ceil(),
    readingDays: readingDays,
  );
}

/// «خطة رمضان» for [today], by [hijriMonthDay] (the app's Hijri engine
/// with the reader's adjustment): in the [ramadanLead] days before 1
/// Ramadan, or during Ramadan while at least [ramadanMinDaysLeft] days are
/// left; null otherwise, and never after Ramadan ends.
RamadanWindow? ramadanAhead(
  DateTime today,
  ({int month, int day, int year}) Function(DateTime) hijriMonthDay,
) {
  final d0 = DateTime(today.year, today.month, today.day);
  final h0 = hijriMonthDay(d0);
  if (h0.month == 9) {
    var left = 1;
    while (left <= 31 &&
        hijriMonthDay(d0.add(Duration(days: left))).month == 9) {
      left++;
    }
    if (left < ramadanMinDaysLeft) return null;
    return (days: 0, start: d0, year: h0.year, readingDays: left);
  }
  for (var d = 1; d <= ramadanLead; d++) {
    final day = d0.add(Duration(days: d));
    final h = hijriMonthDay(day);
    if (h.month == 9 && h.day == 1) {
      return (
        days: d,
        start: day,
        year: h.year,
        readingDays: ramadanReadingDays,
      );
    }
  }
  return null;
}
