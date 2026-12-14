import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/suggestions/domain/hifz_plan.dart';
import 'package:tibyan/features/suggestions/domain/signals.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);
  final ayahs = {for (var s = 1; s <= 114; s++) s: 20, 78: 40, 1: 7};

  List<({DateTime at, double accuracy})> lastWeek(double acc) => [
    (at: now.subtract(const Duration(days: 9)), accuracy: acc),
    (at: now.subtract(const Duration(days: 10)), accuracy: acc),
  ];

  test('under 75% lowers, over 85% raises, between keeps', () {
    expect(newAmount(0.72, 7), (5, PlanChange.lowered));
    expect(newAmount(0.9, 7), (9, PlanChange.raised));
    expect(newAmount(0.8, 7), (7, PlanChange.kept));
    expect(newAmount(null, 7), (7, PlanChange.noData));
  });

  test('retention by week, oldest first, this week last', () {
    final w = weeklyRetention([
      (at: now.subtract(const Duration(days: 1)), accuracy: 0.9),
      (at: now.subtract(const Duration(days: 8)), accuracy: 0.7),
      (at: now.subtract(const Duration(days: 9)), accuracy: 0.8),
    ], now);
    expect(w.length, 6);
    expect(w.last, 0.9);
    expect(w[4], closeTo(0.75, 1e-9));
    expect(w.first, isNull);
  });

  test('new verses continue the partly memorized surah', () {
    final memorized = {for (var a = 1; a <= 12; a++) '78:$a'};
    final plan = buildHifzPlan(
      now: now,
      sessions: lastWeek(0.72),
      memorized: memorized,
      surahAyahs: ayahs,
      due: const [],
      weakVerses: 9,
    );
    expect(plan.from, (surah: 78, ayah: 13));
    expect(plan.to, (surah: 78, ayah: 17));
    expect(plan.amount, 5);
    expect(plan.change, PlanChange.lowered);
    expect(plan.pace, (5, 7));
  });

  test('from the end: the surah before the lowest whole one', () {
    final memorized = {
      for (var s = 79; s <= 114; s++)
        for (var a = 1; a <= ayahs[s]!; a++) '$s:$a',
    };
    expect(nextNewVerse(memorized, ayahs), (surah: 78, ayah: 1));
    expect(nextNewVerse({}, ayahs), (surah: 1, ayah: 1));
  });

  test('review comes first when a unit is due', () {
    final plan = buildHifzPlan(
      now: now,
      sessions: const [],
      memorized: const {},
      surahAyahs: ayahs,
      due: [
        DueReview(
          from: (surah: 67, ayah: 1),
          to: (surah: 67, ayah: 30),
          dueAt: now.subtract(const Duration(hours: 1)),
        ),
        DueReview(
          from: (surah: 68, ayah: 1),
          to: (surah: 68, ayah: 52),
          dueAt: now.add(const Duration(days: 2)),
        ),
      ],
      weakVerses: 0,
    );
    expect(plan.reviewFirst, isTrue);
    expect(plan.due.length, 1);
  });
}
