import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tibyan/core/ui/look_kit.dart';
import 'package:tibyan/features/prayer/data/qibla_places_repository.dart';
import 'package:tibyan/features/prayer/domain/qibla_places.dart';
import 'package:tibyan/features/prayer/presentation/qibla_places_widgets.dart';
import 'package:tibyan/l10n/app_localizations.dart';

import '../../tasmee/tasmee_test_env.dart';

void main() {
  late TasmeeTestData data;
  setUpAll(() => data = TasmeeTestData.open());
  tearDownAll(() => data.close());

  Future<ProviderContainer> pump(WidgetTester tester, int places) async {
    final container = await tasmeeContainer(tester, data);
    final repo = container.read(qiblaPlacesRepositoryProvider);
    for (final old in await tester.runAsync(repo.places) ?? <QiblaPlace>[]) {
      await tester.runAsync(() => repo.deletePlace(old.uuid));
    }
    for (var i = 0; i < places; i++) {
      await tester.runAsync(
        () => repo.addPlace(QiblaPlaceKind.home, 'المنزل $i'),
      );
    }
    final router = GoRouter(
      initialLocation: qiblaLocation,
      routes: [
        GoRoute(
          path: qiblaLocation,
          builder: (_, _) => const LookTheme(
            child: Scaffold(body: Center(child: QiblaPlacesCard())),
          ),
        ),
        GoRoute(
          path: qiblaPlacesLocation,
          builder: (_, _) => const Text('places-screen'),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: tasmeeTheme(container),
          routerConfig: router,
        ),
      ),
    );
    await settle(tester);
    return container;
  }

  testWidgets('«أماكني» says how many places there are and opens them', (
    tester,
  ) async {
    await pump(tester, 2);
    expect(find.text('أماكني'), findsOneWidget);
    expect(find.text('٢ من الأماكن المحفوظة'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('qibla-places-card')));
    await settle(tester);
    expect(find.text('places-screen'), findsOneWidget);
  });

  testWidgets('before the first place it says what they are for', (
    tester,
  ) async {
    await pump(tester, 0);
    expect(
      find.text('احفظ اتجاه القبلة في بيتك وعملك لتعود إليه بسهولة'),
      findsOneWidget,
    );
  });

  test('every kind has a label and an icon', () {
    final l = lookupAppLocalizations(const Locale('ar'));
    expect(
      QiblaPlaceKind.values.map((k) => placeKindLabel(l, k)).toSet(),
      hasLength(QiblaPlaceKind.values.length),
    );
    expect(
      QiblaRoomKind.values.map((k) => roomKindLabel(l, k)).toSet(),
      hasLength(QiblaRoomKind.values.length),
    );
    expect(placeKindLabel(l, QiblaPlaceKind.other), 'مكان غير معلوم');
    expect(roomKindIcon(QiblaRoomKind.bedroom), Icons.bed_outlined);
    expect(qiblaCaptureLocation('ab-12'), '/prayer/qibla?capture=ab-12');
  });
}
