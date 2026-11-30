import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tibyan/core/sync/cloud/cloud_store.dart';
import 'package:tibyan/core/sync/cloud/google_drive_store.dart';

/// A Drive app folder in memory that keeps bytes (sync files and photos).
class _Drive {
  final files = <String, ({String name, List<int> body})>{};
  var next = 0;

  Future<http.Response> handle(http.Request r) async {
    final path = r.url.path;
    if (r.method == 'GET' && path == '/drive/v3/files') {
      return http.Response(
        jsonEncode({
          'files': [
            for (final e in files.entries) {'id': e.key, 'name': e.value.name},
          ],
        }),
        200,
      );
    }
    if (r.method == 'GET' && path.startsWith('/drive/v3/files/')) {
      return http.Response.bytes(files[path.split('/').last]!.body, 200);
    }
    if (r.method == 'POST' && path == '/upload/drive/v3/files') {
      final boundary = r.headers['Content-Type']!.split('boundary=').last;
      // latin1 keeps every byte as one character.
      final parts = latin1.decode(r.bodyBytes).split('--$boundary');
      final meta = jsonDecode(
        utf8.decode(latin1.encode(parts[1].split('\r\n\r\n')[1])),
      ) as Map<String, dynamic>;
      final head = parts[2].indexOf('\r\n\r\n');
      final body = parts[2].substring(head + 4, parts[2].length - 2);
      files['id${next++}'] = (
        name: meta['name'] as String,
        body: latin1.encode(body),
      );
      return http.Response('{}', 200);
    }
    if (r.method == 'PATCH') {
      final id = path.split('/').last;
      files[id] = (name: files[id]!.name, body: r.bodyBytes);
      return http.Response('{}', 200);
    }
    if (r.method == 'DELETE') {
      files.remove(path.split('/').last);
      return http.Response('', 204);
    }
    return http.Response('?', 400);
  }
}

void main() {
  final photo = Uint8List.fromList([0xff, 0xd8, 0x00, 0x0d, 0x0a, 0xff, 0xd9]);

  test('in memory: photos apart from the sync files', () async {
    final store = MemoryCloudStore();
    await store.write('tibyan-sync-a.json', '{}');
    await store.writeFile('qibla', 'a.jpg', photo);
    expect(await store.listFiles('qibla'), {'a.jpg'});
    expect(await store.readFile('qibla', 'a.jpg'), photo);
    expect(await store.readFile('qibla', 'b.jpg'), isNull);
    expect(await store.readAll(), {'tibyan-sync-a.json': '{}'});
    await store.deleteFile('qibla', 'a.jpg');
    expect(await store.listFiles('qibla'), isEmpty);
    await store.writeFile('qibla', 'c.jpg', photo);
    await store.deleteAll();
    expect(await store.listFiles('qibla'), isEmpty);
  });

  test('Google Drive: photos as files of their own, byte for byte; the sync '
      'files read alone', () async {
    final drive = _Drive();
    final store = GoogleDriveStore(
      configured: true,
      token: ({required interactive}) async => 'good',
      client: MockClient(drive.handle),
    );
    await store.write('tibyan-sync-a.json', '{"v":1}');
    await store.writeFile('qibla', 'ab.jpg', photo);
    expect(drive.files.values.map((f) => f.name), [
      'tibyan-sync-a.json',
      'qibla/ab.jpg',
    ]);
    expect(await store.readAll(), {'tibyan-sync-a.json': '{"v":1}'});
    expect(await store.listFiles('qibla'), {'ab.jpg'});
    expect(await store.readFile('qibla', 'ab.jpg'), photo);
    expect(await store.readFile('qibla', 'zz.jpg'), isNull);
    // Replaced in place.
    final again = Uint8List.fromList([1, 2, 3]);
    await store.writeFile('qibla', 'ab.jpg', again);
    expect(drive.files, hasLength(2));
    expect(await store.readFile('qibla', 'ab.jpg'), again);
    await store.deleteFile('qibla', 'ab.jpg');
    await store.deleteFile('qibla', 'ab.jpg');
    expect(await store.listFiles('qibla'), isEmpty);
  });
}
