import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/interface_style.dart';
import '../../../core/ui/look_kit.dart';
import '../../../core/ui/responsive.dart';
import '../../../l10n/app_localizations.dart';
import '../../hifz/hifz_providers.dart' show verseStrengthsProvider;
import '../../mushaf/mushaf_providers.dart';
import '../../mushaf/presentation/mushaf_screen.dart' show surahName;
import '../../mushaf/presentation/widgets/illuminated_frame.dart'
    show NumberFormatter;
import '../data/signals_reader.dart';
import '../domain/journey.dart';
import '../domain/signals.dart';
import '../suggestion_providers.dart';

final surahJourneyProvider = FutureProvider.family<SurahJourney, int>((
  ref,
  surah,
) async {
  ref.watch(suggestionsRefreshProvider);
  final reader = await ref.watch(signalsReaderProvider.future);
  final verses = reader.verses;
  final ayahs = verses.ayahs[surah] ?? 0;
  final first = verses.idOf(surah, 1);
  final last = first + ayahs - 1;
  final sessions = await reader.sessionsSince(DateTime(2000));
  final read = <int>{};
  final inSurah = <Set<int>>[];
  for (final s in sessions) {
    final v = SignalsReader.versesRead([s])
        .where((v) => v >= first && v <= last)
        .toSet();
    if (v.isEmpty) continue;
    inSurah.add(v);
    read.addAll(v);
  }
  // A reading counts once it reaches the surah's last verse in one session.
  final touched = wholeReadings(inSurah, first, last);
  final features = await ref.watch(suggestionStoreProvider).features();
  final strengths = await ref.watch(verseStrengthsProvider.future);
  final recs = await reader.recitations();
  return buildJourney(
    surah: surah,
    ayahs: ayahs,
    readSessions: touched,
    readShare: ayahs == 0 ? 0 : read.length / ayahs,
    listened: features[FeatureId.listenSurah(surah)]?.uses ?? 0,
    tafsirOpened: features[FeatureId.tafsirSurah(surah)]?.uses ?? 0,
    notes: await reader.notesOn(surah),
    memorized: strengths.keys.where((k) => k.startsWith('$surah:')).length,
    recited: recs
        .where((r) => r.fromVerse <= last && r.toVerse >= first)
        .length,
  );
});

/// «رحلة السورة»: read → listen → tafsir → tadabbur → memorize → tasmee,
/// each step found by itself; «تابع» opens the next.
class JourneyScreen extends ConsumerStatefulWidget {
  const JourneyScreen({super.key, required this.surah});

  final int surah;

  @override
  ConsumerState<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends ConsumerState<JourneyScreen> {
  late int _surah = widget.surah.clamp(1, 114);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final surahs = ref.watch(surahsProvider).value;
    final name = surahs == null
        ? '$_surah'
        : surahName(context, surahs[_surah - 1]);
    final journey = ref.watch(surahJourneyProvider(_surah)).value;
    return LookScaffold(
      maxWidth: ContentWidth.text,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LookTopBar(
              title: l.jrTitle(name),
              actions: [
                if (surahs != null)
                  PopupMenuButton<int>(
                    tooltip: l.jrPick,
                    icon: const Icon(Icons.list),
                    onSelected: (s) => setState(() => _surah = s),
                    itemBuilder: (_) => [
                      for (final s in surahs)
                        PopupMenuItem(
                          value: s.id,
                          child: Text(surahName(context, s)),
                        ),
                    ],
                  ),
              ],
            ),
            Expanded(
              child: journey == null
                  ? const Center(child: CircularProgressIndicator())
                  : JourneyView(journey: journey),
            ),
          ],
        ),
      ),
    );
  }
}

String stepLabel(AppLocalizations l, JourneyStep s) => switch (s) {
  JourneyStep.read => l.jrRead,
  JourneyStep.listen => l.jrListen,
  JourneyStep.tafsir => l.jrTafsir,
  JourneyStep.tadabbur => l.jrTadabbur,
  JourneyStep.memorize => l.jrMemorize,
  JourneyStep.tasmee => l.jrTasmee,
};

class JourneyView extends StatelessWidget {
  const JourneyView({super.key, required this.journey});

  final SurahJourney journey;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final look = context.look;
    final digits = NumberFormatter(Localizations.localeOf(context));
    final next = journey.next;
    String note(JourneyStepState s) => switch (s.step) {
      JourneyStep.read when s.count > 0 => l.sgTimes(s.count, digits(s.count)),
      JourneyStep.listen when s.count > 0 => l.sgTimes(
        s.count,
        digits(s.count),
      ),
      JourneyStep.tafsir when s.count > 0 => l.sgTimes(
        s.count,
        digits(s.count),
      ),
      JourneyStep.tadabbur when s.count > 0 => l.sgNotes(
        s.count,
        digits(s.count),
      ),
      JourneyStep.tadabbur => l.jrNoteHint,
      JourneyStep.memorize => l.ayahCount(
        journey.ayahs,
        '${digits(s.count)}/${digits(journey.ayahs)}',
      ),
      JourneyStep.tasmee when s.count > 0 => l.sgSessions(
        s.count,
        digits(s.count),
      ),
      _ => '',
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: look.surface,
            borderRadius: BorderRadius.circular(look.radius),
            border: Border.all(color: look.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, s) in journey.steps.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: look.row,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: s.step == next
                          ? BorderSide(color: look.accent, width: 1.5)
                          : BorderSide.none,
                    ),
                    child: InkWell(
                      key: ValueKey('journey-${s.step.name}'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => context.push(journey.routeOf(s.step)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            _StepMark(done: s.done, number: i + 1),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                stepLabel(l, s.step),
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: look.ink,
                                ),
                              ),
                            ),
                            Text(
                              note(s),
                              style: TextStyle(fontSize: 12, color: look.sub),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              if (next != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton(
                    key: const ValueKey('journey-continue'),
                    onPressed: () => context.push(journey.routeOf(next)),
                    child: Text(l.jrContinue(stepLabel(l, next))),
                  ),
                )
              else
                Text(l.jrDone, style: TextStyle(color: look.accent)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(l.jrHint, style: TextStyle(fontSize: 12, color: look.sub)),
      ],
    );
  }
}

class _StepMark extends StatelessWidget {
  const _StepMark({required this.done, required this.number});

  final bool done;
  final int number;

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    final digits = NumberFormatter(Localizations.localeOf(context));
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? look.accent : null,
        border: Border.all(color: done ? look.accent : look.sub),
      ),
      child: done
          ? Icon(Icons.check, size: 16, color: look.onControl)
          : Text(
              digits(number),
              style: TextStyle(fontSize: 12, color: look.sub),
            ),
    );
  }
}
