import 'package:drift/drift.dart';

/// «الاقتراحات»: what the app has learned about one suggestion key (a
/// kind and its subject, e.g. `memoryReview:67`) or about a whole kind
/// (`kind:<name>`, its on/off switch). One row a key, the same on every
/// device; synced and in the backup. Added in schema 14.
@DataClassName('SuggestionStateRow')
class SuggestionStates extends Table {
  @override
  String get tableName => 'suggestion_state';

  /// `<kind>:<subject>`, or `kind:<kind>` for a kind's switch.
  TextColumn get suggestionKey => text()();

  /// The kind's name (`SuggestionKind.name`).
  TextColumn get kind => text()();
  DateTimeColumn get shownAt => dateTime().nullable()();
  DateTimeColumn get dismissedAt => dateTime().nullable()();
  DateTimeColumn get actedAt => dateTime().nullable()();
  DateTimeColumn get snoozeUntil => dateTime().nullable()();

  /// «لاحقًا» presses in a row: each doubles the next snooze (24 h, 48 h …).
  IntColumn get snoozes => integer().withDefault(const Constant(0))();

  /// A kind's row: whether the kind is on. Null on a suggestion's row.
  BoolColumn get enabled => boolean().nullable()();

  /// «اكتشف تبيان»: the feature was suggested once; it never returns.
  BoolColumn get seenFeature => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime().clientDefault(DateTime.now)();

  @override
  Set<Column> get primaryKey => {suggestionKey};
}

/// First and last use of a feature (`FeatureId` names), for «اكتشف تبيان»
/// and the surah journey. One row a feature; synced and in the backup.
@DataClassName('FeatureUsageRow')
class FeatureUsages extends Table {
  @override
  String get tableName => 'feature_usage';

  TextColumn get feature => text()();
  DateTimeColumn get firstUsedAt => dateTime()();
  DateTimeColumn get lastUsedAt => dateTime()();
  IntColumn get uses => integer().withDefault(const Constant(1))();
  DateTimeColumn get updatedAt => dateTime().clientDefault(DateTime.now)();

  @override
  Set<Column> get primaryKey => {feature};
}
