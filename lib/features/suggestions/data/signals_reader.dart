import 'dart:convert';

import 'package:drift/drift.dart';

import 'dart:math' as math;

import '../../../core/db/content_database.dart';
import '../../../core/db/user_database.dart';
import '../domain/signals.dart';

/// Every verse's surah and ayah by `ayah.id`, and each surah's length.
class VerseTable {
  VerseTable(this.refs, this.ayahs);

  /// Index `id - 1`.
  final List<VerseRef> refs;
  final Map<int, int> ayahs;

  VerseRef? of(int id) => id >= 1 && id <= refs.length ? refs[id - 1] : null;

  int idOf(int surah, int ayah) {
    var id = 0;
    for (var s = 1; s < surah; s++) {
      id += ayahs[s] ?? 0;
    }
    return id + ayah;
  }

  static Future<VerseTable> load(ContentDatabase content) async {
    final rows = await content
        .customSelect('SELECT surah, number FROM ayah ORDER BY id')
        .get();
    final refs = <VerseRef>[];
    final ayahs = <int, int>{};
    for (final r in rows) {
      final s = r.read<int>('surah');
      final a = r.read<int>('number');
      refs.add((surah: s, ayah: a));
      ayahs[s] = math.max(ayahs[s] ?? 0, a);
    }
    return VerseTable(refs, ayahs);
  }
}

/// Reads the signals the reader's own records already hold: spaced review,
/// tasmee slips, reading sessions, notes. Nothing is copied; nothing leaves
/// the device.
class SignalsReader {
  SignalsReader(this.db, this.content, this.verses);

  final UserDatabase db;
  final ContentDatabase content;
  final VerseTable verses;

  static VerseRef? parseRef(String r) {
    final p = r.split(':');
    if (p.length != 2) return null;
    final s = int.tryParse(p[0]);
    final a = int.tryParse(p[1]);
    return s == null || a == null ? null : (surah: s, ayah: a);
  }

  /// Review units of the spaced review, soonest first.
  Future<List<DueReview>> due() async {
    final rows = await (db.select(
      db.srsItems,
    )..where((t) => t.deletedAt.isNull())).get();
    final out = <DueReview>[];
    for (final r in rows) {
      final from = parseRef(r.fromRef);
      final to = parseRef(r.toRef);
      if (from == null || to == null) continue;
      out.add(DueReview(from: from, to: to, dueAt: r.dueAt));
    }
    out.sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return out;
  }

  /// Wrong and skipped words since [since], by surah.
  Future<List<SurahMistakes>> mistakes(DateTime since) async {
    final rows = await (db.select(
      db.recitationWords,
    )..where((t) => t.at.isBiggerOrEqualValue(since))).get();
    final by = <int, ({int words, DateTime last, int lo, int hi})>{};
    for (final w in rows) {
      final v = verses.of(w.verse);
      if (v == null) continue;
      final o = by[v.surah];
      by[v.surah] = (
        words: (o?.words ?? 0) + 1,
        last: o == null || w.at.isAfter(o.last) ? w.at : o.last,
        lo: math.min(o?.lo ?? v.ayah, v.ayah),
        hi: math.max(o?.hi ?? v.ayah, v.ayah),
      );
    }
    return [
      for (final MapEntry(key: s, value: m) in by.entries)
        SurahMistakes(
          surah: s,
          words: m.words,
          lastAt: m.last,
          fromAyah: m.lo,
          toAyah: m.hi,
        ),
    ];
  }

  /// Verses slipped on that have a similar verse (the mushaf's
  /// mutashabihat), with the sessions that slipped on either.
  Future<List<ConfusedPair>> confused(DateTime since) async {
    final rows = await (db.select(
      db.recitationWords,
    )..where((t) => t.at.isBiggerOrEqualValue(since))).get();
    if (rows.isEmpty) return const [];
    final sessionsOf = <int, Set<String>>{};
    final lastOf = <int, DateTime>{};
    for (final w in rows) {
      (sessionsOf[w.verse] ??= {}).add(w.session);
      final l = lastOf[w.verse];
      if (l == null || w.at.isAfter(l)) lastOf[w.verse] = w.at;
    }
    final ids = sessionsOf.keys.toList();
    final links = await content
        .customSelect(
          'SELECT src_from, mut_from FROM mutashabih WHERE src_from IN '
          '(${List.filled(ids.length, '?').join(',')})',
          variables: [for (final i in ids) Variable.withInt(i)],
        )
        .get();
    final seen = <String>{};
    final out = <ConfusedPair>[];
    for (final l in links) {
      final a = l.read<int>('src_from');
      final b = l.read<int>('mut_from');
      final key = a < b ? '$a-$b' : '$b-$a';
      if (!seen.add(key)) continue;
      final sessions = {...?sessionsOf[a], ...?sessionsOf[b]};
      final ra = verses.of(a);
      final rb = verses.of(b);
      if (ra == null || rb == null) continue;
      out.add(
        ConfusedPair(
          a: ra,
          b: rb,
          sessions: sessions.length,
          lastAt: lastOf[a]!,
        ),
      );
    }
    return out;
  }

