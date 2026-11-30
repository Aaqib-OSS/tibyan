import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tibyan/core/db/user_database.dart';
import 'package:tibyan/core/sync/cloud/cloud_store.dart';
import 'package:tibyan/features/prayer/data/qibla_photo_sync.dart';
import 'package:tibyan/features/prayer/data/qibla_places_repository.dart';
import 'package:tibyan/features/prayer/domain/qibla_places.dart';

class _Store extends MemoryCloudStore {
  int uploads = 0;

  @override
  Future<void> writeFile(String folder, String name, Uint8List bytes) {
    uploads++;
    return super.writeFile(folder, name, bytes);
  }
}

void main() {
  late UserDatabase db;
  late QiblaPlacesRepository repo;
  late Directory dir;
  late _Store store;
  late QiblaPhotoSync sync;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = UserDatabase(NativeDatabase.memory());
    dir = Directory.systemTemp.createTempSync('qibla-sync');
    repo = QiblaPlacesRepository(
      db,
      await SharedPreferences.getInstance(),
      dir,
    );
    store = _Store();
    sync = QiblaPhotoSync(store, repo);
  });

  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<String> room() async => repo.addSpot(
    await repo.addPlace(QiblaPlaceKind.home, 'المنزل'),
    QiblaRoomKind.living,
    'غرفة المعيشة',
  );

  test('a photo taken here goes up once', () async {
    final r = await room();
    await repo.setPhoto(r, Uint8List.fromList([1, 2, 3]));
    final id = (await repo.spot(r))!.photo;
    await sync.run();
    expect(store.blobs['qibla/$id.jpg'], [1, 2, 3]);
    await sync.run();
    expect(store.uploads, 1);
  });

  test('a photo replaced or deleted here leaves the cloud too', () async {
    final r = await room();
    await repo.setPhoto(r, Uint8List.fromList([1]));
    final first = (await repo.spot(r))!.photo;
    await sync.run();
    await repo.setPhoto(r, Uint8List.fromList([2]));
    final second = (await repo.spot(r))!.photo;
    await sync.run();
    expect(store.blobs.keys, ['qibla/$second.jpg']);
    expect(repo.pendingCloudDeletes(), isEmpty);
    await repo.deleteSpot(r);
    await sync.run();
    expect(store.blobs, isEmpty);
    expect(first, isNot(second));
  });

  test('a cloud photo unknown here is left alone', () async {
    store.blobs['qibla/from-another-device.jpg'] = Uint8List.fromList([9]);
    await sync.run();
    expect(store.blobs.keys, ['qibla/from-another-device.jpg']);
  });

  test('a room from another device: its photo is not sent from here, and '
      'is fetched on demand', () async {
    final r = await room();
    await repo.setPhoto(r, Uint8List.fromList([7, 7]));
    final id = (await repo.spot(r))!.photo;
    // As if the room came by sync: the record, not the file.
    await repo.photoFile(id).delete();
    await sync.run();
    expect(store.uploads, 0);
    expect(await sync.fetch(id), isNull);
    store.blobs['qibla/$id.jpg'] = Uint8List.fromList([7, 7]);
    final file = await sync.fetch(id);
    expect(file!.readAsBytesSync(), [7, 7]);
    expect(repo.photoFile(id).existsSync(), isTrue);
  });
}
