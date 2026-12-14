/// When the day's suggestion notification goes, if at all.
sealed class NoticePlan {
  const NoticePlan();
}

/// No notification (off, or nothing to suggest).
class NoNotice extends NoticePlan {
  const NoNotice();
}

/// One notification at [at].
class SeparateNotice extends NoticePlan {
  const SeparateNotice(this.at);
  final DateTime at;
}

/// The wird reminder is near: the suggestion's line joins it instead.
class MergeWithWird extends NoticePlan {
  const MergeWithWird();
}

/// The usual reading time when none is learned yet: 20:00.
const defaultUsualMinute = 20 * 60;

/// A notification never comes within this of the wird reminder.
const wirdGap = Duration(hours: 2);

/// Plans the single suggestion notification: off unless [enabled]; at the
/// reader's [usualMinute] (minutes after midnight), today if still ahead,
/// else tomorrow; merged with the wird reminder ([wirdMinute], today's)
/// when they would come within [wirdGap] of each other. It is one
/// notification id, rescheduled each time, so there is at most one a day.
NoticePlan planNotice({
  required DateTime now,
  required bool enabled,
  required bool hasSuggestion,
  int? usualMinute,
  int? wirdMinute,
}) {
  if (!enabled || !hasSuggestion) return const NoNotice();
  final usual = usualMinute ?? defaultUsualMinute;
  if (wirdMinute != null && (usual - wirdMinute).abs() < wirdGap.inMinutes) {
    return const MergeWithWird();
  }
  var at = DateTime(now.year, now.month, now.day, usual ~/ 60, usual % 60);
  if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
  return SeparateNotice(at);
}
