import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The day's suggestion, as one line for today's wird reminder, when the
/// two are merged (they would come within two hours of each other); null
/// otherwise. Set by the suggestions' runtime, read by the khatma's
/// reminders.
final suggestionWirdLineProvider =
    NotifierProvider<SuggestionWirdLine, String?>(SuggestionWirdLine.new);

class SuggestionWirdLine extends Notifier<String?> {
  @override
  String? build() => null;

  // ignore: use_setters_to_change_properties
  void set(String? line) => state = line;
}
