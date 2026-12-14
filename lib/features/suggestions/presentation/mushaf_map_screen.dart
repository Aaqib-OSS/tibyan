import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/theme/interface_style.dart';
import '../../../core/ui/look_kit.dart';
import '../../../core/ui/responsive.dart';
import '../../../l10n/app_localizations.dart';
import '../../hifz/domain/recitation_record.dart' show VerseState;
import '../../hifz/hifz_providers.dart';
import '../../mushaf/mushaf_providers.dart';
import '../../mushaf/presentation/widgets/illuminated_frame.dart'
    show NumberFormatter;
import '../data/signals_reader.dart';
import '../domain/mushaf_map.dart';
import '../suggestion_providers.dart';

final mushafMapProvider = FutureProvider<MushafMap>((ref) async {
  final edition = ref.watch(editionProvider);
  final reader = await ref.watch(signalsReaderProvider.future);
  final cells = await ref.watch(verseCellsProvider.future);
  final strengths = await ref.watch(verseStrengthsProvider.future);
  var review = <int>{};
  try {
    final p = await ref.watch(hifzProgressProvider.future);
    review = {
      for (final e in p.states.entries)
        if (e.value == VerseState.needsReview) e.key,
    };
  } catch (_) {}
  // A riwaya's pages are numbered in its own pack: surahs there.
  final bySurah = edition.isRiwaya;
  final ids = <String, int>{for (final (i, c) in cells.indexed) c.$1: i + 1};
  return buildMushafMap(
    cellsOfVerse: [
      for (final (_, surah, p1441, p1405, sh0, sh1) in cells)
        bySurah
            ? [surah]
            : switch (edition) {
                MushafEdition.madina1405 => [p1405],
                MushafEdition.shamarly => [for (var p = sh0; p <= sh1; p++) p],
                _ => [p1441],
              },
    ],
    verses: reader.verses.refs,
    firstCell: bySurah || edition != MushafEdition.shamarly ? 1 : 2,
    lastCell: bySurah ? 114 : edition.pageCount,
    bySurah: bySurah,
    readIds: SignalsReader.versesRead(
      await reader.sessionsSince(DateTime(2000)),
    ),
    memorizedIds: {
      for (final k in strengths.keys)
        if (ids[k] case final int id) id,
    },
    reviewIds: review,
  );
});

/// «خريطة المصحف»: a cell a page; tap opens the page, or the tasmee of a
/// page that needs review.
class MushafMapScreen extends ConsumerWidget {
  const MushafMapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final map = ref.watch(mushafMapProvider).value;
    return LookScaffold(
      maxWidth: ContentWidth.text,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LookTopBar(title: l.mapTitle),
            Expanded(
              child: map == null
                  ? const Center(child: CircularProgressIndicator())
                  : MushafMapView(map: map),
            ),
          ],
        ),
      ),
    );
  }
}

Color cellColor(BuildContext context, CellState s) {
  final look = context.look;
  return switch (s) {
    CellState.unread => look.line,
    CellState.read => readCellColor(
      look.accent,
      look.line,
      dark: Theme.of(context).brightness == Brightness.dark,
    ),
    CellState.memorized => look.accent,
    CellState.review => look.gold,
  };
}

/// A read page: a light wash of [accent] in the day. At night the same
/// wash over a dark ground came out darker than an unread cell ([line]);
/// there it is the accent lifted until it stands out brighter than
/// [line], so read still reads as «more lit» than unread.
Color readCellColor(Color accent, Color line, {required bool dark}) {
  if (!dark) return accent.withValues(alpha: .35);
  var c = Color.lerp(line, accent, .6)!;
  for (
    var i = 0;
    i < 6 && c.computeLuminance() <= line.computeLuminance() * 1.4;
    i++
  ) {
    c = Color.lerp(c, Colors.white, .2)!;
  }
  return c;
}

class MushafMapView extends StatelessWidget {
  const MushafMapView({super.key, required this.map});

  final MushafMap map;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final look = context.look;
    final digits = NumberFormatter(Localizations.localeOf(context));
    final value = map.bySurah ? l.mapSurahsValue : l.mapPagesValue;
    Widget stat(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(k, style: TextStyle(color: look.ink)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              v,
              textAlign: TextAlign.end,
              style: TextStyle(fontWeight: FontWeight.w700, color: look.accent),
            ),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: look.surface,
            borderRadius: BorderRadius.circular(look.radius),
            border: Border.all(color: look.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              stat(l.mapRead, value(map.read, digits(map.read))),
              Divider(color: look.line, height: 1),
              stat(
                l.mapMemorized,
                value(
                  map.count(CellState.memorized) + map.count(CellState.review),
                  digits(
                    map.count(CellState.memorized) +
                        map.count(CellState.review),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, box) {
                  final columns = map.bySurah ? 12 : 20;
                  final size = (box.maxWidth - (columns - 1) * 2) / columns;
                  return Wrap(
                    spacing: 2,
                    runSpacing: 2,
                    children: [
                      for (final c in map.cells)
                        Semantics(
                          button: true,
                          label: map.bySurah
                              ? digits(c.number)
                              : l.mapCellPage(digits(c.number)),
                          child: GestureDetector(
                            key: ValueKey('map-cell-${c.number}'),
                            onTap: () => context.push(map.routeOf(c)),
                            child: Container(
                              width: size,
                              height: size,
                              decoration: BoxDecoration(
                                color: cellColor(context, c.state),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  for (final (s, label) in [
                    (CellState.unread, l.mapUnread),
                    (CellState.read, l.mapReadLegend),
                    (CellState.memorized, l.mapMemorizedLegend),
                    (CellState.review, l.mapReview),
                  ])
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          color: cellColor(context, s),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            label,
                            style: TextStyle(fontSize: 12, color: look.sub),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          map.bySurah ? l.mapSurahHint : l.mapHint,
          style: TextStyle(fontSize: 12, color: look.sub),
        ),
      ],
    );
  }
}
