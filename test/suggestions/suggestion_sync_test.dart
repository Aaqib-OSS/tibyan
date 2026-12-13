import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/backup/backup.dart';
import 'package:tibyan/core/db/user_database.dart';
import 'package:tibyan/core/sync/cloud/cloud_store.dart';
import 'package:tibyan/core/sync/cloud/cloud_sync_engine.dart';
import 'package:tibyan/core/sync/cloud/sync_records.dart';
import 'package:tibyan/features/suggestions/data/suggestion_store.dart';
import 'package:tibyan/features/suggestions/domain/suggestion.dart';

class _Device {
  _Device(this.id, CloudStore cloud)
    : db = UserDatabase(NativeDatabase.memory()) {
    engine = CloudSyncEngine(
      db: db,
      prefs: MapSyncPrefs(),
      store: cloud,
      deviceId: id,
      clock: () => now,
    );
    store = SuggestionStore(db, clock: () => now);
  }

  final String id;
  final UserDatabase db;
  late final CloudSyncEngine engine;
  late final SuggestionStore store;
  var now = DateTime(2026, 12, 10, 9);

  void later() => now = now.add(const Duration(minutes: 5));
}

const s = Suggestion(
  kind: SuggestionKind.memoryReview,
  subject: '67:1-67:30',
  route: '/tasmee?fs=67&fa=1&ts=67&ta=30',
  score: 1,
);

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late _Device a, b;

  setUp(() {
    final cloud = MemoryCloudStore();
    a = _Device('device-a', cloud);
    b = _Device('device-b', cloud);
  });
  tearDown(() async {
    await a.db.close();
    await b.db.close();
  });

  test('what one device learned reaches the other', () async {
    await a.store.snooze(s);
    await a.store.setKindEnabled(SuggestionKind.tafsir, false);
    await a.store.noteFeature('tasmee');
    await a.engine.sync();
    final r = await b.engine.sync();
    expect(
      r.changedEntities,
      containsAll(['suggestion_state', 'feature_usage']),
    );
    final learned = await b.store.learned();
    expect(learned[s.key]!.snoozes, 1);
    expect(learned['kind:tafsir']!.enabled, isFalse);
    expect((await b.store.features())['tasmee']!.uses, 1);
  });

  test(
    'the card showing on one device never undoes a snooze from the other',
    () async {
      // B showed the card earlier; A snoozes; B shows it again before syncing.
      await b.store.shown(s);
      await b.engine.sync();
      a.later();
      b.later();
      await a.engine.sync();
      await a.store.snooze(s);
      await a.engine.sync();
      b.later();
      await b.store.shown(s);
      await b.engine.sync();
      expect((await b.store.learned())[s.key]!.snoozes, 1);
      // And A keeps it after the next round.
      a.later();
      await a.engine.sync();
      expect((await a.store.learned())[s.key]!.snoozes, 1);
    },
  );

  test(
    'a first showing after the other device snoozed keeps the snooze',
    () async {
      await a.store.snooze(s);
      await a.engine.sync();
      b.later();
      await b.store.shown(s);
      await b.engine.sync();
      expect((await b.store.learned())[s.key]!.snoozes, 1);
    },
  );

  test('«امسح ما تعلّمه التطبيق» clears the other device too', () async {
    await a.store.shown(s);
    await a.store.noteFeature('qibla');
    await a.store.setKindEnabled(SuggestionKind.adhkar, false);
    await a.engine.sync();
    await b.engine.sync();
    expect((await b.store.learned()).keys, contains(s.key));

    a.later();
    await a.store.clearAll();
    await a.engine.sync();
    b.later();
    await b.engine.sync();
    final learned = await b.store.learned();
    expect(learned.keys, ['kind:adhkar']);
    expect(await b.store.features(), isEmpty);
    // And it stays cleared after another round.
    await a.engine.sync();
    expect((await a.store.learned()).keys, ['kind:adhkar']);
  });

  test('backup carries what was learned, and restores it', () async {
    await a.store.snooze(s);
    await a.store.noteFeature('tafsir');
    final text = await Backup(a.db).export();
    final json = jsonDecode(text) as Map;
    expect(
      (json['tables'] as Map).keys,
      containsAll(['suggestion_state', 'feature_usage']),
    );
    final r = await Backup(b.db).import(text);
    expect(r.added, 2);
    expect((await b.store.learned())[s.key]!.snoozes, 1);
    expect((await b.store.features())['tafsir']!.uses, 1);
    // Restoring again changes nothing.
    final again = await Backup(b.db).import(text);
    expect(again.added, 0);
  });
}
