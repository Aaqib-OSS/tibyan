import 'dart:io';
import 'dart:typed_data';

/// The length of an MP4/M4A recording, read from its `moov/mvhd` header
/// (no decoding). Null when the file is missing or not readable as one.
Future<Duration?> m4aDuration(File file) async {
  try {
    final raf = await file.open();
    try {
      return await _find(raf, 0, await raf.length(), const ['moov', 'mvhd']);
    } finally {
      await raf.close();
    }
  } catch (_) {
    return null;
  }
}

Future<Duration?> _find(
  RandomAccessFile raf,
  int start,
  int end,
  List<String> path,
) async {
  var pos = start;
  while (pos + 8 <= end) {
    await raf.setPosition(pos);
    final head = ByteData.sublistView(await raf.read(16));
    if (head.lengthInBytes < 8) return null;
    var size = head.getUint32(0);
    final type = String.fromCharCodes(
      head.buffer.asUint8List(head.offsetInBytes + 4, 4),
    );
    var header = 8;
    if (size == 1 && head.lengthInBytes >= 16) {
      size = head.getUint64(8);
      header = 16;
    } else if (size == 0) {
      size = end - pos;
    }
    if (size < header) return null;
    if (type == path.first) {
      if (path.length > 1) {
        return _find(raf, pos + header, pos + size, path.sublist(1));
      }
      await raf.setPosition(pos + header);
      final b = ByteData.sublistView(await raf.read(32));
      final version = b.getUint8(0);
      final int scale;
      final int length;
      if (version == 1) {
        scale = b.getUint32(20);
        length = b.getUint64(24);
      } else {
        scale = b.getUint32(12);
        length = b.getUint32(16);
      }
      if (scale == 0) return null;
      return Duration(microseconds: length * 1000000 ~/ scale);
    }
    pos += size;
  }
  return null;
}
