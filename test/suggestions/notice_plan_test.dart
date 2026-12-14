import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/suggestions/domain/feature_routes.dart';
import 'package:tibyan/features/suggestions/domain/notice_plan.dart';

void main() {
  final morning = DateTime(2026, 12, 10, 9);

  test('off by default and with nothing to suggest: no notification', () {
    expect(
      planNotice(now: morning, enabled: false, hasSuggestion: true),
      isA<NoNotice>(),
    );
    expect(
      planNotice(now: morning, enabled: true, hasSuggestion: false),
      isA<NoNotice>(),
    );
  });

  test('at the usual reading time, today or else tomorrow', () {
    final p = planNotice(
      now: morning,
      enabled: true,
      hasSuggestion: true,
      usualMinute: 21 * 60 + 30,
    );
    expect((p as SeparateNotice).at, DateTime(2026, 12, 10, 21, 30));
    final late = planNotice(
      now: DateTime(2026, 12, 10, 22),
      enabled: true,
      hasSuggestion: true,
      usualMinute: 21 * 60 + 30,
    );
    expect((late as SeparateNotice).at, DateTime(2026, 12, 11, 21, 30));
  });

  test('at most one a day: planned again the same day, the same moment', () {
    final a = planNotice(now: morning, enabled: true, hasSuggestion: true);
    final b = planNotice(
      now: morning.add(const Duration(hours: 5)),
      enabled: true,
      hasSuggestion: true,
    );
    expect((a as SeparateNotice).at, (b as SeparateNotice).at);
    // After it went, the next is tomorrow.
    final c = planNotice(
      now: DateTime(2026, 12, 10, 20, 1),
      enabled: true,
      hasSuggestion: true,
    );
    expect((c as SeparateNotice).at.day, 11);
  });

  test('within two hours of the wird reminder: merged into it', () {
    expect(
      planNotice(
        now: morning,
        enabled: true,
        hasSuggestion: true,
        usualMinute: 20 * 60,
        wirdMinute: 21 * 60,
      ),
      isA<MergeWithWird>(),
    );
    expect(
      planNotice(
        now: morning,
        enabled: true,
        hasSuggestion: true,
        usualMinute: 20 * 60,
        wirdMinute: 6 * 60,
      ),
      isA<SeparateNotice>(),
    );
  });

  test('screens opened count as the features used', () {
    expect(featuresAt(Uri.parse('/mushaf/tafsir?s=67&a=1')), [
      'tafsir',
      'tafsir:67',
    ]);
    expect(featuresAt(Uri.parse('/adhkar?tab=evening')), ['adhkar.evening']);
    expect(featuresAt(Uri.parse('/downloads?section=tafsir')), [
      'tafsirDownloads',
    ]);
    expect(featuresAt(Uri.parse('/tasmee/session')), ['tasmee']);
    expect(featuresAt(Uri.parse('/')), isEmpty);
  });
}
