import 'dart:convert';

import 'prayer_settings.dart';

/// The preferences key of [IqamaDelays]: a `settings.` key, so it is in
/// the backup and syncs with the reader's devices.
const iqamaPrefKey = 'settings.prayerIqama';

/// The minutes from the adhan to the iqama most Egyptian mosques keep.
const defaultIqama = <PrayerKind, int>{
  PrayerKind.fajr: 20,
  PrayerKind.dhuhr: 15,
  PrayerKind.asr: 15,
  PrayerKind.maghrib: 10,
  PrayerKind.isha: 15,
};

/// The most minutes a delay can be set to.
const maxIqama = 60;

/// «هل صليت؟» comes this long after the iqama.
const prayedAskAfterIqama = Duration(minutes: 5);

/// The reader's minutes between each adhan and its iqama: only what they
/// changed is kept; the rest is [defaultIqama].
class IqamaDelays {
  const IqamaDelays([this.changed = const {}]);

  final Map<PrayerKind, int> changed;

  int of(PrayerKind p) => changed[p] ?? defaultIqama[p] ?? 15;

  bool isDefault(PrayerKind p) => !changed.containsKey(p);

  /// [p] set to [minutes] (0–60); the default value is not kept apart.
  IqamaDelays withMinutes(PrayerKind p, int minutes) {
    final m = minutes.clamp(0, maxIqama);
    final next = {...changed}..remove(p);
    if (m != defaultIqama[p]) next[p] = m;
    return IqamaDelays(next);
  }

  /// «استعادة الافتراضي».
  IqamaDelays reset(PrayerKind p) => IqamaDelays({...changed}..remove(p));

  /// The iqama of the prayer whose adhan is at [adhanAt].
  DateTime iqamaAt(PrayerKind p, DateTime adhanAt) =>
      adhanAt.add(Duration(minutes: of(p)));

  /// «هل صليت؟»: five minutes after the iqama.
  DateTime askAt(PrayerKind p, DateTime adhanAt) =>
      iqamaAt(p, adhanAt).add(prayedAskAfterIqama);

  String encode() =>
      jsonEncode({for (final e in changed.entries) e.key.name: e.value});

  static IqamaDelays decode(String? source) {
    if (source == null || source.isEmpty) return const IqamaDelays();
    try {
      final j = jsonDecode(source) as Map<String, dynamic>;
      final out = <PrayerKind, int>{};
      for (final e in j.entries) {
        final p = PrayerKind.values.where((k) => k.name == e.key).firstOrNull;
        if (p != null && obligatoryPrayers.contains(p) && e.value is num) {
          out[p] = (e.value as num).toInt().clamp(0, maxIqama);
        }
      }
      return IqamaDelays(out);
    } catch (_) {
      return const IqamaDelays();
    }
  }
}
