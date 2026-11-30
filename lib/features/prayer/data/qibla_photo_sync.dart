import 'dart:io';

import '../../../core/sync/cloud/cloud_store.dart';
import 'qibla_places_repository.dart';

/// The cloud folder of the rooms' photos.
const qiblaPhotoFolder = 'qibla';

/// «أماكني»: the rooms' photos between the reader's devices, beside the
/// record sync (which carries the rooms and their photo ids).
class QiblaPhotoSync {
  QiblaPhotoSync(this.store, this.repo);

  final CloudStore store;
  final QiblaPlacesRepository repo;

  /// Uploads the photos taken here that the cloud lacks, and removes from
  /// the cloud the photos of rooms changed or deleted here. A cloud photo
  /// this device does not know is left alone: its room may not have come
  /// in yet.
  Future<void> run() async {
    final cloud = await store.listFiles(qiblaPhotoFolder);
    for (final id in await repo.photoIds()) {
      final name = '$id.jpg';
      if (cloud.contains(name)) continue;
      final file = repo.photoFile(id);
      // Another device's photo not fetched here: not this device's to send.
      if (!await file.exists()) continue;
      await store.writeFile(qiblaPhotoFolder, name, await file.readAsBytes());
    }
    final gone = repo.pendingCloudDeletes();
    for (final id in gone) {
      await store.deleteFile(qiblaPhotoFolder, '$id.jpg');
    }
    await repo.clearPendingCloudDeletes(gone);
  }

  /// A room's photo taken on another device, kept here from now on; null
  /// while the cloud does not have it (or iCloud is still fetching it).
  Future<File?> fetch(String photo) async {
    final bytes = await store.readFile(qiblaPhotoFolder, '$photo.jpg');
    if (bytes == null) return null;
    final file = repo.photoFile(photo);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}
