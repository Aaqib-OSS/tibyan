import 'dart:async';

import 'package:flutter/foundation.dart';

/// A notification the running app shows by itself at its time.
@immutable
class InAppNotice {
  const InAppNotice({
    required this.id,
    required this.at,
    required this.title,
    this.body,
    this.payload,
    this.daily = false,
  });

  final int id;
  final DateTime at;
  final String title;
  final String? body;
  final String? payload;

  /// Shown again the next day at the same time.
  final bool daily;

  InAppNotice movedTo(DateTime when) => InAppNotice(
    id: id,
    at: when,
    title: title,
    body: body,
    payload: payload,
    daily: daily,
  );
}

/// Linux has no system schedule for notifications: the app keeps them and
/// shows each one at its time while it runs (in the tray once the window is
/// closed). Quit, nothing fires; the next start plans them again.
class InAppNotices {
  InAppNotices({
    required this.show,
    DateTime Function()? clock,
    this.grace = const Duration(minutes: 10),
  }) : _clock = clock ?? DateTime.now;

  /// The one the app uses (Linux only); null elsewhere, where the system
  /// keeps the schedule.
  static InAppNotices? instance;

  final Future<void> Function(InAppNotice notice) show;
  final DateTime Function() _clock;

  /// How late a notice may still be shown (the computer was asleep at its
  /// time): later than this it is dropped.
  final Duration grace;

  final _all = <int, InAppNotice>{};
  Timer? _timer;

  void schedule(InAppNotice n) {
    _all[n.id] = n;
    _timer ??= Timer.periodic(const Duration(seconds: 20), (_) => check());
  }

  void cancel(int id) => _all.remove(id);

  void cancelWhere(bool Function(int id) test) =>
      _all.removeWhere((id, _) => test(id));

  /// Whether anything is waiting to be shown.
  bool get hasPending => _all.isNotEmpty;

  @visibleForTesting
  Iterable<InAppNotice> get pending => _all.values;

  /// Shows what came due (wall-clock: a timer drifts while the computer
  /// sleeps); a daily notice moves to its next day.
  @visibleForTesting
  Future<void> check() async {
    final now = _clock();
    for (final n in [..._all.values]) {
      if (n.at.isAfter(now)) continue;
      if (n.daily) {
        var next = n.at;
        while (!next.isAfter(now)) {
          next = DateTime(
            next.year,
            next.month,
            next.day + 1,
            next.hour,
            next.minute,
          );
        }
        _all[n.id] = n.movedTo(next);
      } else {
        _all.remove(n.id);
      }
      if (now.difference(n.at) > grace) continue;
      try {
        await show(n);
      } catch (e) {
        debugPrint('in-app notice ${n.id}: $e');
      }
    }
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
