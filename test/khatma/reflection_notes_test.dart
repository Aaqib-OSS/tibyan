import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tibyan/features/mushaf/presentation/widgets/page_interaction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/khatma/data/activity_repository.dart';
import 'package:tibyan/features/khatma/khatma_providers.dart';
import 'package:tibyan/features/khatma/presentation/journal_screen.dart';

import '../tasmee/tasmee_test_env.dart';

void main() {
  late TasmeeTestData data;
  setUpAll(() => data = TasmeeTestData.open());
  tearDownAll(() => data.close());

  testWidgets('a tap on a shaded verse shows its note; «×» deletes it', (
    tester,
  ) async {
    final container = await tasmeeContainer(tester, data);
    final repo = container.read(activityRepositoryProvider);
    final note = (await tester.runAsync(
      () => repo.addReflection(
        surah: 2,
        ayah: 255,
        text: 'آية الكرسي',
        additionalVerses: const [(2, 256)],
      ),
    ))!;
    // A note on two verses shades both.
    expect(reflectionVerses(note), {(2, 255), (2, 256)});

    await tester.pumpWidget(
      tasmeeApp(
        container,
        Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () =>
                  showReflectionNotes(context, surah: 2, ayah: 256),
              child: const Text('open'),
            ),
          ),
        ),
        theme: tasmeeTheme(container),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    expect(find.byKey(const ValueKey('reflection-notes')), findsOneWidget);
    expect(find.text('آية الكرسي'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('reflection-remove-${note.uuid}')));
    await settle(tester);
    await tester.tap(find.text('احذف'));
    await settle(tester);
    final left = await tester.runAsync(() => repo.watchReflections().first);
    expect(left, isEmpty);
    // Nothing left: the sheet closes itself.
    expect(find.byKey(const ValueKey('reflection-notes')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a note on two verses names both in its sheet', (tester) async {
    final container = await tasmeeContainer(tester, data);
    await tester.pumpWidget(
      tasmeeApp(
        container,
        Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => showReflectionSheet(
                context,
                surah: 1,
                ayah: 2,
                additionalVerses: const [(1, 3)],
              ),
              child: const Text('open'),
            ),
          ),
        ),
        theme: tasmeeTheme(container),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    final label = tester.widget<Text>(
      find.byKey(const ValueKey('reflection-sheet-verses')),
    );
    expect(label.data, contains('الآيات ٢–٣'));
    await tester.pumpWidget(const SizedBox());
  });

  test('one «×» per run of shaded verses', () {
    const a = (surah: 2, ayah: 1), b = (surah: 2, ayah: 2);
    const c = (surah: 2, ayah: 3), d = (surah: 2, ayah: 4);
    expect(shadeRunStarts([a, a, b, c, d], {b, c}), [b]);
    expect(shadeRunStarts([a, b, c, d], {a, c, d}), [a, c]);
    expect(shadeRunStarts([a, b], const {}), isEmpty);
  });

  testWidgets('the page «×» asks, then deletes the notes; a long press '
      'reaches the verse menu', (tester) async {
    final container = await tasmeeContainer(tester, data);
    final repo = container.read(activityRepositoryProvider);
    await tester.runAsync(
      () => repo.addReflection(surah: 1, ayah: 2, text: 'الحمد'),
    );
    var menu = 0;
    await tester.pumpWidget(
      tasmeeApp(
        container,
        Consumer(
          builder: (context, ref, _) => Scaffold(
            body: Column(
              children: [
                FilledButton(
                  onPressed: () => showReflectionNotes(
                    context,
                    surah: 1,
                    ayah: 2,
                    onVerseMenu: () => menu++,
                  ),
                  child: const Text('long'),
                ),
                FilledButton(
                  onPressed: () =>
                      removeReflectionsOn(context, ref, surah: 1, ayah: 2),
                  child: const Text('x'),
                ),
              ],
            ),
          ),
        ),
        theme: tasmeeTheme(container),
      ),
    );
    await tester.tap(find.text('long'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('reflection-verse-menu')));
    await settle(tester);
    expect(menu, 1);
    await tester.tap(find.text('x'));
    await settle(tester);
    expect(
      find.byKey(const ValueKey('reflection-remove-confirm')),
      findsOneWidget,
    );
    await tester.tap(find.text('احذف'));
    await settle(tester);
    expect(await tester.runAsync(() => repo.watchReflections().first), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
