import 'package:flutter/material.dart';

import '../../../core/ui/app_toast.dart';
import '../../../core/ui/look_kit.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../mushaf/mushaf_providers.dart';
import '../../mushaf/presentation/widgets/illuminated_frame.dart'
    show NumberFormatter;
import '../data/hifz_repository.dart';
import '../data/hifz_store.dart';
import '../domain/recitation_record.dart';
import '../domain/strength.dart';
import '../hifz_providers.dart';
import 'hifz_screen.dart';
import 'progress_tabs.dart' show StateChip;
import 'strength_style.dart';

/// Pages of the edition being read, or the 114 surahs, coloured by the
/// strength of their weakest memorized verse. Pinch (or the zoom buttons)
/// to make the cells larger or smaller; tap a cell to test it.
class HifzMapScreen extends ConsumerStatefulWidget {
  const HifzMapScreen({super.key});

  @override
  ConsumerState<HifzMapScreen> createState() => _HifzMapScreenState();
}

class _HifzMapScreenState extends ConsumerState<HifzMapScreen> {
  bool _surahs = false;

  /// Three shades of mastery (memorized, mastered, needs review) in place
  /// of the four strengths.
  bool _mastery = false;
  double _cell = 46;
  double _pinchStart = 46;
  double _spread = 0;
  final _pointers = <int, Offset>{};

  double _distance() {
    final p = _pointers.values.toList();
    return (p[0] - p[1]).distance;
  }

  static const _min = 30.0;
  static const _max = 110.0;

  void _zoom(double to) => setState(() => _cell = to.clamp(_min, _max));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final edition = ref.watch(editionProvider);
    final strengths = ref.watch(verseStrengthsProvider).value ?? const {};
    final cells = ref.watch(verseCellsProvider).value;
    final surahs = ref.watch(surahsProvider).value;
    final digits = NumberFormatter(Localizations.localeOf(context));
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    // A riwaya's pages are numbered in its own pack: surahs only there.
    final bySurah = _surahs || edition.isRiwaya;

    final byVerse = <String, List<int>>{};
    for (final (ref, surah, p1441, p1405, sh0, sh1)
        in cells ?? const <(String, int, int, int, int, int)>[]) {
      byVerse[ref] = bySurah
          ? [surah]
          : switch (edition) {
              MushafEdition.madina1441 => [p1441],
              MushafEdition.madina1405 => [p1405],
              MushafEdition.shamarly => [for (var p = sh0; p <= sh1; p++) p],
              // Not reached: a riwaya edition shows the surah map only.
              _ => const <int>[],
            };
    }
    final levels = cellStrengths(strengths, (r) => byVerse[r] ?? const []);
    // Mastery: a cell shows its most pressing state (needs review, then
    // memorized only, then mastered). Verse ids follow the cells' order.
    final states = <int, VerseState>{};
    if (_mastery) {
      final verseStates =
          ref.watch(hifzProgressProvider).value?.states ?? const {};
      const rank = {
        VerseState.needsReview: 3,
        VerseState.memorized: 2,
        VerseState.mastered: 1,
      };
      final all = cells ?? const <(String, int, int, int, int, int)>[];
      for (var i = 0; i < all.length; i++) {
        final st = verseStates[i + 1];
        if (st == null) continue;
        for (final c in byVerse[all[i].$1] ?? const <int>[]) {
          final old = states[c];
          if (old == null || rank[st]! > rank[old]!) states[c] = st;
        }
      }
    }
    final first = bySurah || edition != MushafEdition.shamarly ? 1 : 2;
    final last = bySurah ? 114 : edition.pageCount;
    final width = bySurah ? _cell * 2.2 : _cell;

    Future<void> open(int n) async {
      final kind = bySurah ? HifzUnitKind.surah : HifzUnitKind.page;
      final unit = await ref
          .read(hifzRepositoryProvider)
          .unit(kind, n, edition);
      if (unit == null || !context.mounted) return;
      await openHifzTest(
        context,
        ref,
        kind: kind,
        fromRef: unit.fromRef,
        toRef: unit.toRef,
      );
    }

