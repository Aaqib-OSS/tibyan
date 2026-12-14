import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/mushaf/presentation/widgets/illuminated_frame.dart'
    show NumberFormatter;
import 'package:tibyan/features/suggestions/domain/suggestion.dart';
import 'package:tibyan/features/suggestions/presentation/suggestion_text.dart';
import 'package:tibyan/l10n/app_localizations_ar.dart';

void main() {
  final l = AppLocalizationsAr();
  final d = NumberFormatter(const Locale('ar'));
  String text(SuggestionKind k, Map<String, Object> args) => suggestionTextOf(
    l,
    d,
    (i) => '$i',
    Suggestion(kind: k, subject: 'x', route: '/', score: 1, args: args),
  ).body;

  test('a due review says when it fell due, not when it was last reviewed', () {
    expect(
      text(SuggestionKind.memoryReview, {'surah': 1, 'days': 1}),
      'حلّ موعد مراجعتها منذ يوم واحد.',
    );
    expect(
      text(SuggestionKind.memoryReview, {'surah': 1, 'days': 0}),
      'حلّ موعد مراجعتها اليوم.',
    );
  });

  String body(int surahs) => suggestionTextOf(
    l,
    d,
    (i) => '$i',
    Suggestion(
      kind: SuggestionKind.weeklySummary,
      subject: 'w',
      route: '/',
      score: 1,
      args: {'pages': 7, 'days': 2, 'surahs': surahs, 'weakest': 0},
    ),
  ).body;

  test('the week summary never reads «سمّعت ٠ سورة»', () {
    expect(body(0), '٧ صفحات في يومين.');
    expect(body(2), '٧ صفحات في يومين، وسمّعت سورتين.');
  });
}
