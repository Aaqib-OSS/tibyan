import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/settings_controller.dart'
    show sharedPreferencesProvider;
import '../mushaf/mushaf_providers.dart' show userDatabaseProvider;
import 'data/tasbih_repository.dart';
import 'domain/bead_sounds.dart';
import 'domain/dhikr.dart';
import 'domain/tasbih_counter.dart';
import 'platform/tasbih_platform.dart';
import 'tasbih_settings.dart';

final tasbihRepositoryProvider = Provider<TasbihRepository>(
  (ref) => TasbihRepository(ref.watch(userDatabaseProvider)),
);

final tasbihPlatformProvider = Provider<TasbihPlatform>(
  (ref) => ChannelTasbihPlatform(),
);

/// The app's adhkar and where they come from.
final appAdhkarProvider =
    FutureProvider<({List<DhikrSource> sources, List<Dhikr> adhkar})>(
      (ref) async => parseAppAdhkar(
        await rootBundle.loadString('assets/tasbih/adhkar.json'),
      ),
    );

final myAdhkarProvider = StreamProvider<List<Dhikr>>(
  (ref) => ref.watch(tasbihRepositoryProvider).watchMine(),
);

/// Every dhikr the misbaha offers: the app's, then the reader's.
final adhkarProvider = Provider<List<Dhikr>>((ref) {
  final app = ref.watch(appAdhkarProvider).value?.adhkar ?? const <Dhikr>[];
  return [
    ...app,
    // «تسبيح ختام الصلاة» without the closing tahlil (99).
    ?postPrayerTasbih(app)?.ninetyNine,
    ...?ref.watch(myAdhkarProvider).value,
  ];
});

/// The dhikr being counted: the one chosen, else the first.
final currentDhikrProvider = Provider<Dhikr?>((ref) {
  final all = ref.watch(adhkarProvider);
  final key = ref.watch(tasbihSettingsProvider.select((s) => s.dhikr));
  return all.where((d) => d.key == key).firstOrNull ?? all.firstOrNull;
});

final tasbihLogProvider = StreamProvider<Map<String, TasbihDayTotals>>(
  (ref) => ref.watch(tasbihRepositoryProvider).watchLog(),
);

/// Today's total of every dhikr (the home tile). Kept in the preferences
/// beside the log, so the home screen reads no database stream for it; the
/// misbaha sets it from the log whenever it opens.
final tasbihTodayProvider = NotifierProvider<TasbihToday, int>(TasbihToday.new);

class TasbihToday extends Notifier<int> {
  static const _key = 'tasbih.today';

  @override
  int build() {
    final saved = ref.read(sharedPreferencesProvider).getString(_key);
    final today = tasbihDayKey(DateTime.now());
    if (saved == null || !saved.startsWith('$today:')) return 0;
    return int.tryParse(saved.substring(today.length + 1)) ?? 0;
  }

  void set(int total) {
    state = total;
    unawaited(
      ref
          .read(sharedPreferencesProvider)
          .setString(_key, '${tasbihDayKey(DateTime.now())}:$total'),
    );
  }

  void add(int n) => set(build() + n);
}

final tasbihCounterProvider = NotifierProvider<TasbihController, TasbihCounter>(
  TasbihController.new,
);

/// The counter of the dhikr being counted. The round in progress is kept
/// (outside the backup's `settings.*`) so leaving the misbaha keeps it.
class TasbihController extends Notifier<TasbihCounter> {
  static const _count = 'tasbih.count', _rounds = 'tasbih.rounds';
  static const _of = 'tasbih.countOf';

  @override
  TasbihCounter build() {
    final target = ref.watch(tasbihSettingsProvider.select((s) => s.target));
    final current = ref.watch(currentDhikrProvider);
    final dhikr = current?.key;
    // A dhikr said in stages counts its own stages; the target is theirs.
    final stages = current?.stageCounts;
    final p = ref.read(sharedPreferencesProvider);
    if (dhikr == null || p.getString(_of) != dhikr) {
      return TasbihCounter(target: target).withStages(stages);
    }
    final saved = TasbihCounter(
      count: p.getInt(_count) ?? 0,
      rounds: p.getInt(_rounds) ?? 0,
    );
    // A dhikr in stages has its own target: the settings' target must not
    // close (and empty) its round first.
    return stages == null ? saved.withTarget(target) : saved.withStages(stages);
  }

  TasbihSettings get _settings => ref.read(tasbihSettingsProvider);

  /// One count: the log, the feedback and the widget. Returns what the
  /// count did, for the screen's ring and its announcement.
  Future<CountEvent> tap() async {
    final (next, event) = state.tap();
    state = next;
    _feedback(event);
    _save();
    final dhikr = ref.read(currentDhikrProvider);
    if (dhikr != null) {
      await ref
          .read(tasbihRepositoryProvider)
          .record(dhikr.key, rounds: event == CountEvent.roundClosed ? 1 : 0);
      // The widget and today's total (the home tile), from the log.
      if (ref.mounted) unawaited(syncWidget());
    }
    return event;
  }

  final _sounds = BeadSoundPicker();
  DateTime? _roundClosedAt;

  /// The misbaha's own beads sound in its style; the others click.
  bool _beads(TasbihSettings s) => s.style == TasbihStyle.misbaha;

  /// Loads the chosen material's bead sounds, so the first count has no
  /// delay (when the screen opens, and when the material changes).
  void preloadSounds() {
    final s = _settings;
    if (!s.sound || !_beads(s)) return;
    unawaited(
      ref
          .read(tasbihPlatformProvider)
          .preload(BeadSoundPicker.assetsOf(s.material))
          .catchError((_) {}),
    );
  }

