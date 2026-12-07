import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tibyan/core/router/app_back_scope.dart';

/// Android's Back on a screen: an overlay of the screen goes first, a
/// screen with nothing under it goes home, a sheet closes; iOS unchanged.
void main() {
  late List<String> exits;
  setUp(() {
    exits = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemNavigator.pop') exits.add(call.method);
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  final busy = ValueNotifier(false);
  var unwound = 0;

  GoRouter routerAt(String at) => GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('home')),
      ),
      GoRoute(
        path: '/screen',
        builder: (_, _) => ValueListenableBuilder(
          valueListenable: busy,
          builder: (_, b, _) => AppBackScope(
            busy: b,
            onUnwind: () {
              unwound++;
              busy.value = false;
            },
            child: const Scaffold(body: Text('screen')),
          ),
        ),
        routes: [
          GoRoute(
            path: 'child',
            builder: (_, _) =>
                const AppBackScope(child: Scaffold(body: Text('child'))),
          ),
        ],
      ),
    ],
  );

  Future<GoRouter> pump(WidgetTester tester, String at) async {
    busy.value = false;
    unwound = 0;
    final router = routerAt(at);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('android: a screen with nothing under it goes home', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final router = await pump(tester, '/screen');
    await back(tester);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/');
    expect(find.text('home'), findsOneWidget);
    expect(exits, isEmpty);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('android: an overlay goes first, then home', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final router = await pump(tester, '/screen');
    busy.value = true;
    await tester.pump();
    await back(tester);
    expect(unwound, 1);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/screen');
    await back(tester);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/');
    expect(exits, isEmpty);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('android: a child screen pops to its parent', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final router = await pump(tester, '/screen/child');
    await back(tester);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/screen');
    expect(find.text('screen'), findsOneWidget);
    await back(tester);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/');
    expect(exits, isEmpty);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('android: an open sheet closes, the screen stays', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final router = await pump(tester, '/screen');
    unawaited(
      showModalBottomSheet<void>(
        context: tester.element(find.text('screen')),
        builder: (_) => const Text('sheet'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('sheet'), findsOneWidget);
    await back(tester);
    expect(find.text('sheet'), findsNothing);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/screen');
    expect(exits, isEmpty);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('iOS: unchanged, the scope never holds Back', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pump(tester, '/screen');
    busy.value = true;
    await tester.pump();
    expect(find.text('screen'), findsOneWidget);
    expect(
      tester
          .widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope).last)
          .canPop,
      isTrue,
    );
    debugDefaultTargetPlatformOverride = null;
  });
}
