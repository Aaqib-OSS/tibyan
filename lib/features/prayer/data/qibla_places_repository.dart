import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/db/user_database.dart';
import '../../../core/settings/settings_controller.dart'
    show sharedPreferencesProvider;
import '../../mushaf/mushaf_providers.dart'
    show packRootProvider, userDatabaseProvider;
import '../domain/qibla_places.dart';

/// A saved place with its rooms (oldest first).
class QiblaPlace {
  const QiblaPlace(this.row, this.spots);

  final QiblaPlaceRow row;
  final List<QiblaSpotRow> spots;

  String get uuid => row.uuid;
  QiblaPlaceKind get kind =>
      byName(QiblaPlaceKind.values, row.kind, QiblaPlaceKind.other);
}

/// «أماكني»: the reader's qibla places and rooms (synced like their other
/// records), the rooms' photos (files in [photoDir], synced apart), and the
/// spots where «احفظ هذا الاتجاه؟» was put off (this device only).
class QiblaPlacesRepository {
  QiblaPlacesRepository(this._db, this._prefs, this.photoDir);

  final UserDatabase _db;
  final SharedPreferences _prefs;

  /// Where the rooms' photos are kept, `<id>.jpg`.
  final Directory photoDir;

  static const snoozeKey = 'qibla.snooze.v1';
  static const deletesKey = 'qibla.photoDeletes.v1';

  Stream<List<QiblaPlace>> watch() => _db
      .customSelect('SELECT 1', readsFrom: {_db.qiblaPlaces, _db.qiblaSpots})
      .watch()
      .asyncMap((_) => places());

