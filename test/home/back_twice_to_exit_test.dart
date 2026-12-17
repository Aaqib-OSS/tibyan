import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tibyan/core/settings/settings_controller.dart';
import 'package:tibyan/features/home/back_twice_to_exit.dart';
import 'package:tibyan/features/settings/background_exit_choice.dart';
import 'package:tibyan/l10n/app_localizations.dart';

/// Android: the first Back on home shows a toast; a second within 2 s
/// opens the background dialog. Screens over home still pop to it.
void main() {
  late List<String> calls;
  late SharedPreferences prefs;
  const backgroundChannel = MethodChannel('app.tibyan/settings');
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(backgroundChannel, (call) async {
          calls.add(call.method);
          return true;
        });
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add(call.method);
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(backgroundChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  final navKey = GlobalKey<NavigatorState>();
  VoidCallback? rebuild;
  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: MaterialApp(
        navigatorKey: navKey,
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: StatefulBuilder(
          builder: (context, setState) {
            rebuild = () => setState(() {});
            return BackTwiceToExit(child: Scaffold(body: Text('home')));
          },
        ),
      ),
    ),
  );

  int pops() => calls.where((m) => m == 'moveTaskToBackground').length;
  const toast = 'اضغط مرة أخرى للخروج';

  testWidgets('android: back, toast; back again within 2 s exits; resets '
      'after 2 s', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pump(tester);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text(toast), findsOneWidget);
    expect(pops(), 0);
    expect(find.text('home'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('background-exit-keep')));
    await tester.pumpAndSettle();
    expect(pops(), 1);

    // After the window the first Back only warns again.
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(pops(), 1);
    expect(find.text(toast), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('android remembers a choice and settings can clear it', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pump(tester);

    Future<void> backTwice() async {
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    await backTwice();
    await tester.tap(find.byKey(const ValueKey('background-exit-remember')));
    await tester.tap(find.byKey(const ValueKey('background-exit-keep')));
    await tester.pumpAndSettle();
    expect(pops(), 1);
    await backTwice();
    expect(pops(), 2);
    expect(find.byType(AlertDialog), findsNothing);

    final context = tester.element(find.byType(BackTwiceToExit));
    await ProviderScope.containerOf(context)
        .read(backgroundExitChoiceProvider.notifier)
        .reset();
    await backTwice();
    expect(find.byType(AlertDialog), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('android: a screen over home pops back to home', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pump(tester);
    navKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('over')),
    );
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(find.text(toast), findsNothing);
    expect(pops(), 0);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('other platforms are unchanged', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pump(tester);
    expect(
      tester
          .widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope))
          .canPop,
      isTrue,
    );
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('android: home rebuilt while covered still asks before exit', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pump(tester);
    navKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Text('over')),
    );
    await tester.pumpAndSettle();
    // Home builds again under the screen (a provider changed), then the
    // screen is popped.
    rebuild!();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text(toast), findsOneWidget);
    expect(pops(), 0);
    debugDefaultTargetPlatformOverride = null;
  });
}
