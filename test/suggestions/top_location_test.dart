import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tibyan/features/suggestions/domain/feature_routes.dart';
import 'package:tibyan/features/suggestions/domain/signals.dart';
import 'package:tibyan/features/suggestions/suggestion_runtime.dart';

void main() {
  // A pushed tafsir was never counted: the router's uri stays on «/».
  testWidgets('a pushed screen counts as the location used', (tester) async {
    final r = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Text('home'),
          routes: [
            GoRoute(
              path: 'mushaf',
              builder: (_, _) => const Text('m'),
              routes: [
                GoRoute(path: 'tafsir', builder: (_, _) => const Text('t')),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(r.dispose);
    final seen = <List<String>>[];
    r.routerDelegate.addListener(
      () => seen.add(
        featuresAt(topLocation(r.routerDelegate.currentConfiguration)),
      ),
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: r));
    unawaited(r.push('/mushaf/tafsir?s=1&a=1'));
    await tester.pumpAndSettle();
    expect(seen.last, contains(FeatureId.tafsir));
  });
}