  /// The imam's joint has crossed: a lap of 33 beads is done. The heavier
  /// tap (unless the round's own just fired) and the lap's end sound.
  void lapFeedback() {
    final s = _settings;
    final closed = _roundClosedAt;
    final justClosed =
        closed != null &&
        DateTime.now().difference(closed) < const Duration(milliseconds: 1500);
    if (s.haptics && !justClosed) {
      unawaited(HapticFeedback.heavyImpact().catchError((_) {}));
    }
    if (s.sound && _beads(s) && !justClosed) {
      unawaited(
        ref
            .read(tasbihPlatformProvider)
            .play(_sounds.end(s.material))
            .catchError((_) {}),
      );
    }
  }

  void _feedback(CountEvent event) {
    final s = _settings;
    if (event == CountEvent.roundClosed) _roundClosedAt = DateTime.now();
    if (s.haptics) {
      unawaited(
        switch (event) {
          CountEvent.roundClosed => HapticFeedback.heavyImpact(),
          CountEvent.stageChanged => HapticFeedback.mediumImpact(),
          CountEvent.counted => HapticFeedback.lightImpact(),
        }.catchError((_) {}),
      );
    }
    if (s.sound) {
      final platform = ref.read(tasbihPlatformProvider);
      unawaited(
        (_beads(s)
                // The round's close knocks as a lap's end does.
                ? platform.play(
                    event == CountEvent.roundClosed
                        ? _sounds.end(s.material)
                        : _sounds.count(s.material),
                  )
                : platform.click())
            .catchError((_) {}),
      );
    }
  }

  /// Counts made by the widget or the lock-screen service, added to the
  /// current dhikr as if tapped here (rounds included), without feedback.
  Future<int> absorbPending() {
    // One at a time: the app and the misbaha screen may both ask.
    final run = (_absorbing ?? Future<int>.value(0)).then((_) => _absorb());
    _absorbing = run;
    return run;
  }

  Future<int>? _absorbing;

  Future<int> _absorb() async {
    final n = await ref.read(tasbihPlatformProvider).takePending();
    if (n <= 0) return 0;
    var c = state;
    var closed = 0;
    for (var i = 0; i < n; i++) {
      final (next, e) = c.tap();
      if (e == CountEvent.roundClosed) closed++;
      c = next;
    }
    state = c;
    _save();
    final dhikr = ref.read(currentDhikrProvider);
    if (dhikr != null) {
      await ref
          .read(tasbihRepositoryProvider)
          .record(dhikr.key, count: n, rounds: closed);
      if (!ref.mounted) return n;
      ref.read(tasbihTodayProvider.notifier).add(n);
    }
    return n;
  }

  /// Starts the round over; the log keeps what was counted.
  void reset() {
    state = state.reset();
    _save();
    if (_settings.haptics) {
      unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
    }
  }

  void _save() {
    final p = ref.read(sharedPreferencesProvider);
    final dhikr = ref.read(currentDhikrProvider)?.key;
    if (dhikr == null) return;
    unawaited(p.setString(_of, dhikr));
    unawaited(p.setInt(_count, state.count));
    unawaited(p.setInt(_rounds, state.rounds));
  }

  /// Writes the widget's dhikr and today's count of it.
  Future<void> syncWidget({String label = ''}) async {
    final dhikr = ref.read(currentDhikrProvider);
    if (dhikr == null) return;
    final repo = ref.read(tasbihRepositoryProvider);
    final today = await repo.dayCount(dhikr.key);
    final total = await repo.dayTotal();
    // The misbaha may have closed while the log was read.
    if (!ref.mounted) return;
    ref.read(tasbihTodayProvider.notifier).set(total);
    await ref
        .read(tasbihPlatformProvider)
        .writeWidget(
          dhikr: dhikr.text,
          count: '$today',
          label: label,
          stages: dhikr.stageCounts?.join(',') ?? '',
          round: state.count,
          target: dhikr.stageCounts == null ? state.target ?? 0 : 0,
          stageTexts: [
            for (final st in dhikr.stages)
              dhikr.text.substring(st.start, st.end).trim(),
          ],
        );
  }
}

/// For tests: a counter's state after [n] taps from empty.
@visibleForTesting
TasbihCounter tapTimes(TasbihCounter c, int n) {
  var out = c;
  for (var i = 0; i < n; i++) {
    out = out.tap().$1;
  }
  return out;
}

/// Counts from the watch (and the widget) join the phone's count as soon
/// as they arrive, whatever screen is open: when the watch announces them,
/// when the app starts and whenever it comes back. They land in this
/// device's own daily row, so «المزامنة» adds them to the other devices'.
final watchCountsProvider = Provider<void>((ref) {
  Future<void> absorb({bool always = false}) async {
    final c = ref.read(tasbihCounterProvider.notifier);
    final added = await c.absorbPending() > 0;
    if (!(added || always) || !ref.mounted) return;
    try {
      await c.syncWidget();
    } on Object {
      // No log to read yet (the database not open): the widget gets the
      // dhikr with the next count.
    }
  }

  final sub = ref
      .read(tasbihPlatformProvider)
      .pendingAdded
      .listen((_) => unawaited(absorb()));
  final life = AppLifecycleListener(onResume: () => unawaited(absorb()));
  // At start the widget gets the current dhikr too, before the misbaha
  // has ever been opened (it showed no dhikr until then).
  unawaited(Future<void>(() => absorb(always: true)));
  ref.onDispose(() {
    unawaited(sub.cancel());
    life.dispose();
  });
});
