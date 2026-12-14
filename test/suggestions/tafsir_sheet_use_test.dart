import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/db/user_database.dart';
import 'package:tibyan/features/suggestions/data/suggestion_store.dart';
import 'package:tibyan/features/suggestions/domain/signals.dart';
import 'package:tibyan/features/suggestions/suggestion_providers.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('the mushaf tafsir sheet counts as using the tafsir', () async {
    final db = UserDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final c = ProviderContainer(
      overrides: [
        suggestionStoreProvider.overrideWithValue(
          SuggestionStore(db, clock: () => DateTime(2026, 12, 15, 9)),
        ),
      ],
    );
    addTearDown(c.dispose);
    for (var i = 0; i < 3; i++) {
      await noteTafsirSheet(c, 68);
    }
    final used = await c.read(suggestionStoreProvider).features();
    expect(used[FeatureId.tafsir]!.uses, 3);
    expect(used[FeatureId.tafsirSurah(68)]!.uses, 3);
  });
}
