import 'package:drift/drift.dart';

import '../../../core/db/user_database.dart';
import '../../../core/sync/outbox_writer.dart';
import '../domain/engine.dart';
import '../domain/signals.dart';
import '../domain/suggestion.dart';

/// What the app learned (`suggestion_state`) and the features used
/// (`feature_usage`). Both sync with the reader's other devices and are in
/// the backup; [clearAll] clears them here, and the cleared rows reach
/// the other devices as deletions.
class SuggestionStore {
  SuggestionStore(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final UserDatabase db;
  final DateTime Function() _clock;

  Future<Map<String, LearnedState>> learned() async {
    final rows = await db.select(db.suggestionStates).get();
    return {for (final r in rows) r.suggestionKey: _state(r)};
  }

  Stream<Map<String, LearnedState>> watchLearned() => db
      .select(db.suggestionStates)
      .watch()
      .map((rows) => {for (final r in rows) r.suggestionKey: _state(r)});

  static LearnedState _state(SuggestionStateRow r) => LearnedState(
    shownAt: r.shownAt,
    dismissedAt: r.dismissedAt,
    actedAt: r.actedAt,
    snoozeUntil: r.snoozeUntil,
    snoozes: r.snoozes,
    enabled: r.enabled,
    seenFeature: r.seenFeature,
  );

  Future<SuggestionStateRow?> _row(String key) => (db.select(
    db.suggestionStates,
  )..where((t) => t.suggestionKey.equals(key))).getSingleOrNull();

  Future<void> _write(
    String key,
    String kind,
    SuggestionStatesCompanion Function(SuggestionStateRow? old) change, {
    bool passive = false,
  }) => db.transaction(() async {
    final old = await _row(key);
    // A passive change (the card showed) keeps the row's time, or the
    // oldest one for a new row, so it never beats what the reader chose
    // on another device («لاحقًا», a hidden kind) in sync.
    final now = passive ? (old?.updatedAt ?? _never) : _clock();
    final c = change(old).copyWith(
      suggestionKey: Value(key),
      kind: Value(kind),
      updatedAt: Value(now),
    );
    await db.into(db.suggestionStates).insertOnConflictUpdate(c);
    final row = await _row(key);
    if (row != null) {
      await enqueueChange(
        db,
        table: 'suggestion_state',
        uuid: key,
        row: row.toJson(),
      );
    }
  });

  /// The card showed [s] (once a day counts).
  Future<void> shown(Suggestion s) => _write(
    s.key,
    s.kind.name,
    (_) => SuggestionStatesCompanion(
      shownAt: Value(_clock()),
      seenFeature: s.kind == SuggestionKind.discover
          ? const Value(true)
          : const Value.absent(),
    ),
    passive: true,
  );

  /// Its button was used.
  Future<void> acted(Suggestion s) => _write(
    s.key,
    s.kind.name,
    (_) => SuggestionStatesCompanion(
      actedAt: Value(_clock()),
      snoozes: const Value(0),
    ),
  );

  /// «لاحقًا»: hidden for 24 hours, doubling each time.
  Future<void> snooze(Suggestion s) => _write(s.key, s.kind.name, (old) {
    final n = old?.snoozes ?? 0;
    return SuggestionStatesCompanion(
      snoozeUntil: Value(_clock().add(snoozeFor(n))),
      snoozes: Value(n + 1),
    );
  });

  /// Closed for good (a discovery).
  Future<void> dismiss(Suggestion s) => _write(
    s.key,
    s.kind.name,
    (_) => SuggestionStatesCompanion(dismissedAt: Value(_clock())),
  );

  /// «لا تقترح هذا النوع» and the settings' switches.
  Future<void> setKindEnabled(SuggestionKind k, bool on) => _write(
    k.switchKey,
    k.name,
    (_) => SuggestionStatesCompanion(enabled: Value(on)),
  );

  /// A feature was used now.
  Future<void> noteFeature(String id) => db.transaction(() async {
    final now = _clock();
    final old = await (db.select(
      db.featureUsages,
    )..where((t) => t.feature.equals(id))).getSingleOrNull();
    await db
        .into(db.featureUsages)
        .insertOnConflictUpdate(
          FeatureUsagesCompanion(
            feature: Value(id),
            firstUsedAt: Value(old?.firstUsedAt ?? now),
            lastUsedAt: Value(now),
            uses: Value((old?.uses ?? 0) + 1),
            updatedAt: Value(now),
          ),
        );
    final row = await (db.select(
      db.featureUsages,
    )..where((t) => t.feature.equals(id))).getSingle();
    await enqueueChange(
      db,
      table: 'feature_usage',
      uuid: id,
      row: row.toJson(),
    );
  });

  Future<Map<String, FeatureUse>> features() async => {
    for (final r in await db.select(db.featureUsages).get())
      r.feature: FeatureUse(
        first: r.firstUsedAt,
        last: r.lastUsedAt,
        uses: r.uses,
      ),
  };

  /// «امسح ما تعلّمه التطبيق»: every learned row and feature use goes (the
  /// reader's own on/off switches stay). The account sync sees them gone
  /// and deletes them on the other devices.
  Future<void> clearAll() => db.transaction(() async {
    final states = await (db.select(
      db.suggestionStates,
    )..where((t) => t.suggestionKey.like('kind:%').not())).get();
    final uses = await db.select(db.featureUsages).get();
    await (db.delete(
      db.suggestionStates,
    )..where((t) => t.suggestionKey.like('kind:%').not())).go();
    await db.delete(db.featureUsages).go();
    for (final r in states) {
      await enqueueChange(
        db,
        table: 'suggestion_state',
        uuid: r.suggestionKey,
        row: r.toJson(),
        deleted: true,
      );
    }
    for (final r in uses) {
      await enqueueChange(
        db,
        table: 'feature_usage',
        uuid: r.feature,
        row: r.toJson(),
        deleted: true,
      );
    }
  });
}

/// The time of a row nothing chose yet: older than any real change.
final _never = DateTime.fromMillisecondsSinceEpoch(0);
