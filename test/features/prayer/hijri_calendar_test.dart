import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tibyan/features/home/hijri_chip.dart';
import 'package:tibyan/features/home/occasion_icons.dart';
import 'package:tibyan/core/ui/look_kit.dart';
import 'package:tibyan/features/khatma/services/reminder_scheduler.dart';
import 'package:tibyan/features/prayer/domain/countdown_occasions.dart';
import 'package:tibyan/features/prayer/domain/hijri_occasions.dart';
import 'package:tibyan/features/prayer/domain/prayer_calc.dart';
import 'package:tibyan/features/prayer/domain/prayer_settings.dart';
import 'package:tibyan/features/prayer/presentation/hijri_calendar_screen.dart';
import 'package:tibyan/features/prayer/prayer_providers.dart';
import 'package:tibyan/features/prayer/services/occasion_reminders.dart';
import 'package:tibyan/l10n/app_localizations.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import '../../tasmee/tasmee_test_env.dart';
import 'prayer_calc_test.dart' show cairo;

void main() {
  final today = DateTime(2026, 11, 22);

  group('dates', () {
    test('Umm al-Qura starts: 1 Ramadan 1447 is 18 Feb 2026', () {
      expect(gregorianOf(1447, 9, 1, 0), DateTime(2026, 2, 18));
      expect(gregorianOf(1447, 12, 10, 0), DateTime(2026, 5, 27));
    });

    test('the ±day adjustment moves the Gregorian day back', () {
      expect(gregorianOf(1447, 9, 1, 1), DateTime(2026, 2, 17));
      expect(gregorianOf(1447, 9, 1, -1), DateTime(2026, 2, 19));
      for (final o in [-2, -1, 0, 1, 2]) {
        final g = gregorianOf(1448, 1, 10, o);
        final h = hijriOf(g, o);
        expect([h.hYear, h.hMonth, h.hDay], [1448, 1, 10]);
      }
    });

    test('months shift across years', () {
      expect(shiftMonth((year: 1447, month: 12), 1), (year: 1448, month: 1));
      expect(shiftMonth((year: 1448, month: 1), -1), (year: 1447, month: 12));
      final l = hijriMonthLength((year: 1448, month: 3));
      expect(l, inInclusiveRange(29, 30));
    });

    test('calendar marks: Eid wins, Arafah over the first ten, ranges', () {
      expect(occasionMarkOn(10, 1), CountdownOccasion.eidFitr);
      expect(occasionMarkOn(10, 3), CountdownOccasion.eidFitr);
      expect(occasionMarkOn(10, 4), CountdownOccasion.shawwalSix);
      expect(occasionMarkOn(12, 9), CountdownOccasion.arafah);
      expect(occasionMarkOn(12, 10), CountdownOccasion.eidAdha);
      expect(occasionMarkOn(12, 13), CountdownOccasion.eidAdha);
      expect(occasionMarkOn(12, 14), isNull);
      expect(occasionMarkOn(12, 5), CountdownOccasion.firstTen);
      expect(occasionMarkOn(9, 30), CountdownOccasion.lastTen);
      expect(occasionMarkOn(7, 27), CountdownOccasion.isra);
      expect(occasionMarkOn(8, 15), CountdownOccasion.qiblaChange);
      for (final (m, d) in [
        (10, 1),
        (10, 7),
        (12, 1),
        (12, 13),
        (9, 21),
        (9, 30),
      ]) {
        expect(inOccasionRange(m, d), isTrue, reason: '$m/$d');
      }
      for (final (m, d) in [(10, 8), (12, 14), (9, 20), (7, 27), (1, 10)]) {
        expect(inOccasionRange(m, d), isFalse, reason: '$m/$d');
      }
    });

    test('occasion days', () {
      expect(occasionOn(1, 10), HijriOccasion.ashura);
      expect(occasionOn(9, 25), HijriOccasion.lastTen);
      expect(occasionOn(12, 13), HijriOccasion.tashreeq);
      expect(occasionOn(12, 14), isNull);
      expect(occasionOn(9, 2), isNull);
    });

    test('upcoming: soonest first, each once, none past', () {
      final u = upcomingOccasions(today, 0);
      expect(u, hasLength(8));
      expect(u.map((e) => e.occasion).toSet(), hasLength(8));
      expect(u.first.occasion, HijriOccasion.ramadanStart);
      expect(u.first.year, 1448);
      for (var i = 1; i < u.length; i++) {
        expect(u[i].start.isBefore(u[i - 1].start), isFalse);
      }
      expect(daysUntil(today, u.first.start), greaterThan(0));
    });

    test('days until', () {
      expect(daysUntil(today, today), 0);
      expect(daysUntil(today, DateTime(2026, 11, 23)), 1);
      expect(daysUntil(DateTime(2026, 3, 28), DateTime(2026, 3, 30)), 2);
    });
  });

  group('reminders', () {
    final l = lookupAppLocalizations(const Locale('ar'));

    test('off by default and kept in settings', () {
      expect(const PrayerSettings().occasionReminders, isFalse);
      final s = PrayerSettings.decode(
        const PrayerSettings(occasionReminders: true).encode(),
      );
      expect(s.occasionReminders, isTrue);
    });

    test('off: nothing scheduled; on: the evening before each', () async {
      final r = NoReminders();
      await syncOccasionReminders(r, const PrayerSettings(), l, now: today);
      expect(r.once, isEmpty);
      await syncOccasionReminders(
        r,
        const PrayerSettings(occasionReminders: true),
        l,
        now: today,
      );
      expect(r.once, hasLength(8));
      final upcoming = upcomingOccasions(today, 0);
      for (final u in upcoming) {
        final at = r.once[occasionIdBase + u.occasion.index]!;
        expect(at.hour, occasionReminderHour);
        expect(
          r.onceChannels[occasionIdBase + u.occasion.index],
          occasionChannelId,
        );
        expect(daysUntil(at, u.start), 1);
      }
      await syncOccasionReminders(r, const PrayerSettings(), l, now: today);
      expect(r.once, isEmpty);
    });

    test('labels are names and dates only', () {
      expect(occasionName(l, HijriOccasion.lastTen), 'العشر الأواخر من رمضان');
      expect(occasionDateLabel(l, HijriOccasion.ashura), '١٠ محرم');
      expect(occasionDateLabel(l, HijriOccasion.tashreeq), '١١–١٣ ذو الحجة');
    });
  });

  group('screen', () {
    late TasmeeTestData data;
    setUpAll(() {
      tzdata.initializeTimeZones();
      data = TasmeeTestData.open();
    });
    tearDownAll(() => data.close());

    Future<void> pump(
      WidgetTester tester, {
      double textScale = 1,
      DateTime? now,
    }) async {
      tester.view
        ..physicalSize = const Size(390, 1800)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const s = PrayerSettings(enabled: true, place: cairo);
      final container = await tasmeeContainer(
        tester,
        data,
        prefs: {prayerSettingsKey: s.encode()},
      );
      await tester.pumpWidget(
        tasmeeApp(
          container,
          LookTheme(
            child: HijriCalendarScreen(
              now: now ?? DateTime.utc(2026, 11, 22, 10),
            ),
          ),
          theme: tasmeeTheme(container),
        ),
      );
      await settle(tester);
    }

    testWidgets('today, the next occasion, swiping months, the reminder', (
      tester,
    ) async {
      await pump(tester);
      expect(find.byKey(const ValueKey('hijri-today-cell')), findsOneWidget);
      expect(find.byKey(const ValueKey('hijri-next')), findsOneWidget);
      expect(find.text('أول رمضان'), findsWidgets);
      final title = find.byKey(const ValueKey('hijri-month-title'));
      final before = tester.widget<Text>(title).data;
      await tester.tap(find.byKey(const ValueKey('hijri-next-month')));
      await settle(tester);
      expect(tester.widget<Text>(title).data, isNot(before));
      expect(find.byKey(const ValueKey('hijri-today')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('hijri-today')));
      await settle(tester);
      expect(tester.widget<Text>(title).data, before);

      final sw = find.byKey(const ValueKey('occasion-reminders'));
      await tester.ensureVisible(sw);
      await settle(tester);
      expect(tester.widget<SwitchListTile>(sw).value, isFalse);

      final row = find.byKey(const ValueKey('occasion-ramadanStart'));
      final icon = find.descendant(
        of: row,
        matching: find.byType(OccasionIcon),
      );
      expect(
        tester.widget<OccasionIcon>(icon).occasion,
        CountdownOccasion.ramadan,
      );
      final labels = find.descendant(of: row, matching: find.byType(Text));
      expect(labels, findsNWidgets(3));
      final right = tester.getTopRight(labels.first).dx;
      for (var i = 1; i < 3; i++) {
        expect(tester.getTopRight(labels.at(i)).dx, right);
      }
    });

    testWidgets('all six weeks of Dhu al-Hijjah fit above the occasions', (
      tester,
    ) async {
      final date = gregorianOf(1448, 12, 1, 0);
      for (final scale in [1.0, 2.0]) {
        await tester.pumpWidget(const SizedBox());
        await pump(
          tester,
          now: DateTime.utc(date.year, date.month, date.day, 10),
          textScale: scale,
        );
        final day = hijriMonthLength((year: 1448, month: 12));
        final lastDay = find.byKey(ValueKey('hijri-day-$day'));
        final pager = find.byType(PageView);
        expect(lastDay, findsOneWidget);
        expect(
          tester.getRect(lastDay).bottom,
          lessThanOrEqualTo(tester.getRect(pager).bottom),
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('Shawwal: Eid days are dark patterned ranges with the Eid '
        'mark; the six continue as a range; a tap names the day', (
      tester,
    ) async {
      final shawwal1 = gregorianOf(1448, 10, 1, 0);
      await pump(
        tester,
        now: DateTime.utc(shawwal1.year, shawwal1.month, shawwal1.day, 10),
      );
      for (final d in [1, 2, 3, 4, 7]) {
        expect(
          find.byKey(ValueKey('hijri-range-$d')),
          findsOneWidget,
          reason: '$d',
        );
        expect(
          find.byKey(ValueKey('hijri-mark-$d')),
          findsOneWidget,
          reason: '$d',
        );
      }
      expect(find.byKey(const ValueKey('hijri-range-8')), findsNothing);
      expect(find.byKey(const ValueKey('hijri-mark-8')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('hijri-day-2')));
      await tester.pump();
      // Eid wins where it overlaps the six of Shawwal.
      expect(find.text('عيد الفطر'), findsWidgets);
      expect(find.byKey(const ValueKey('hijri-day-name')), findsOneWidget);
    });

    testWidgets('the chip opens the calendar over home, with back; '
        '«اليوم: الإسراء والمعراج» on its day', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = await tasmeeContainer(
        tester,
        data,
        prefs: {
          prayerSettingsKey: const PrayerSettings(
            enabled: true,
            place: cairo,
          ).encode(),
        },
      );
      final isra = gregorianOf(1448, 7, 27, 0);
      final now = DateTime.utc(isra.year, isra.month, isra.day, 10);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: Center(child: HijriChip(now: now)),
            ),
          ),
          GoRoute(
            path: hijriCalendarLocation,
            builder: (_, _) => HijriCalendarScreen(now: now),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('ar'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: tasmeeTheme(container),
            builder: (context, child) => LookTheme(child: child!),
          ),
        ),
      );
      await settle(tester);
      expect(find.text('اليوم: الإسراء والمعراج'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('hijri-chip')));
      await settle(tester);
      expect(find.byType(HijriCalendarScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('hijri-mark-27')), findsOneWidget);
      expect(router.canPop(), isTrue);
      router.pop();
      await settle(tester);
      expect(find.byKey(const ValueKey('hijri-chip')), findsOneWidget);
    });

    testWidgets('fits at 200% text with 48dp controls', (tester) async {
      await pump(tester, textScale: 2);
      expect(tester.takeException(), isNull);
      final prev = tester.getSize(find.byKey(const ValueKey('hijri-prev')));
      expect(prev.width, greaterThanOrEqualTo(48));
      expect(prev.height, greaterThanOrEqualTo(48));
    });
  });
}
