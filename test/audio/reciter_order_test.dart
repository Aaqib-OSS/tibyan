import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/db/content_database.dart';
import 'package:tibyan/features/mushaf/data/mushaf_repository.dart';

void main() {
  test('Husary qasr sits right after Husary madd in every list', () {
    final db = ContentDatabase(NativeDatabase(File('assets/db/content.db')));
    addTearDown(db.close);
    return db.select(db.reciter).get().then((rows) {
      final ids = [for (final r in sortReciters(rows)) r.id];
      expect(ids.indexOf(17), ids.indexOf(2) + 1);
      expect(ids.first, 1);
    });
  });
}
