import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/platform/in_app_notices.dart';

void main() {
  late DateTime now;
  late List<int> shown;
  late InAppNotices notices;

  setUp(() {
    now = DateTime(2026, 11, 29, 8);
    shown = [];
    notices = InAppNotices(
      show: (n) async => shown.add(n.id),
      clock: () => now,
    );
  });
  tearDown(() => notices.dispose());

  test('shows a notice once its time comes, then forgets it', () async {
    notices.schedule(
      InAppNotice(id: 1, at: now.add(const Duration(minutes: 5)), title: 't'),
    );
    await notices.check();
    expect(shown, isEmpty);
    now = now.add(const Duration(minutes: 6));
    await notices.check();
    await notices.check();
    expect(shown, [1]);
    expect(notices.hasPending, isFalse);
  });

  test('drops a notice missed by more than the grace (asleep)', () async {
    notices.schedule(
      InAppNotice(id: 2, at: now.add(const Duration(minutes: 1)), title: 't'),
    );
    now = now.add(const Duration(hours: 1));
    await notices.check();
    expect(shown, isEmpty);
    expect(notices.hasPending, isFalse);
  });

  test('a daily notice moves to the next day at the same time', () async {
    notices.schedule(
      InAppNotice(
        id: 3,
        at: DateTime(2026, 11, 29, 8, 30),
        title: 't',
        daily: true,
      ),
    );
    now = DateTime(2026, 11, 29, 8, 31);
    await notices.check();
    expect(shown, [3]);
    expect(notices.pending.single.at, DateTime(2026, 11, 30, 8, 30));
    // Asleep for two days: the next one is still ahead, the missed ones
    // are not shown.
    now = DateTime(2026, 12, 2, 9);
    await notices.check();
    expect(shown, [3]);
    expect(notices.pending.single.at, DateTime(2026, 12, 3, 8, 30));
  });

  test('cancelWhere removes a range of ids', () {
    for (final id in [10, 11, 50]) {
      notices.schedule(
        InAppNotice(id: id, at: now.add(const Duration(hours: 1)), title: 't'),
      );
    }
    notices.cancelWhere((id) => id >= 10 && id < 20);
    expect(notices.pending.map((n) => n.id), [50]);
  });
}
