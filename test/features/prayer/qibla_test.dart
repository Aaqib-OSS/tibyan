import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tibyan/features/prayer/data/qibla_places_repository.dart';
import 'package:tibyan/features/prayer/domain/qibla_places.dart';
import 'package:tibyan/features/prayer/presentation/qibla_places_widgets.dart';
import 'package:tibyan/features/prayer/services/prayer_native.dart';
import 'package:tibyan/features/prayer/services/prayer_runtime.dart';
import 'package:tibyan/core/ui/look_kit.dart';
import 'package:tibyan/features/prayer/domain/magnetic_declination.dart';
import 'package:tibyan/features/prayer/domain/prayer_settings.dart';
import 'package:tibyan/features/prayer/domain/qibla.dart';
import 'package:tibyan/features/prayer/presentation/qibla_camera.dart';
import 'package:tibyan/features/prayer/presentation/qibla_screen.dart';
import 'package:tibyan/features/mushaf/presentation/widgets/illuminated_frame.dart'
    show NumberFormatter;
import 'package:tibyan/features/prayer/prayer_providers.dart';
import 'package:tibyan/l10n/app_localizations.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import '../../tasmee/tasmee_test_env.dart';
import 'prayer_calc_test.dart' show cairo;

void main() {
  group('bearing to the Kaaba (great circle, from true north)', () {
    // Checked by hand with θ = atan2(sin Δλ·cos φ₂,
    // cos φ₁·sin φ₂ − sin φ₁·cos φ₂·cos Δλ).
    test('Cairo', () {
      // 136.14° for central Cairo (30.0444, 31.2357); often quoted ≈135.6.
      expect(qiblaBearing(30.0444, 31.2357), closeTo(136.14, 0.05));
    });
    test('London', () {
      expect(qiblaBearing(51.5074, -0.1278), closeTo(118.99, 0.05));
    });
    test('Jakarta', () {
      expect(qiblaBearing(-6.2088, 106.8456), closeTo(295.15, 0.05));
    });
    test('New York', () {
      expect(qiblaBearing(40.7128, -74.0060), closeTo(58.48, 0.05));
    });
    test('at Makkah it is defined and in range', () {
      final b = qiblaBearing(21.4, 39.8);
      expect(b, inInclusiveRange(0, 360));
    });
  });

  test('distance to the Kaaba', () {
    expect(kaabaDistanceKm(30.0444, 31.2357), closeTo(1287, 2));
    expect(kaabaDistanceKm(51.5074, -0.1278), closeTo(4794, 3));
    expect(kaabaDistanceKm(40.7128, -74.0060), closeTo(10306, 5));
    expect(kaabaDistanceKm(kaabaLat, kaabaLon), closeTo(0, 1e-6));
  });

  test('turning and the ±5° window', () {
    expect(turnTo(350, 10), closeTo(20, 1e-9));
    expect(turnTo(10, 350), closeTo(-20, 1e-9));
    expect(facesQibla(131.5, 136), isTrue);
    expect(facesQibla(140.9, 136), isTrue);
    expect(facesQibla(130.5, 136), isFalse);
    expect(facesQibla(141.5, 136), isFalse);
    expect(facesQibla(357, 1.5), isTrue);
  });

  test('great circle to the Kaaba: ends, length and bearing', () {
    final path = kaabaGreatCircle(51.5074, -0.1278, n: 32);
    expect(path, hasLength(33));
    expect(path.first.lat, closeTo(51.5074, 1e-6));
    expect(path.first.lon, closeTo(-0.1278, 1e-6));
    expect(path.last.lat, closeTo(kaabaLat, 1e-6));
    expect(path.last.lon, closeTo(kaabaLon, 1e-6));
    // Every point lies on the route: its distance to the Kaaba shrinks
    // evenly, and the first step heads along the Qibla bearing.
    final total = kaabaDistanceKm(51.5074, -0.1278);
    final mid = path[16];
    expect(kaabaDistanceKm(mid.lat, mid.lon), closeTo(total / 2, 1));
    expect(qiblaBearing(mid.lat, mid.lon), greaterThan(118.99));
    expect(kaabaGreatCircle(kaabaLat, kaabaLon), hasLength(2));
  });

  test('camera overlay: the Kaaba is in view within the field of view', () {
    expect(kaabaInView(0), 0);
    expect(kaabaInView(15), closeTo(.5, 1e-9));
    expect(kaabaInView(-30), -1);
    expect(kaabaInView(31), isNull);
    expect(kaabaInView(-120), isNull);
  });

  test('guidance text: direction from the signed turn, «قليلاً» up to 40°', () {
    final ar = lookupAppLocalizations(const Locale('ar'));
    final en = lookupAppLocalizations(const Locale('en'));
    final d = NumberFormatter(const Locale('ar'));
    final e = NumberFormatter(const Locale('en'));
    // qibla − heading, shortest way: 136 from 100 is +36 (right).
    expect(qiblaGuideText(ar, turnTo(100, 136), d), 'لفّ يميناً قليلاً ٣٦°');
    expect(qiblaGuideText(ar, turnTo(170, 136), d), 'لفّ شمالاً قليلاً ٣٤°');
    expect(qiblaGuideText(ar, turnTo(80, 136), d), 'لفّ يميناً ٥٦°');
    expect(qiblaGuideText(ar, turnTo(300, 136), d), 'لفّ شمالاً ١٦٤°');
    // Across north: from 350 to 10 is right 20.
    expect(qiblaGuideText(ar, turnTo(350, 10), d), 'لفّ يميناً قليلاً ٢٠°');
    expect(qiblaGuideText(ar, turnTo(132, 136), d), 'أنت في اتجاه القبلة');
    expect(qiblaGuideText(en, 41, e), 'Turn right 41°');
    expect(qiblaGuideText(en, -40, e), 'Turn left a little 40°');
  });

  test('magnetic declination (WMM 2025) matches the NOAA model', () {
    final when = DateTime(2026, 11, 24);
    expect(magneticDeclination(30.0444, 31.2357, when), closeTo(4.77, .05));
    expect(magneticDeclination(51.5074, -0.1278, when), closeTo(1.23, .05));
    expect(magneticDeclination(40.7128, -74.006, when), closeTo(-12.46, .05));
    expect(magneticDeclination(-33.8688, 151.2093, when), closeTo(12.83, .05));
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
      Stream<CompassReading>? readings,
      double textScale = 1,
      bool desktop = false,
      Size size = const Size(390, 1400),
      List overrides = const [],
      Future<void> Function(ProviderContainer)? before,
    }) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const s = PrayerSettings(enabled: true, place: cairo);
      final container = await tasmeeContainer(
        tester,
        data,
        prefs: {prayerSettingsKey: s.encode()},
        overrides: overrides,
      );
      // Data first: a write while the screen watches the tables would wait
      // on fake time.
      if (before != null) await tester.runAsync(() => before(container));
      await tester.pumpWidget(
        tasmeeApp(
          container,
          LookTheme(
            child: QiblaScreen(
              readings: readings,
              trueNorth: true,
              desktop: desktop,
              mapTiles: false,
            ),
          ),
          theme: tasmeeTheme(container),
        ),
      );
      await tester.pump();
    }

    testWidgets('live: turn hints, then aligned with one haptic tick', (
      tester,
    ) async {
      final haptics = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add('${call.arguments}');
          }
          return null;
        },
      );
      final c = StreamController<CompassReading>();
      addTearDown(c.close);
      await pump(tester, readings: c.stream);
      expect(find.byKey(const ValueKey('qibla-degrees')), findsOneWidget);
      final km = tester.widget<Text>(
        find.byKey(const ValueKey('qibla-distance')),
      );
      expect(km.data, contains('١٢٨٧'));
      c.add((heading: 90.0, accuracy: 10));
      await tester.pump();
      expect(find.text('لفّ يميناً ٤٦°'), findsOneWidget);
      // The Kaaba mark sits on the compass ring; the camera is offered.
      expect(find.byType(KaabaBadge), findsOneWidget);
      expect(find.byKey(const ValueKey('qibla-open-camera')), findsOneWidget);
      for (var i = 0; i < 30; i++) {
        c.add((heading: 136.0, accuracy: 10));
        await tester.pump();
      }
      expect(find.text('أنت في اتجاه القبلة'), findsWidgets);
      expect(find.byKey(const ValueKey('qibla-toast')), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const ValueKey('qibla-toast')), findsNothing);
      expect(haptics, hasLength(1));
      expect(find.byKey(const ValueKey('qibla-calibrate')), findsNothing);
    });

    testWidgets('low accuracy: the calibration and interference hint', (
      tester,
    ) async {
      final c = StreamController<CompassReading>();
      addTearDown(c.close);
      await pump(tester, readings: c.stream);
      c.add((heading: 10.0, accuracy: 45));
      await tester.pump();
      expect(find.byKey(const ValueKey('qibla-calibrate')), findsOneWidget);
    });

    testWidgets('no compass: the still diagram and instructions, 200% text', (
      tester,
    ) async {
      await pump(tester, readings: const Stream.empty(), textScale: 2);
      await tester.pump(const Duration(seconds: 4));
      expect(find.byKey(const ValueKey('qibla-no-sensor')), findsOneWidget);
      expect(find.byKey(const ValueKey('qibla-turn')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the toast fires once per entry into the Qibla', (
      tester,
    ) async {
      final haptics = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add('${call.arguments}');
          }
          return null;
        },
      );
      final c = StreamController<CompassReading>();
      addTearDown(c.close);
      await pump(tester, readings: c.stream);
      Future<void> feed(double h) async {
        for (var i = 0; i < 30; i++) {
          c.add((heading: h, accuracy: 10));
          await tester.pump(const Duration(milliseconds: 10));
        }
      }

      final toast = find.byKey(const ValueKey('qibla-toast'));
      await feed(60);
      expect(toast, findsNothing);
      await feed(136);
      expect(toast, findsOneWidget);
      expect(find.text('ثبّت الموبايل'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(toast, findsNothing);
      // Staying aligned: no second toast, no second haptic.
      await feed(137);
      await tester.pump(const Duration(seconds: 2));
      expect(toast, findsNothing);
      expect(haptics, hasLength(1));
      // Leave and come back: once more.
      await feed(60);
      await feed(136);
      expect(toast, findsOneWidget);
      expect(haptics, hasLength(2));
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('reduce motion: the toast still shows', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final c = StreamController<CompassReading>();
      addTearDown(c.close);
      await pump(tester, readings: c.stream);
      for (var i = 0; i < 30; i++) {
        c.add((heading: 136.0, accuracy: 10));
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(find.byKey(const ValueKey('qibla-toast')), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const ValueKey('qibla-toast')), findsNothing);
    });

    testWidgets('no compass: no camera button', (tester) async {
      await pump(tester, readings: const Stream.empty());
      await tester.pump(const Duration(seconds: 4));
      expect(find.byKey(const ValueKey('qibla-open-camera')), findsNothing);
      expect(find.byKey(const ValueKey('qibla-dial')), findsOneWidget);
    });

    testWidgets('desktop: the map with the line, bearing, distance, offline', (
      tester,
    ) async {
      await pump(tester, desktop: true, size: const Size(1200, 900));
      await tester.pump();
      expect(find.byKey(const ValueKey('qibla-map')), findsOneWidget);
      expect(find.byKey(const ValueKey('qibla-degrees')), findsOneWidget);
      expect(find.byKey(const ValueKey('qibla-distance')), findsOneWidget);
      expect(find.byKey(const ValueKey('qibla-map-offline')), findsOneWidget);
      expect(find.byKey(const ValueKey('qibla-desktop-note')), findsOneWidget);
      expect(find.byType(KaabaBadge), findsOneWidget);
      expect(find.byKey(const ValueKey('qibla-dial')), findsNothing);
      expect(find.byKey(const ValueKey('qibla-open-camera')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    group('«أماكني»', () {
      // 50 m from the saved home, with a precise fix.
      const fix = (lat: 30.0444, lon: 31.2357, accuracy: 12.0);

      Future<(_Native, QiblaPlacesRepository, StreamController<CompassReading>)>
      open(
        WidgetTester tester, {
        Future<void> Function(QiblaPlacesRepository)? seed,
        bool supported = true,
        ({double lat, double lon, double? accuracy}) at = fix,
      }) async {
        final native = _Native(at);
        final c = StreamController<CompassReading>();
        addTearDown(c.close);
        late QiblaPlacesRepository repo;
        await pump(
          tester,
          readings: c.stream,
          overrides: [
            prayerNativeProvider.overrideWithValue(native),
            qiblaPlacesSupportedProvider.overrideWithValue(supported),
          ],
          before: (container) async {
            repo = container.read(qiblaPlacesRepositoryProvider);
            if (seed != null) await seed(repo);
          },
        );
        await settle(tester);
        return (native, repo, c);
      }

      Future<void> face(
        WidgetTester tester,
        StreamController<CompassReading> c,
      ) async {
        for (var i = 0; i < 30; i++) {
          c.add((heading: 136.0, accuracy: 10));
          await tester.pump();
        }
        await settle(tester);
      }

      testWidgets('facing the qibla somewhere new offers to save it; «احفظ» '
          'uses the precise live fix at once, then the room', (tester) async {
        final (native, repo, c) = await open(tester);
        expect(native.calls.first, (ask: false, precise: true));
        expect(find.byKey(const ValueKey('qibla-places-card')), findsOneWidget);
        await face(tester, c);
        expect(find.byKey(const ValueKey('qibla-save-card')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('qibla-save-kind-work')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('qibla-save')));
        await settle(tester);
        // The live fix is within 100 m: no new wait for GPS.
        expect(native.calls, isNot(contains((ask: true, precise: true))));
        await tester.tap(find.byKey(const ValueKey('qibla-kind-office')));
        await settle(tester);
        await tester.tap(find.byKey(const ValueKey('qibla-text-save')));
        await settle(tester);
        final place = (await tester.runAsync(repo.places))!.single;
        expect(place.kind, QiblaPlaceKind.work);
        expect(place.row.name, 'العمل');
        expect(place.row.lat, 30.044);
        expect(place.spots.single.kind, 'office');
        expect(
          place.spots.single.bearing,
          closeTo(qiblaBearing(fix.lat, fix.lon), 1e-9),
        );
        expect(place.spots.single.accuracy, 10);
      });

      testWidgets('an approximate live fix: «احفظ» asks for a precise one', (
        tester,
      ) async {
        final (native, _, c) = await open(
          tester,
          at: (lat: 30.0444, lon: 31.2357, accuracy: 2000.0),
        );
        await face(tester, c);
        await tester.tap(find.byKey(const ValueKey('qibla-save')));
        await settle(tester);
        expect(native.calls.last, (ask: true, precise: true));
      });

      testWidgets('«ليس الآن» puts it off here', (tester) async {
        final (_, repo, c) = await open(tester);
        await face(tester, c);
        await tester.tap(find.byKey(const ValueKey('qibla-not-now')));
        await settle(tester);
        expect(find.byKey(const ValueKey('qibla-save-card')), findsNothing);
        expect(repo.snoozed(fix.lat, fix.lon, DateTime.now()), isTrue);
        expect(await tester.runAsync(repo.places), isEmpty);
      });

      testWidgets('at a saved place: «أنت في: …» with its rooms, no offer', (
        tester,
      ) async {
        final (_, _, c) = await open(
          tester,
          seed: (repo) async {
            final h = await repo.addPlace(
              QiblaPlaceKind.home,
              'المنزل',
              lat: 30.0448,
              lon: 31.2360,
            );
            await repo.addSpot(h, QiblaRoomKind.living, 'غرفة المعيشة');
          },
        );
        expect(find.text('أنت في: المنزل'), findsOneWidget);
        expect(find.text('غرفة المعيشة'), findsOneWidget);
        await face(tester, c);
        expect(find.byKey(const ValueKey('qibla-save-card')), findsNothing);
      });

      testWidgets('not offered where there is no compass or cloud', (
        tester,
      ) async {
        await open(tester, supported: false);
        expect(find.byKey(const ValueKey('qibla-places-card')), findsNothing);
      });
    });

    testWidgets('desktop at 200% text: no overflow', (tester) async {
      await pump(
        tester,
        desktop: true,
        size: const Size(800, 900),
        textScale: 2,
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('qibla-map')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _Native extends PrayerNative {
  _Native(this.fix);

  final ({double lat, double lon, double? accuracy})? fix;
  final calls = <({bool ask, bool precise})>[];

  @override
  Future<({double lat, double lon, double? accuracy})?> locate({
    bool ask = true,
    bool precise = false,
  }) async {
    calls.add((ask: ask, precise: precise));
    return fix;
  }
}
