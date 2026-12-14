import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/settings/app_settings.dart';
import 'package:tibyan/features/mushaf/presentation/mushaf_screen.dart';

void main() {
  test('the page turns into the next surah once its file has loaded', () {
    for (final e in MushafEdition.values) {
      // Al-Fatiha's last verse plays.
      expect(
        recitationTurnsPage((1, 6, null, false), (1, 7, null, false), e),
        isTrue,
      );
      // The next surah starts: reported while loading, no turn yet.
      expect(
        recitationTurnsPage((1, 7, null, false), (2, 1, null, true), e),
        isFalse,
      );
      // Loaded: same verse, but now the page must turn (the bug).
      expect(
        recitationTurnsPage((2, 1, null, true), (2, 1, null, false), e),
        isTrue,
        reason: e.name,
      );
    }
  });

  test('words turn pages only in Shamarly', () {
    expect(
      recitationTurnsPage(
        (2, 5, 1, false),
        (2, 5, 2, false),
        MushafEdition.madina1441,
      ),
      isFalse,
    );
    expect(
      recitationTurnsPage(
        (2, 5, 1, false),
        (2, 5, 2, false),
        MushafEdition.shamarly,
      ),
      isTrue,
    );
    expect(
      recitationTurnsPage(null, (1, null, null, false), MushafEdition.warsh),
      isFalse,
    );
  });
}
