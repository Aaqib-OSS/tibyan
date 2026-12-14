import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/suggestions/domain/suggestion.dart';
import 'package:tibyan/features/suggestions/suggestion_runtime.dart';

void main() {
  Suggestion of(SuggestionKind k) =>
      Suggestion(kind: k, subject: k.name, route: '/', score: 1);

  test('the notification never carries a between-adhan-and-iqama card', () {
    final out = noticeCandidates([
      of(SuggestionKind.adhanIqama),
      of(SuggestionKind.adhanHealth),
      of(SuggestionKind.wirdPace),
    ]);
    expect(out.map((s) => s.kind), [SuggestionKind.wirdPace]);
  });
}
