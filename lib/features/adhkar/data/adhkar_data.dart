import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Morning (الصباح) or evening (المساء).
enum AdhkarTime { morning, evening }

/// One dhikr exactly as Seen-Arabic's Morning-And-Evening-Adhkar-DB
/// publishes it (assets/adhkar, commit 39d422fb3e3a), with the documented
/// vocalization correction applied when loading.
@immutable
class AdhkarItem {
  const AdhkarItem({
    required this.order,
    required this.content,
    required this.count,
    required this.countDescription,
    required this.fadl,
    required this.source,
    required this.type,
    this.translation,
    this.transliteration,
  });

  final int order;
  final String content;
  final int count;
  final String countDescription;
  final String fadl;
  final String source;

  /// 0: morning and evening, 1: morning only, 2: evening only.
  final int type;
  final String? translation;
  final String? transliteration;

  bool isFor(AdhkarTime t) =>
      type == 0 || (t == AdhkarTime.morning ? type == 1 : type == 2);

  static String _s(Object? v) => v is String ? v : '';

  factory AdhkarItem.fromJson(Map<String, dynamic> j) => AdhkarItem(
    order: (j['order'] as num).toInt(),
    // Hisn al-Muslim, evening variant of the supplication sourced to Abu Dawud 5084.
    content: j['order'] == 24
        ? _s(j['content'])
              .replaceFirst('وَشَرَّ مَا بَعْدَهَا', 'وَشَرِّ مَا بَعْدَهَا')
        : _s(j['content']),
    count: (j['count'] as num?)?.toInt() ?? 1,
    countDescription: _s(j['count_description']),
    fadl: _s(j['fadl']),
    source: _s(j['source']),
    type: (j['type'] as num?)?.toInt() ?? 0,
    translation: j['translation'] as String?,
    transliteration: j['transliteration'] as String?,
  );
}

/// Entries left out of the screen, by their published `order`. The bundled
/// files stay byte-for-byte as published; only the display skips these.
/// 29 (the salawat ten times): its source grades the hadith weak («ضعيف
/// الترغيب»), so it is left out, as in the misbaha.
const excludedAdhkarOrders = {29};

// The source files are kept verbatim. Apply reviewed attributions and
// separate the two tahleel reports for display and independent progress.
Iterable<Map<String, dynamic>> _reviewedEntry(
  Map<String, dynamic> entry,
  bool ar,
) sync* {
  switch (entry['order']) {
    case 21:
      yield {
        ...entry,
        'source': ar
            ? 'مسند أحمد ١٨٩٦٩، وفيه التصريح بالثلاث. وأصل الذكر في سنن أبي داود ٥٠٧٢ دون ذكر عدد.'
            : 'Musnad Ahmad 18969 specifies three repetitions. Sunan Abi Dawud 5072 gives the remembrance without a count.',
      };
    case 28:
      yield {
        ...entry,
        'count_description': ar ? 'عشر مرات' : 'Ten times',
        'fadl': ar
            ? 'ورد في فضل تكراره عشر مرات ما يعادل عتق أربعة من ولد إسماعيل.'
            : 'The report compares saying it ten times to freeing four descendants of Isma’il.',
        'source': ar
            ? 'صحيح مسلم ٢٦٩٣، عن أبي أيوب الأنصاري.'
            : 'Sahih Muslim 2693, narrated by Abu Ayyub al-Ansari.',
      };
      // 28 keeps its saved progress. The new card has a separate ID.
      yield {
        ...entry,
        'order': 35,
        'count': 1,
        'count_description': ar
            ? 'مرة صباحًا ومرة مساءً'
            : 'Once in the morning or evening',
        'fadl': ar
            ? 'ورد في فضل قوله صباحًا الحفظ من الشيطان حتى المساء، وفي قوله مساءً مثل ذلك حتى الصباح.'
            : 'The report mentions protection from Satan until evening when said in the morning, and until morning when said in the evening.',
        'source': ar
            ? 'سنن أبي داود ٥٠٧٧، عن أبي عيّاش.'
            : 'Sunan Abi Dawud 5077, narrated by Abu Ayyash.',
      };
    default:
      yield entry;
  }
}

List<AdhkarItem> parseAdhkar(String json, {String? displayLanguage}) {
  final entries = (jsonDecode(json) as List).cast<Map<String, dynamic>>()
    ..sort((a, b) => (a['order'] as num).compareTo(b['order'] as num));
  return [
    for (final entry in entries)
      if (displayLanguage == null)
        AdhkarItem.fromJson(entry)
      else
        ..._reviewedEntry(
          entry,
          displayLanguage == 'ar',
        ).map(AdhkarItem.fromJson),
  ];
}

/// The items of [time] for the interface language: Arabic from `ar.json`;
/// English from `en.json` (the same Arabic text with its published
/// translation, transliteration, fadl and source).
Future<List<AdhkarItem>> loadAdhkar(
  String languageCode,
  AdhkarTime time,
) async {
  final file = languageCode == 'ar' ? 'ar' : 'en';
  final all = parseAdhkar(
    await rootBundle.loadString('assets/adhkar/$file.json'),
    displayLanguage: languageCode,
  );
  return [
    for (final a in all)
      if (a.isFor(time) && !excludedAdhkarOrders.contains(a.order)) a,
  ];
}

final adhkarProvider =
    FutureProvider.family<List<AdhkarItem>, (String, AdhkarTime)>(
      (ref, k) => loadAdhkar(k.$1, k.$2),
    );
