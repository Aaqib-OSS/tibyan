import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/settings/settings_controller.dart'
    show sharedPreferencesProvider;
import '../domain/hijri_occasions.dart' show gregorianOf, daysUntil;
import '../domain/prayer_calc.dart' show hijriOf;
import '../domain/prayer_settings.dart';
import '../prayer_providers.dart';

/// Aladhan's calendar for a country: Turkey follows Diyanet; the rest the
/// Umm al-Qura calendar (Saudi Arabia's, which most countries' published
/// calendars match), adjusted by the reader's own ± days when set.
String aladhanMethodFor(String? country) => switch (country?.toUpperCase()) {
  'TR' => 'DIYANET',
  _ => 'UAQ',
};

/// Today's Hijri date from an online calendar for the reader's country, as
/// the days to add to the app's own (Umm al-Qura) calculation. Fetched at
/// most once a day and kept; offline, the last answer of the day or none.
class HijriOnline {
  HijriOnline(this._prefs, {http.Client? client, this.now = DateTime.now})
    // ignore: prefer_initializing_formals
    : _client = client;

  final SharedPreferences _prefs;
  final http.Client? _client;
  final DateTime Function() now;

  static const _key = 'hijri.online.v1';

  /// The kept answer for [day] and [method], if any.
  int? cached(DateTime day, String method) {
    try {
      final j = jsonDecode(_prefs.getString(_key) ?? '') as Map;
      if (j['day'] == _dayKey(day) && j['method'] == method) {
        return (j['offset'] as num).toInt();
      }
    } catch (_) {}
    return null;
  }

  /// The difference for today, from the cache or the network; null when
  /// neither has it (the caller falls back to its own calculation).
  Future<int?> offsetFor(String? country) async {
    final day = now();
    final method = aladhanMethodFor(country);
    final kept = cached(day, method);
    if (kept != null) return kept;
    final d =
        '${day.day.toString().padLeft(2, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-${day.year}';
    final uri = Uri.https('api.aladhan.com', '/v1/gToH/$d', {
      'calendarMethod': method,
    });
    try {
      final client = _client ?? http.Client();
      final res = await client.get(uri).timeout(const Duration(seconds: 8));
      if (_client == null) client.close();
      if (res.statusCode != 200) return null;
      final h = ((jsonDecode(res.body) as Map)['data'] as Map)['hijri'] as Map;
      final hd = int.parse('${h['day']}');
      final hm = ((h['month'] as Map)['number'] as num).toInt();
      final hy = int.parse('${h['year']}');
      final offset = offsetBetween(day, hy, hm, hd);
      if (offset == null) return null;
      await _prefs.setString(
        _key,
        jsonEncode({'day': _dayKey(day), 'method': method, 'offset': offset}),
      );
      return offset;
    } catch (_) {
      return null;
    }
  }

  static String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';
}

/// The days to add to the app's calculation so that [day] is Hijri
/// [year]/[month]/[dayOfMonth]; null when it is more than two days apart
/// (an answer that cannot be right).
int? offsetBetween(DateTime day, int year, int month, int dayOfMonth) {
  final local = hijriOf(day, 0);
  if (local.hYear == year &&
      local.hMonth == month &&
      local.hDay == dayOfMonth) {
    return 0;
  }
  final same = gregorianOf(year, month, dayOfMonth, 0);
  final diff = daysUntil(day, same);
  return diff.abs() > 2 ? null : diff;
}

final hijriOnlineProvider = Provider<HijriOnline>(
  (ref) => HijriOnline(ref.watch(sharedPreferencesProvider)),
);

/// The Hijri offset the home chip uses: the reader's own ± days when set;
/// else the online calendar for their country (cached for the day); else
/// none (the app's own calculation).
final hijriChipOffsetProvider = FutureProvider<int>((ref) async {
  final s = ref.watch(prayerSettingsProvider);
  if (s.hijriOffset != 0) return s.hijriOffset;
  final online = ref.watch(hijriOnlineProvider);
  final country = s.place?.country;
  final kept = online.cached(online.now(), aladhanMethodFor(country));
  if (kept != null) return kept;
  return await online.offsetFor(country) ?? 0;
});

/// The offset before the online answer comes (what the chip shows first).
int chipOffsetNow(PrayerSettings s, AsyncValue<int> online) =>
    online.value ?? s.hijriOffset;
