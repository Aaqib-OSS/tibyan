import 'prayer_plan.dart';
import 'prayer_settings.dart';

/// The salawat-before-adhan alarms: their notification / alarm ids.
const salawatAdhanIdBase = 9540;
const salawatAdhanNativeMax = 35;

/// iOS keeps few pending notifications: the next ones only.
const salawatAdhanAppleMax = 5;

/// How late a «before» salawat may still start; later than this it plays
/// after the adhan instead (the adhan is never delayed).
const salawatStartGrace = Duration(seconds: 2);

/// Allow for player startup and the small permitted delivery delay.
const salawatStartBuffer = Duration(seconds: 3);

/// One salawat scheduled to finish just before the adhan.
class SalawatCue {
  const SalawatCue({
    required this.id,
    required this.start,
    required this.prayer,
    required this.adhanAt,
  });

  final int id;

  /// When it starts, allowing for the recording and player startup.
  final DateTime start;
  final PrayerKind prayer;

  /// When the adhan starts (the alert's time).
  final DateTime adhanAt;
}

/// The «before» cues of [plan]: one for each adhan alert at its time whose
/// prayer has the salawat before it, and whose start is still ahead of
/// [now] (with no time to start whole, the adhan plays it after instead).
List<SalawatCue> planSalawatBefore(
  List<PlannedAlert> plan,
  PrayerSettings s,
  Duration length,
  DateTime now, {
  int limit = salawatAdhanNativeMax,
}) {
  if (length <= Duration.zero) return const [];
  final out = <SalawatCue>[];
  for (final a in plan) {
    if (out.length >= limit) break;
    if (a.kind != AlertKind.atTime || a.sound != AlertSound.adhan) continue;
    if (a.late) continue;
    if (s.salawatFor(a.prayer) != SalawatPlacement.before) continue;
    final start = a.at.subtract(length + salawatStartBuffer);
    if (start.isBefore(now)) continue;
    out.add(
      SalawatCue(
        id: salawatAdhanIdBase + out.length,
        start: start,
        prayer: a.prayer,
        adhanAt: a.at,
      ),
    );
  }
  return out;
}

/// What plays after the adhan's [main] file, one after the other: the
/// salawat and the dua in the reader's order (the dua first by default).
List<String> afterAdhanQueue(
  String main, {
  String? salawat,
  String? dua,
  bool salawatFirst = false,
}) => [
  main,
  if (salawatFirst) ...[?salawat, ?dua] else ...[?dua, ?salawat],
];

/// Whether [prayer]'s adhan at [adhanAt] ends with the salawat: «after»,
/// or «before» whose cue could not start whole in time.
bool salawatAfterAdhan(
  PrayerSettings s,
  PrayerKind prayer, {
  required bool beforePlayed,
}) => switch (s.salawatFor(prayer)) {
  SalawatPlacement.after => true,
  SalawatPlacement.before => !beforePlayed,
  SalawatPlacement.off => false,
};