  /// Every place, newest first, with its rooms.
  Future<List<QiblaPlace>> places() async {
    final places = await (_db.select(
      _db.qiblaPlaces,
    )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).get();
    final spots = await (_db.select(
      _db.qiblaSpots,
    )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();
    return [
      for (final pl in places)
        QiblaPlace(pl, [
          for (final s in spots)
            if (s.place == pl.uuid) s,
        ]),
    ];
  }

  Future<QiblaSpotRow?> spot(String uuid) => (_db.select(
    _db.qiblaSpots,
  )..where((t) => t.uuid.equals(uuid))).getSingleOrNull();

  /// Saves a place; the location is rounded to about 100 m. Returns its id.
  Future<String> addPlace(
    QiblaPlaceKind kind,
    String name, {
    double? lat,
    double? lon,
  }) async {
    final id = await _db
        .into(_db.qiblaPlaces)
        .insert(
          QiblaPlacesCompanion.insert(
            kind: kind.name,
            name: name.trim(),
            lat: Value(lat == null ? null : roundCoord(lat)),
            lon: Value(lon == null ? null : roundCoord(lon)),
          ),
        );
    final row = await (_db.select(
      _db.qiblaPlaces,
    )..where((t) => t.id.equals(id))).getSingle();
    return row.uuid;
  }

  Future<void> editPlace(String uuid, {String? name, QiblaPlaceKind? kind}) =>
      (_db.update(_db.qiblaPlaces)..where((t) => t.uuid.equals(uuid))).write(
        QiblaPlacesCompanion(
          name: name == null ? const Value.absent() : Value(name.trim()),
          kind: kind == null ? const Value.absent() : Value(kind.name),
          updatedAt: Value(DateTime.now()),
        ),
      );

  /// Removes a place and its rooms; their photos go from here and, at the
  /// next sync, from the cloud.
  Future<void> deletePlace(String uuid) => _db.transaction(() async {
    final spots = await (_db.select(
      _db.qiblaSpots,
    )..where((t) => t.place.equals(uuid))).get();
    for (final s in spots) {
      await _dropPhoto(s.photo);
    }
    await (_db.delete(_db.qiblaSpots)..where((t) => t.place.equals(uuid))).go();
    await (_db.delete(_db.qiblaPlaces)..where((t) => t.uuid.equals(uuid))).go();
  });

  /// Adds a room to [place]. Returns its id.
  Future<String> addSpot(
    String place,
    QiblaRoomKind kind,
    String name, {
    double? bearing,
    double? accuracy,
  }) async {
    final id = await _db
        .into(_db.qiblaSpots)
        .insert(
          QiblaSpotsCompanion.insert(
            place: place,
            kind: kind.name,
            name: name.trim(),
            bearing: Value(bearing),
            accuracy: Value(accuracy),
          ),
        );
    final row = await (_db.select(
      _db.qiblaSpots,
    )..where((t) => t.id.equals(id))).getSingle();
    return row.uuid;
  }

  /// Changes a room; the mark is trimmed to [qiblaMarkMax] characters.
  Future<void> editSpot(
    String uuid, {
    String? name,
    QiblaRoomKind? kind,
    String? mark,
  }) => (_db.update(_db.qiblaSpots)..where((t) => t.uuid.equals(uuid))).write(
    QiblaSpotsCompanion(
      name: name == null ? const Value.absent() : Value(name.trim()),
      kind: kind == null ? const Value.absent() : Value(kind.name),
      mark: mark == null ? const Value.absent() : Value(trimMark(mark)),
      updatedAt: Value(DateTime.now()),
    ),
  );

  /// [mark] without surrounding space, at most [qiblaMarkMax] characters.
  static String trimMark(String mark) =>
      String.fromCharCodes(mark.trim().runes.take(qiblaMarkMax));

  /// Keeps [jpeg] as the room's photo, replacing the one it had.
  Future<void> setPhoto(String spot, Uint8List jpeg) async {
    final row = await this.spot(spot);
    if (row == null) return;
    final id = newUuid();
    await photoDir.create(recursive: true);
    await photoFile(id).writeAsBytes(jpeg, flush: true);
    await (_db.update(_db.qiblaSpots)..where((t) => t.uuid.equals(spot))).write(
      QiblaSpotsCompanion(photo: Value(id), updatedAt: Value(DateTime.now())),
    );
    await _dropPhoto(row.photo);
  }

  Future<void> deleteSpot(String uuid) async {
    final row = await spot(uuid);
    if (row == null) return;
    await _dropPhoto(row.photo);
    await (_db.delete(_db.qiblaSpots)..where((t) => t.uuid.equals(uuid))).go();
  }

  File photoFile(String id) => File(p.join(photoDir.path, '$id.jpg'));

  /// The photo ids every room refers to.
  Future<Set<String>> photoIds() async => {
    for (final s in await _db.select(_db.qiblaSpots).get())
      if (s.photo.isNotEmpty) s.photo,
  };

  Future<void> _dropPhoto(String id) async {
    if (id.isEmpty) return;
    final f = photoFile(id);
    if (await f.exists()) await f.delete();
    final pending = pendingCloudDeletes();
    if (!pending.contains(id)) {
      await _prefs.setStringList(deletesKey, [...pending, id]);
    }
  }

  /// Photos removed here, to remove from the cloud at the next sync.
  List<String> pendingCloudDeletes() => _prefs.getStringList(deletesKey) ?? [];

  Future<void> clearPendingCloudDeletes(Iterable<String> ids) {
    final done = ids.toSet();
    return _prefs.setStringList(deletesKey, [
      for (final id in pendingCloudDeletes())
        if (!done.contains(id)) id,
    ]);
  }

  List<({double lat, double lon, int until})> _snoozes() {
    final raw = _prefs.getString(snoozeKey);
    if (raw == null) return [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          (
            lat: ((e as Map)['lat'] as num).toDouble(),
            lon: (e['lon'] as num).toDouble(),
            until: e['until'] as int,
          ),
      ];
    } on Object {
      return [];
    }
  }

  /// Whether «ليس الآن» was said within 150 m of here, less than
  /// [qiblaSnoozeDays] days ago.
  bool snoozed(double lat, double lon, DateTime now) => _snoozes().any(
    (s) =>
        s.until > now.millisecondsSinceEpoch &&
        distanceMeters(lat, lon, s.lat, s.lon) <= 150,
  );

  Future<void> snooze(double lat, double lon, DateTime now) {
    final until = now
        .add(const Duration(days: qiblaSnoozeDays))
        .millisecondsSinceEpoch;
    final kept = [
      for (final s in _snoozes())
        if (s.until > now.millisecondsSinceEpoch) s,
      (lat: roundCoord(lat), lon: roundCoord(lon), until: until),
    ];
    return _prefs.setString(
      snoozeKey,
      jsonEncode([
        for (final s in kept) {'lat': s.lat, 'lon': s.lon, 'until': s.until},
      ]),
    );
  }
}

final qiblaPlacesRepositoryProvider = Provider<QiblaPlacesRepository>(
  (ref) => QiblaPlacesRepository(
    ref.watch(userDatabaseProvider),
    ref.watch(sharedPreferencesProvider),
    Directory(p.join(ref.watch(packRootProvider).path, 'qibla')),
  ),
);

/// Every saved place with its rooms, as they change.
final qiblaPlacesProvider = StreamProvider<List<QiblaPlace>>(
  (ref) => ref.watch(qiblaPlacesRepositoryProvider).watch(),
);
