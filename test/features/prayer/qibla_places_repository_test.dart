import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tibyan/core/db/user_database.dart';
import 'package:tibyan/features/prayer/data/qibla_places_repository.dart';
import 'package:tibyan/features/prayer/domain/qibla_places.dart';

void main() {
  late UserDatabase db;
  late QiblaPlacesRepository repo;
  late Directory dir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = UserDatabase(NativeDatabase.memory());
    dir = Directory.systemTemp.createTempSync('qibla');
    repo = QiblaPlacesRepository(
      db,
      await SharedPreferences.getInstance(),
      dir,
    );
  });

  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  test('places and their rooms, with the location rounded', () async {
    final home = await repo.addPlace(
      QiblaPlaceKind.home,
      ' المنزل ',
      lat: 30.04449,
      lon: 31.23651,
    );
    await repo.addSpot(
      home,
      QiblaRoomKind.living,
      'غرفة المعيشة',
      bearing: 136.4,
      accuracy: 8,
    );
    await repo.addSpot(home, QiblaRoomKind.kids, 'غرفة الأطفال');
    final places = await repo.watch().first;
    expect(places.single.row.name, 'المنزل');
    expect(places.single.kind, QiblaPlaceKind.home);
    expect(places.single.row.lat, 30.044);
    expect(places.single.row.lon, 31.237);
    expect(places.single.spots.map((s) => s.kind), ['living', 'kids']);
    expect(places.single.spots.first.bearing, 136.4);
  });

  test('a place saved without a fix has no location', () async {
    await repo.addPlace(QiblaPlaceKind.other, 'مكان غير معلوم');
    final p = (await repo.places()).single;
    expect(p.row.lat, isNull);
  });

  test('editing renames, changes the kind and trims the mark', () async {
    final home = await repo.addPlace(QiblaPlaceKind.home, 'المنزل');
    final room = await repo.addSpot(home, QiblaRoomKind.other, 'غرفة');
    await repo.editPlace(home, name: 'بيتي', kind: QiblaPlaceKind.family);
    await repo.editSpot(
      room,
      mark: '  ${'ش' * 100}  ',
      kind: QiblaRoomKind.hall,
    );
    final p = (await repo.places()).single;
    expect(p.row.name, 'بيتي');
    expect(p.kind, QiblaPlaceKind.family);
    expect(p.spots.single.mark, 'ش' * qiblaMarkMax);
    expect(p.spots.single.kind, 'hall');
  });

  test('a new photo replaces the old one, which waits for the cloud', () async {
    final home = await repo.addPlace(QiblaPlaceKind.home, 'المنزل');
    final room = await repo.addSpot(home, QiblaRoomKind.living, 'غرفة');
    await repo.setPhoto(room, Uint8List.fromList([1, 2, 3]));
    final first = (await repo.spot(room))!.photo;
    expect(repo.photoFile(first).readAsBytesSync(), [1, 2, 3]);
    await repo.setPhoto(room, Uint8List.fromList([4, 5]));
    final second = (await repo.spot(room))!.photo;
    expect(second, isNot(first));
    expect(repo.photoFile(first).existsSync(), isFalse);
    expect(repo.photoFile(second).existsSync(), isTrue);
    expect(repo.pendingCloudDeletes(), [first]);
    expect(await repo.photoIds(), {second});
    await repo.clearPendingCloudDeletes([first]);
    expect(repo.pendingCloudDeletes(), isEmpty);
  });

  test('deleting a place takes its rooms and photos with it', () async {
    final home = await repo.addPlace(QiblaPlaceKind.home, 'المنزل');
    final room = await repo.addSpot(home, QiblaRoomKind.living, 'غرفة');
    await repo.setPhoto(room, Uint8List.fromList([1]));
    final photo = (await repo.spot(room))!.photo;
    await repo.deletePlace(home);
    expect(await repo.places(), isEmpty);
    expect(await repo.spot(room), isNull);
    expect(repo.photoFile(photo).existsSync(), isFalse);
    expect(repo.pendingCloudDeletes(), [photo]);
  });

  test('«ليس الآن» holds within 150 m for 30 days', () async {
    final now = DateTime(2026, 11, 30, 12);
    await repo.snooze(30.0444, 31.2357, now);
    expect(repo.snoozed(30.0448, 31.2360, now), isTrue);
    expect(repo.snoozed(30.0544, 31.2357, now), isFalse); // ~1.1 km
    expect(
      repo.snoozed(30.0444, 31.2357, now.add(const Duration(days: 31))),
      isFalse,
    );
  });
}
