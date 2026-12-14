import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/db/content_database.dart';
import 'package:tibyan/features/mushaf/data/mushaf_repository.dart';
import 'package:tibyan/features/mushaf/data/riwaya_data.dart';

void main() {
  test('the qiraat lab shows the KFGQPC text, not Tanzil marks', () async {
    final db = ContentDatabase(NativeDatabase(File('assets/db/content.db')));
    addTearDown(db.close);
    final row = await MushafRepository(db).ayah(2, 5);
    final words = RiwayaData.riwayaWords(row.displayText);
    // Tanzil's small high rounded zero (U+06DF) drew as black circles on
    // a dotted ring in the KFGQPC font.
    expect(words.join(' ').contains('۟'), isFalse);
    expect(words.length, 8);
  });
}
