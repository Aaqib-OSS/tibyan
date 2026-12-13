import 'iqama.dart';
import 'prayer_plan.dart';
import 'prayer_settings.dart';

/// Notification ids of «هل صليت؟»: a week of the five prayers.
const prayedAskIdBase = 9700;
const prayedAskIdLimit = prayedAskIdBase + prayerDaysAhead * 5;

/// How far back the asks are planned from: the longest iqama + its five
/// minutes, so a prayer whose adhan has passed keeps its ask.
const prayedAskLookBack = Duration(minutes: maxIqama + 6);

/// The action of «نعم، صليت».
const prayedAskAction = 'prayed';

/// A local calendar day as «صلواتي» keeps it (`yyyy-MM-dd`).
String askDay(DateTime local) =>
    '${local.year.toString().padLeft(4, '0')}-'
    '${local.month.toString().padLeft(2, '0')}-'
    '${local.day.toString().padLeft(2, '0')}';

/// One «هل صليت؟»: [prayer] of [day], at [at] (UTC).
class PrayedAskPlan {
  const PrayedAskPlan({
    required this.id,
    required this.prayer,
    required this.day,
    required this.at,
  });

  final int id;
  final PrayerKind prayer;
  final String day;
  final DateTime at;

  @override
  String toString() => 'PrayedAsk($id ${prayer.name} $day $at)';
}

/// «هل صليت؟» for every prayer [plan] alerts (its adhan or its reminder
/// is on): its time + its iqama delay + five minutes, still to come.
List<PrayedAskPlan> planPrayedAsks(
  List<PlannedAlert> plan,
  IqamaDelays iqama,
  DateTime now,
) {
  final seen = <String>{};
  final out = <PrayedAskPlan>[];
  final alerted = [
    for (final a in plan)
      if (obligatoryPrayers.contains(a.prayer) &&
          (a.kind == AlertKind.atTime || a.kind == AlertKind.before))
        a,
  ]..sort((a, b) => a.prayerAt.compareTo(b.prayerAt));
  for (final a in alerted) {
    final local = a.prayerAt.toLocal();
    final day = askDay(local);
    if (!seen.add('$day:${a.prayer.name}')) continue;
    final at = iqama.askAt(a.prayer, a.prayerAt).toUtc();
    if (!at.isAfter(now.toUtc())) continue;
    if (out.length >= prayedAskIdLimit - prayedAskIdBase) break;
    out.add(
      PrayedAskPlan(
        id: prayedAskIdBase + out.length,
        prayer: a.prayer,
        day: day,
        at: at,
      ),
    );
  }
  return out;
}