  /// The latest reflection note's verse and its text (for the meaning
  /// search).
  Future<({VerseRef verse, DateTime at, String text})?> latestNote() async {
    final r =
        await (db.select(db.reflections)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
              ..limit(1))
            .getSingleOrNull();
    if (r == null) return null;
    return (
      verse: (surah: r.surah, ayah: r.ayah),
      at: r.createdAt,
      text: r.body,
    );
  }

  Future<int> notesOn(int surah) async {
    final rows = await (db.select(
      db.reflections,
    )..where((t) => t.deletedAt.isNull() & t.surah.equals(surah))).get();
    return rows.length;
  }

  Future<List<ReadingSessionRow>> sessionsSince(DateTime since) =>
      (db.select(db.readingSessions)..where(
            (t) =>
                t.deletedAt.isNull() & t.startedAt.isBiggerOrEqualValue(since),
          ))
          .get();

  Future<DateTime?> lastReadAt() async {
    final r =
        await (db.select(db.readingSessions)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.desc(t.endedAt)])
              ..limit(1))
            .getSingleOrNull();
    return r?.endedAt;
  }

  /// Minutes a page, from the reader's own sessions; null with too few.
  static double? minutesPerPage(List<ReadingSessionRow> sessions) {
    var secs = 0, pages = 0;
    for (final s in sessions) {
      if (s.pages <= 0) continue;
      secs += s.activeSeconds ?? s.endedAt.difference(s.startedAt).inSeconds;
      pages += s.pages;
    }
    if (pages < 5) return null;
    return (secs / pages / 60).clamp(0.5, 10).toDouble();
  }

  /// The usual minute of the day the reader starts reading (the median),
  /// null with fewer than three sessions.
  static int? usualMinute(List<ReadingSessionRow> sessions) {
    final m = [
      for (final s in sessions) s.startedAt.hour * 60 + s.startedAt.minute,
    ]..sort();
    if (m.length < 3) return null;
    return m[m.length ~/ 2];
  }

  /// Every verse id read in [sessions].
  static Set<int> versesRead(Iterable<ReadingSessionRow> sessions) {
    final out = <int>{};
    for (final s in sessions) {
      if (s.ranges.isEmpty) continue;
      try {
        final runs = jsonDecode(s.ranges);
        if (runs is! List) continue;
        for (final r in runs) {
          if (r is List && r.length == 2 && r[0] is int && r[1] is int) {
            for (var v = r[0] as int; v <= (r[1] as int); v++) {
              out.add(v);
            }
          }
        }
      } on FormatException {
        continue;
      }
    }
    return out;
  }

  Future<List<RecitationSessionRow>> recitations({DateTime? since}) =>
      (db.select(db.recitationSessions)..where(
            (t) =>
                t.deletedAt.isNull() &
                (since == null
                    ? const Constant(true)
                    : t.endedAt.isBiggerOrEqualValue(since)),
          ))
          .get();

  /// This week: pages, reading days, surahs recited and the weakest one.
  Future<WeekSignal> week(DateTime now) async {
    final since = now.subtract(const Duration(days: 7));
    final reading = await sessionsSince(since);
    final days = {
      for (final s in reading)
        DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day),
    };
    final recs = await recitations(since: since);
    final acc = <int, List<double>>{};
    for (final r in recs) {
      final v = verses.of(r.fromVerse);
      if (v == null) continue;
      (acc[v.surah] ??= []).add(r.accuracy ?? 1);
    }
    ({int surah, int ayahs})? weakest;
    var low = 2.0;
    for (final MapEntry(key: s, value: a) in acc.entries) {
      final mean = a.reduce((x, y) => x + y) / a.length;
      if (mean < low) {
        low = mean;
        weakest = (surah: s, ayahs: verses.ayahs[s] ?? 1);
      }
    }
    return WeekSignal(
      pages: reading.fold(0, (n, s) => n + s.pages),
      days: days.length,
      surahsRecited: acc.length,
      weakest: weakest,
    );
  }
}
