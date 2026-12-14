import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/db/content_database.dart' show AyahRow;
import '../../../core/theme/interface_style.dart';
import '../../../core/ui/look_kit.dart';
import '../../mushaf/data/mushaf_repository.dart';
import '../../../l10n/app_localizations.dart';
import '../../hifz/presentation/similar_sheet.dart' show SimilarVerseText;
import '../../mushaf/mushaf_providers.dart';
import '../../mushaf/presentation/mushaf_screen.dart' show surahName;
import '../../mushaf/presentation/widgets/illuminated_frame.dart'
    show NumberFormatter;
import '../domain/signals.dart';
import '../domain/suggestion_routes.dart';

/// «المتشابهات»: two similar verses side by side (stacked on a phone),
/// their differing words marked, then the tasmee of both. The text is the
/// mushaf's own, in its usual font.
class CompareVersesScreen extends ConsumerWidget {
  const CompareVersesScreen({super.key, required this.a, required this.b});

  final VerseRef a;
  final VerseRef b;

  /// `s:a`.
  static VerseRef? parse(String? text) {
    final p = (text ?? '').split(':');
    if (p.length != 2) return null;
    final s = int.tryParse(p[0]), v = int.tryParse(p[1]);
    if (s == null || v == null || s < 1 || s > 114 || v < 1) return null;
    return (surah: s, ayah: v);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final look = context.look;
    final digits = NumberFormatter(Localizations.localeOf(context));
    final surahs = ref.watch(surahsProvider).value;
    AyahRow? find(VerseRef v) => ref
        .watch(surahAyahsProvider(v.surah))
        .value
        ?.where((r) => r.number == v.ayah)
        .firstOrNull;
    final ra = find(a), rb = find(b);
    Set<String> words(AyahRow? r) =>
        r == null ? const {} : r.displayBody.split(' ').toSet();
    final wa = words(ra), wb = words(rb);

    String name(VerseRef v) => l.sgVerse(
      surahs == null ? '${v.surah}' : surahName(context, surahs[v.surah - 1]),
      digits(v.ayah),
    );

    Widget panel(VerseRef v, AyahRow? row, Set<String> other) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: look.surface,
        borderRadius: BorderRadius.circular(look.radius),
        border: Border.all(color: look.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            name(v),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: look.goldText,
            ),
          ),
          const SizedBox(height: 4),
          if (row == null)
            const Center(child: CircularProgressIndicator())
          else
            SimilarVerseText(
              verses: [row],
              marked: row.displayBody
                  .split(' ')
                  .where((w) => !other.contains(w))
                  .toSet(),
            ),
        ],
      ),
    );

    final first = a.surah < b.surah || (a.surah == b.surah && a.ayah <= b.ayah)
        ? a
        : b;
    final last = identical(first, a) ? b : a;
    return LookScaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LookTopBar(title: l.sgCompareTitle),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth >= 720;
                  final pa = panel(a, ra, wb), pb = panel(b, rb, wa);
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      Text(l.sgCompareHint, style: TextStyle(color: look.sub)),
                      const SizedBox(height: 12),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: pa),
                            const SizedBox(width: 12),
                            Expanded(child: pb),
                          ],
                        )
                      else ...[
                        pa,
                        pb,
                      ],
                      const SizedBox(height: 8),
                      // Both in one tasmee when they are close; else each.
                      if (first.surah == last.surah &&
                          last.ayah - first.ayah <= 20)
                        FilledButton(
                          key: const ValueKey('compare-tasmee'),
                          onPressed: () => context.push(
                            tasmeeRoute(
                              first.surah,
                              first.ayah,
                              last.surah,
                              last.ayah,
                            ),
                          ),
                          child: Text(l.sgCompareTasmee),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final v in [first, last])
                              FilledButton(
                                key: ValueKey(
                                  'compare-tasmee-${v.surah}:${v.ayah}',
                                ),
                                onPressed: () => context.push(
                                  tasmeeRoute(v.surah, v.ayah, v.surah, v.ayah),
                                ),
                                child: Text('${l.sgTasmeeNow}: ${name(v)}'),
                              ),
                          ],
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