    /// Long press: «امسح حفظ هذه الآيات» for the cell's memorized verses,
    /// after a confirmation.
    Future<void> clear(int n, String where) async {
      final refs = [
        for (final e in byVerse.entries)
          if (e.value.contains(n) && strengths.containsKey(e.key)) e.key,
      ];
      final messenger = ScaffoldMessenger.of(context);
      if (refs.isEmpty) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(appToast(content: Text(l.hifzClearNone)));
        return;
      }
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l.hifzClear),
          content: Text(
            l.hifzClearBody(refs.length, digits(refs.length), where),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              key: const ValueKey('hifz-clear-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.hifzClear),
            ),
          ],
        ),
      );
      if (yes != true) return;
      await ref.read(userDatabaseProvider).clearVerseStrengths(refs);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(appToast(content: Text(l.hifzClearDone)));
    }

    return LookScaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LookTopBar(
              title: l.hifzMap,
              actions: [
                IconButton(
                  tooltip: l.mapZoomOut,
                  onPressed: _cell > _min ? () => _zoom(_cell - 12) : null,
                  icon: const Icon(Icons.zoom_out),
                ),
                IconButton(
                  tooltip: l.mapZoomIn,
                  onPressed: _cell < _max ? () => _zoom(_cell + 12) : null,
                  icon: const Icon(Icons.zoom_in),
                ),
              ],
            ),
            Expanded(
              child: Column(
                children: [
                  if (!edition.isRiwaya)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: SegmentedButton<bool>(
                        segments: [
                          ButtonSegment(value: false, label: Text(l.mapPages)),
                          ButtonSegment(value: true, label: Text(l.mapSurahs)),
                        ],
                        selected: {_surahs},
                        onSelectionChanged: (s) =>
                            setState(() => _surahs = s.first),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(l.hifzMapShowStrength),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(l.hifzMapShowMastery),
                        ),
                      ],
                      selected: {_mastery},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) =>
                          setState(() => _mastery = s.first),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      children: [
                        if (_mastery)
                          for (final s in [
                            VerseState.memorized,
                            VerseState.mastered,
                            VerseState.needsReview,
                          ])
                            StateChip(state: s, label: stateLabel(l, s))
                        else
                          for (final s in Strength.values)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _Swatch(strength: s, size: 20),
                                const SizedBox(width: 4),
                                Text(
                                  strengthLabel(l, s),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    // Pinch: a raw listener, so the grid still scrolls with one
                    // finger.
                    child: Listener(
                      onPointerDown: (e) {
                        _pointers[e.pointer] = e.position;
                        if (_pointers.length == 2) {
                          _pinchStart = _cell;
                          _spread = _distance();
                        }
                      },
                      onPointerMove: (e) {
                        _pointers[e.pointer] = e.position;
                        if (_pointers.length == 2 && _spread > 0) {
                          _zoom(_pinchStart * _distance() / _spread);
                        }
                      },
                      onPointerUp: (e) => _pointers.remove(e.pointer),
                      onPointerCancel: (e) => _pointers.remove(e.pointer),
                      child: GridView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: width,
                          mainAxisExtent: _cell,
                          mainAxisSpacing: 4,
                          crossAxisSpacing: 4,
                        ),
                        itemCount: last - first + 1,
                        itemBuilder: (context, i) {
                          final n = first + i;
                          final s = levels[n] ?? Strength.none;
                          final st = _mastery ? states[n] : null;
                          final label = bySurah
                              ? (surahs == null
                                    ? digits(n)
                                    : (arabic
                                          ? surahs[n - 1].nameAr
                                          : surahs[n - 1].nameEn))
                              : digits(n);
                          final spoken = bySurah
                              ? l.surahWord(label)
                              : l.pageOf(digits(n));
                          return _Cell(
                            label: label,
                            number: bySurah ? digits(n) : null,
                            strength: _mastery ? Strength.none : s,
                            state: st,
                            size: _cell,
                            semantics: l.mapCell(
                              spoken,
                              _mastery
                                  ? stateLabel(l, st ?? VerseState.none)
                                  : strengthLabel(l, s),
                            ),
                            onTap: () => open(n),
                            onLongPress: () => clear(n, spoken),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.strength, required this.size});

  final Strength strength;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: size * 1.3,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: strengthFill(strength, tokens.mode),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: tokens.colors.border),
      ),
      child: StrengthBars(
        strength: strength,
        color: strengthInk(strength, tokens.mode, tokens.colors.ink),
        height: size * 0.55,
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.label,
    required this.number,
    required this.strength,
    required this.size,
    required this.semantics,
    required this.onTap,
    this.onLongPress,
    this.state,
  });

  /// The mastery shade, in place of the strength.
  final VerseState? state;
  final String label;
  final String? number;
  final Strength strength;
  final double size;
  final String semantics;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final st = state;
    final ink = st != null
        ? stateInk(st, tokens.mode, tokens.colors.ink)
        : strengthInk(strength, tokens.mode, tokens.colors.ink);
    return Semantics(
      button: true,
      label: semantics,
      onLongPressHint: AppLocalizations.of(context).hifzClear,
      excludeSemantics: true,
      child: Material(
        color: st != null
            ? stateFill(st, tokens.mode)
            : strengthFill(strength, tokens.mode),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(color: tokens.colors.border, width: 0.8),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      number == null ? label : '$number $label',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: (size * 0.3).clamp(10, 18),
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                  ),
                ),
                if (st != null && size >= 34)
                  Icon(
                    stateIcon(st),
                    size: (size * 0.26).clamp(8, 16),
                    color: ink,
                  )
                else if (strength != Strength.none && size >= 34)
                  StrengthBars(
                    strength: strength,
                    color: ink,
                    height: (size * 0.22).clamp(6, 14),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
