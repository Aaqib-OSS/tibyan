import 'package:drift/drift.dart';

import 'habit_tables.dart' show SyncColumns;

/// «أماكني»: a place where the reader prays (home, work…), with its
/// location rounded to about 100 m, kept only after the reader saved it.
/// Null coordinates: saved without a location fix.
@DataClassName('QiblaPlaceRow')
class QiblaPlaces extends Table with SyncColumns {
  @override
  String get tableName => 'qibla_place';

  IntColumn get id => integer().autoIncrement()();

  /// `QiblaPlaceKind.name`.
  TextColumn get kind => text()();
  TextColumn get name => text()();
  RealColumn get lat => real().nullable()();
  RealColumn get lon => real().nullable()();
  DateTimeColumn get createdAt => dateTime().clientDefault(DateTime.now)();
}

/// A room of a place: the qibla there as a photo and/or a written mark,
/// with the bearing and the compass accuracy when it was saved.
@DataClassName('QiblaSpotRow')
class QiblaSpots extends Table with SyncColumns {
  @override
  String get tableName => 'qibla_spot';

  IntColumn get id => integer().autoIncrement()();

  /// The place's uuid.
  TextColumn get place => text()();

  /// `QiblaRoomKind.name`.
  TextColumn get kind => text()();
  TextColumn get name => text()();
  TextColumn get mark => text().withDefault(const Constant(''))();

  /// The photo's id (`qibla/<id>.jpg`), or empty.
  TextColumn get photo => text().withDefault(const Constant(''))();
  RealColumn get bearing => real().nullable()();
  RealColumn get accuracy => real().nullable()();
  DateTimeColumn get createdAt => dateTime().clientDefault(DateTime.now)();
}
