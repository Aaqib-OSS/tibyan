import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tibyan/core/ui/look_kit.dart';
import 'package:tibyan/features/suggestions/domain/suggestion.dart';
import 'package:tibyan/features/suggestions/presentation/suggestion_card.dart';
import 'package:tibyan/features/suggestions/suggestion_providers.dart';
import 'package:tibyan/l10n/app_localizations.dart';

import '../tasmee/tasmee_test_env.dart';

/// The home card's whole scenario with a fixed clock: swipe and dots,
/// each button's place, «لاحقًا» doubling, «لماذا؟» turning a kind off.
void main() {
  late TasmeeTestData data;
  setUpAll(() => data = TasmeeTestData.open(pages: const []));
  tearDownAll(() => data.close());

  final now = DateTime(2026, 12, 10, 20);
  const samples = [
    Suggestion(
      kind: SuggestionKind.memoryReview,
      subject: '67',
      route: '/tasmee?fs=67&fa=1&ts=67&ta=30',
      score: 1,
      args: {'surah': 67, 'days': 9},
      reasons: [
        SuggestionReason(ReasonId.srsDue, {'days': 9}),
      ],
    ),
    Suggestion(
      kind: SuggestionKind.reflectVerses,
      subject: '3:8',
      route: '/mushaf?s=3&a=8&study=1&entry=home',
      secondaryRoute: '/mushaf?s=3&a=8&entry=home',
      score: .6,
      args: {'surah': 3, 'ayah': 8},
      reasons: [SuggestionReason(ReasonId.meaningSearch)],
    ),
    Suggestion(
      kind: SuggestionKind.tafsir,
      subject: '12:30',
      route: '/mushaf/tafsir?s=12&a=30',
      score: .5,
      args: {'surah': 12, 'ayah': 30},
      reasons: [SuggestionReason(ReasonId.meaningSearch)],
    ),
  ];

  Future<(ProviderContainer, List<String>)> pump(WidgetTester tester) async {
    final container = await tasmeeContainer(
      tester,
      data,
      overrides: [suggestionClockProvider.overrideWithValue(() => now)],
    );
    final opened = <String>[];
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => LookTheme(
            child: Scaffold(
              body: ListView(
                children: [
                  SuggestionPager(
                    suggestions: samples,
                    surface: (child) => Material(child: child),
                  ),
                ],
              ),
            ),
          ),
          routes: [
            for (final p in ['tasmee', 'mushaf', 'mushaf/tafsir'])
              GoRoute(
                path: p,
                builder: (_, state) {
                  opened.add(state.uri.toString());
                  return const Scaffold(body: Text('target'));
                },
              ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('ar'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: tasmeeTheme(container),
        ),
      ),
    );
    await settle(tester);
    return (container, opened);
  }

  Finder card(Suggestion s) => find.byKey(ValueKey(s.key));

  testWidgets('swipe and dots move between the cards', (tester) async {
    await pump(tester);
    expect(card(samples[0]), findsOneWidget);
    // Right-to-left: a swipe to the right shows the next card.
    await tester.fling(card(samples[0]), const Offset(300, 0), 1500);
    await settle(tester);
    expect(card(samples[1]), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('3/3'));
    await settle(tester);
    expect(card(samples[2]), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('1/3'));
    await settle(tester);
    expect(card(samples[0]), findsOneWidget);
    // A slow drag (no fling) past a short distance turns too, both ways.
    await tester.drag(card(samples[0]), const Offset(120, 0));
    await settle(tester);
    expect(card(samples[1]), findsOneWidget);
    await tester.drag(card(samples[1]), const Offset(-120, 0));
    await settle(tester);
    expect(card(samples[0]), findsOneWidget);
    // A short nudge springs back.
    await tester.drag(card(samples[0]), const Offset(20, 0));
    await settle(tester);
    expect(card(samples[0]), findsOneWidget);
  });

  testWidgets('each button opens its exact place', (tester) async {
    final (_, opened) = await pump(tester);
    for (var i = 0; i < samples.length; i++) {
      await tester.tap(find.bySemanticsLabel('${i + 1}/3'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('suggestion-action')));
      await settle(tester);
      expect(opened.last, samples[i].route);
      GoRouter.of(tester.element(find.text('target'))).pop();
      await settle(tester);
    }
    // «اقرأ الآية»: the page at the verse.
    await tester.tap(find.bySemanticsLabel('2/3'));
    await settle(tester);
    await tester.tap(find.text('اقرأ الآية'));
    await settle(tester);
    expect(opened.last, samples[1].secondaryRoute);
  });

  testWidgets('«لاحقًا» hides for 24 h, then 48 h', (tester) async {
    final (container, _) = await pump(tester);
    final store = container.read(suggestionStoreProvider);
    await tester.tap(find.byKey(const ValueKey('suggestion-later')));
    await settle(tester);
    var s = (await tester.runAsync(store.learned))![samples[0].key]!;
    expect(s.snoozeUntil, now.add(const Duration(hours: 24)));
    await tester.runAsync(() => store.snooze(samples[0]));
    s = (await tester.runAsync(store.learned))![samples[0].key]!;
    expect(s.snoozeUntil, now.add(const Duration(hours: 48)));
    expect(s.snoozes, 2);
  });

  testWidgets('«لماذا؟» shows the reasons and turns the kind off', (
    tester,
  ) async {
    final (container, _) = await pump(tester);
    await tester.tap(find.byKey(const ValueKey('suggestion-why')));
    await settle(tester);
    expect(find.byType(WhySheet), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('suggestion-kind-off')));
    await settle(tester);
    final learned = (await tester.runAsync(
      container.read(suggestionStoreProvider).learned,
    ))!;
    expect(learned[SuggestionKind.memoryReview.switchKey]!.enabled, isFalse);
    expect(find.byType(WhySheet), findsNothing);
  });
}
