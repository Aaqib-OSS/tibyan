import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/settings/app_settings.dart' show HomeCard;
import 'package:tibyan/core/settings/settings_controller.dart';
import 'package:tibyan/core/ui/swipe_pager.dart';
import 'package:tibyan/features/prayer/data/prayer_log_repository.dart';
import 'package:tibyan/features/prayer/domain/prayed_prompt.dart';
import 'package:tibyan/features/prayer/domain/iqama.dart';
import 'package:tibyan/features/prayer/domain/prayer_calc.dart' show computeDay;
import 'package:tibyan/features/prayer/domain/prayer_settings.dart';
import 'package:tibyan/features/prayer/presentation/prayed_card.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:tibyan/l10n/app_localizations.dart';

import '../tasmee/tasmee_test_env.dart';

void main() {
  setUpAll(tzdata.initializeTimeZones);

  group('SwipePager turns by itself', () {
    Future<void> pump(WidgetTester tester, {Duration? every}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SwipePager(
              count: 3,
              autoEvery: every,
              identity: (i) => 'p$i',
              itemBuilder: (context, i) =>
                  Text('page $i', key: ValueKey('p$i')),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('every autoEvery while the reader is not touching it', (
      tester,
    ) async {
      await pump(tester, every: const Duration(seconds: 10));
      expect(find.text('page 0'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('page 1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('page 2'), findsOneWidget);
      // It wraps around.
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('page 0'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('null turns it off', (tester) async {
      await pump(tester);
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('page 0'), findsOneWidget);
    });

    testWidgets('a drag holds it, then the clock starts over', (tester) async {
      await pump(tester, every: const Duration(seconds: 10));
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('page 0')),
      );
      await tester.pump(const Duration(seconds: 10));
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump(const Duration(seconds: 10));
      // Still on the page it started on: no turning mid-drag.
      expect(find.text('page 0'), findsOneWidget);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 1));
      // A short nudge sprang back, so ten seconds from now it turns.
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('page 1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('«كروت الرئيسية»', () {
    Future<ProviderContainer> open(
      WidgetTester tester, [
      Map<String, Object> prefs = const {},
    ]) async {
      final data = TasmeeTestData.open(pages: const []);
      addTearDown(data.close);
      return tasmeeContainer(tester, data, prefs: prefs);
    }

    testWidgets('every card is on by default', (tester) async {
      final c = await open(tester);
      final s = c.read(settingsProvider);
      for (final card in HomeCard.values) {
        expect(card.of(s), isTrue, reason: card.name);
      }
    });

    testWidgets('a switch is kept under its synced settings key', (
      tester,
    ) async {
      final c = await open(tester);
      await c.read(settingsProvider.notifier).setHomeCard(HomeCard.wird, false);
      expect(c.read(settingsProvider).homeWird, isFalse);
      final prefs = c.read(sharedPreferencesProvider);
      expect(prefs.getBool('settings.home.wird'), isFalse);
      // It is a settings key, so it is in the backup and in sync.
      expect(HomeCard.wird.storageKey, startsWith('settings.'));
    });

    testWidgets('the suggestions and plans switches write both keys', (
      tester,
    ) async {
      final c = await open(tester);
      await c
          .read(settingsProvider.notifier)
          .setHomeCard(HomeCard.suggestions, false);
      final prefs = c.read(sharedPreferencesProvider);
      expect(prefs.getBool('settings.home.suggestions'), isFalse);
      // The older build's key follows, so it agrees.
      expect(prefs.getBool('suggestions.card'), isFalse);
    });

    testWidgets('a value from the older key is taken over', (tester) async {
      final c = await open(tester, {'suggestions.card': false});
      expect(c.read(settingsProvider).homeSuggestions, isFalse);
      // The plans card never had a value: it stays on.
      expect(c.read(settingsProvider).homePlans, isTrue);
    });
  });

  group('«هل صليت؟» asks', () {
    DateTime at(int h, int m) => DateTime(2026, 12, 14, h, m);

    final settings = const PrayerSettings(
      enabled: true,
      place: PrayerPlace(
        name: 'Cairo',
        arabicName: 'القاهرة',
        country: 'EG',
        lat: 30.063,
        lon: 31.250,
        timeZone: 'Africa/Cairo',
      ),
    );

    test('an ask is due from iqama + 5 to the next adhan', () {
      // Fajr's own time that day, from the app's own calculation.
      final day = computeDay(settings.place!, at(12, 0), settings);
      final fajr = day[PrayerKind.fajr];
      final ask = const IqamaDelays().askAt(PrayerKind.fajr, fajr);
      final due = dueAsks(
        settings: settings,
        iqama: const IqamaDelays(),
        now: ask.add(const Duration(minutes: 1)),
        dayStartHour: 0,
      );
      expect(due.map((a) => a.prayer), contains(PrayerKind.fajr));
      // A minute before the ask time it is not due yet.
      final early = dueAsks(
        settings: settings,
        iqama: const IqamaDelays(),
        now: ask.subtract(const Duration(minutes: 3)),
        dayStartHour: 0,
      );
      expect(early.map((a) => a.prayer), isNot(contains(PrayerKind.fajr)));
    });

    test('newest first, and no place means no ask', () {
      final asks = dueAsks(
        settings: settings,
        iqama: const IqamaDelays(),
        now: at(20, 0),
        dayStartHour: 3,
      );
      expect(asks.length, greaterThan(1));
      for (var i = 1; i < asks.length; i++) {
        expect(asks[i].at.isBefore(asks[i - 1].at), isTrue);
      }
      expect(
        dueAsks(
          settings: const PrayerSettings(enabled: true),
          iqama: const IqamaDelays(),
          now: at(20, 0),
          dayStartHour: 3,
        ),
        isEmpty,
      );
    });

    test('the prayer day starts at dayStartHour, not midnight', () {
      final start = prayerDayStart(at(2, 0), 3);
      expect(start, DateTime(2026, 12, 13, 3));
      expect(prayerDayStart(at(4, 0), 3), DateTime(2026, 12, 14, 3));
    });

    test('logged and closed asks are left out', () {
      final asks = dueAsks(
        settings: settings,
        iqama: const IqamaDelays(),
        now: at(20, 0),
        dayStartHour: 3,
      );
      final left = unanswered(
        asks,
        logged: {asks.first.key},
        closed: {asks.last.key},
      );
      expect(left.length, asks.length - 2);
      expect(left.map((a) => a.key), isNot(contains(asks.first.key)));
      expect(left.map((a) => a.key), isNot(contains(asks.last.key)));
    });
  });

  group('answering', () {
    testWidgets('«لم أصلِّ» is marked but is not counted as a prayer', (
      tester,
    ) async {
      final w = WeekSummary(const {
        PrayedHow.jamaah: 3,
        PrayedHow.onTime: 2,
        PrayedHow.missed: 4,
      });
      expect(w.prayed, 5);
      expect(w.possible, 35);
    });

    testWidgets('the card shows one ask with four answers', (tester) async {
      final data = TasmeeTestData.open(pages: const []);
      addTearDown(data.close);
      final now = DateTime(2026, 12, 14, 13, 40);
      final c = await tasmeeContainer(
        tester,
        data,
        prefs: {
          'prayer.settings.v1': '{"enabled":true,"place":{"n":"Cairo","a":"القاهرة","c":"EG","lat":30.063,"lon":31.25,"tz":"Africa/Cairo"}}',
        },
        overrides: [prayedPromptClockProvider.overrideWithValue(() => now)],
      );
      var picked = <PrayedHow>[];
      final ask = DueAsk(
        prayer: PrayerKind.dhuhr,
        day: '2026-12-14',
        at: DateTime(2026, 12, 14, 13, 20),
        nextAt: DateTime(2026, 12, 14, 15, 30),
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            locale: const Locale('ar'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            theme: tasmeeTheme(c),
            home: Scaffold(
              body: PrayedAskCard(ask: ask, radius: 18, onAnswered: picked.add),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('هل صليت الظهر؟'), findsOneWidget);
      expect(find.text('بعد إقامة الظهر'), findsOneWidget);
      for (final how in PrayedHow.values) {
        expect(
          find.byKey(ValueKey('prayed-answer-${how.name}')),
          findsOneWidget,
        );
      }
      await tester.tap(find.byKey(const ValueKey('prayed-answer-jamaah')));
      await settle(tester);
      expect(picked, [PrayedHow.jamaah]);
    });
  });
}
