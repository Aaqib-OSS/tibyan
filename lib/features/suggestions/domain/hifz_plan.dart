import 'dart:math' as math;

import 'signals.dart';

/// Retention under this lowers the new amount.
const lowRetention = 0.75;

/// Retention over this raises it.
const highRetention = 0.85;

/// New verses a day when nothing else is known.
const defaultNewVerses = 7;

enum PlanChange { lowered, raised, kept, noData }

/// «خطة الحفظ»: today's new memorization, set by last week's retention
/// (tasmee accuracy), with review always first.
class HifzPlan {
  const HifzPlan({
    required this.base,
    required this.amount,
    required this.change,
    required this.retention,
    required this.weeks,
    required this.from,
    required this.to,
    required this.due,
    required this.weakVerses,
    required this.complete,
  });

  final int base;
  final int amount;
  final PlanChange change;

  /// Last week's retention (0…1), null without tasmee.
  final double? retention;

  /// The last six weeks' retention, oldest first (null: no tasmee).
  final List<double?> weeks;

  /// Today's new verses: [from]..[to] in one surah.
  final VerseRef from;
  final VerseRef to;

  /// Review units due today, review before new.
  final List<DueReview> due;
  final int weakVerses;

  /// Everything is memorized: review only.
  final bool complete;

  bool get reviewFirst => due.isNotEmpty;

  /// The suggested pace: between the amount and the usual one.
  (int, int) get pace => (math.min(amount, base), math.max(amount, base));
}

/// The new amount for [retention] against [base].
(int, PlanChange) newAmount(double? retention, int base) {
  if (retention == null) return (base, PlanChange.noData);
  if (retention < lowRetention) {
    return (math.max(1, (base * 0.7).round()), PlanChange.lowered);
  }
  if (retention > highRetention) {
    return ((base * 1.3).round(), PlanChange.raised);
  }
  return (base, PlanChange.kept);
}

/// The mean accuracy of each of the last [count] weeks before [now],
/// oldest first.
List<double?> weeklyRetention(
  List<({DateTime at, double accuracy})> sessions,
  DateTime now, {
  int count = 6,
}) {
  final sums = List.filled(count, 0.0), ns = List.filled(count, 0);
  for (final s in sessions) {
    final w = now.difference(s.at).inDays ~/ 7;
    if (w < 0 || w >= count) continue;
    final i = count - 1 - w;
    sums[i] += s.accuracy;
    ns[i]++;
  }
  return [for (var i = 0; i < count; i++) ns[i] == 0 ? null : sums[i] / ns[i]];
}

/// Where new memorization goes on: the partly memorized surah with the
/// most memorized, at its first verse not memorized; else the surah before
/// the lowest whole one (memorizing from the end, as most do); else
/// al-Fatiha. Null when every verse is memorized.
VerseRef? nextNewVerse(Set<String> memorized, Map<int, int> surahAyahs) {
  if (surahAyahs.isEmpty) return (surah: 1, ayah: 1);
  final count = <int, int>{};
  for (final k in memorized) {
    final s = int.tryParse(k.split(':').first);
    if (s != null) count[s] = (count[s] ?? 0) + 1;
  }
  int? partial;
  for (final MapEntry(key: s, value: n) in count.entries) {
    final total = surahAyahs[s] ?? 0;
    if (n < total && (partial == null || n > count[partial]!)) partial = s;
  }
  if (partial != null) {
    for (var a = 1; a <= surahAyahs[partial]!; a++) {
      if (!memorized.contains('$partial:$a')) return (surah: partial, ayah: a);
    }
  }
  final whole = [
    for (final MapEntry(key: s, value: n) in count.entries)
      if (n >= (surahAyahs[s] ?? 1)) s,
  ];
  if (whole.isEmpty) return (surah: 1, ayah: 1);
  whole.sort();
  for (var s = whole.first - 1; s >= 1; s--) {
    if ((count[s] ?? 0) < (surahAyahs[s] ?? 0)) return (surah: s, ayah: 1);
  }
  for (var s = 1; s <= 114; s++) {
    if ((count[s] ?? 0) < (surahAyahs[s] ?? 0)) return (surah: s, ayah: 1);
  }
  return null;
}

HifzPlan buildHifzPlan({
  required DateTime now,
  required List<({DateTime at, double accuracy})> sessions,
  required Set<String> memorized,
  required Map<int, int> surahAyahs,
  required List<DueReview> due,
  required int weakVerses,
  int base = defaultNewVerses,
}) {
  final weeks = weeklyRetention(sessions, now);
  final retention = weeks.length >= 2 ? weeks[weeks.length - 2] : null;
  final (amount, change) = newAmount(retention, base);
  final next = nextNewVerse(memorized, surahAyahs);
  final from = next ?? (surah: 1, ayah: 1);
  final last = surahAyahs[from.surah] ?? from.ayah;
  final to = (surah: from.surah, ayah: math.min(last, from.ayah + amount - 1));
  return HifzPlan(
    base: base,
    amount: to.ayah - from.ayah + 1,
    change: change,
    retention: retention,
    weeks: weeks,
    from: from,
    to: to,
    due: [
      for (final d in due)
        if (!d.dueAt.isAfter(now)) d,
    ],
    weakVerses: weakVerses,
    complete: next == null,
  );
}
