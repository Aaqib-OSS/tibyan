import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/flags/feature_flags.dart';
import '../../core/theme/app_theme.dart';
import '../../core/ui/look_kit.dart';
import '../../core/ui/responsive.dart';
import '../../l10n/app_localizations.dart';
import '../mushaf/data/mushaf_repository.dart';
import '../mushaf/mushaf_providers.dart';

/// «دعاء ختم القرآن» under the adhkar.
const khatmDuaLocation = '/adhkar/khatm-dua';

/// The khatm dua exactly as Ahmed transcribed it from page 605 of his
/// printed mushaf (assets/khatm_dua/SOURCE.md, approved 13 Dec 2026).
/// The app never writes or edits a word of it: [before] and [after] are
/// the file's paragraphs verbatim; the ayah between them (al-Baqarah 201)
/// is drawn from the app's own Quran text.
@immutable
class KhatmDua {
  const KhatmDua({
    required this.before,
    required this.ayahSurah,
    required this.ayahNumber,
    this.fromWord = 1,
    required this.after,
  });

  final List<String> before;
  final int ayahSurah;
  final int ayahNumber;

  /// The dua quotes the verse from this word (1-based): «رَبَّنَآ», the
  /// fourth word of al-Baqarah 201. The words are the app's own, unchanged.
  final int fromWord;
  final List<String> after;

  factory KhatmDua.fromJson(Map<String, dynamic> j) {
    final ayah = j['ayah'] as Map<String, dynamic>;
    return KhatmDua(
      before: [for (final p in j['before'] as List) p as String],
      ayahSurah: (ayah['surah'] as num).toInt(),
      ayahNumber: (ayah['ayah'] as num).toInt(),
      fromWord: (ayah['fromWord'] as num?)?.toInt() ?? 1,
      after: [for (final p in j['after'] as List) p as String],
    );
  }

  static Future<KhatmDua> load() async => KhatmDua.fromJson(
    jsonDecode(await rootBundle.loadString('assets/khatm_dua/ar.json'))
        as Map<String, dynamic>,
  );
}

final khatmDuaProvider = FutureProvider<KhatmDua>((ref) => KhatmDua.load());

/// The ayah of the dua, from content.db (the KFGQPC text, without its
/// number glyph).
final khatmDuaAyahProvider = FutureProvider<String>((ref) async {
  final dua = await ref.watch(khatmDuaProvider.future);
  final row = await ref
      .watch(mushafRepositoryProvider)
      .ayah(dua.ayahSurah, dua.ayahNumber);
  return row.displayBody.split(' ').sublist(dua.fromWord - 1).join(' ');
});

/// The dua's text, title and source line: shared by the screen in the
/// adhkar, the page after the mushaf's last page, and nothing else. The
/// dua stays Arabic (right to left) in every interface language.
class KhatmDuaBody extends ConsumerWidget {
  const KhatmDuaBody({super.key, this.padding = const EdgeInsets.all(20)});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens.colors;
    final dua = ref.watch(khatmDuaProvider);
    final ayah = ref.watch(khatmDuaAyahProvider).value;
    // A play button waits for the reciter's permission (Injaz Digital).
    final audio = ref.watch(featureFlagsProvider).isOn(Feature.khatmDuaAudio);
    const style = TextStyle(fontSize: 20, height: 1.9);
    return dua.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (d) => ListView(
        key: const ValueKey('khatm-dua-body'),
        padding: padding,
        children: [
          Text(
            l.khatmDuaTitle,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: t.goldText),
          ),
          if (audio)
            Center(
              child: IconButton(
                key: const ValueKey('khatm-dua-play'),
                tooltip: l.khatmDuaTitle,
                onPressed: null,
                icon: const Icon(Icons.play_arrow),
              ),
            ),
          const SizedBox(height: 16),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final p in d.before) ...[
                  Text(p, style: style, textAlign: TextAlign.justify),
                  const SizedBox(height: 14),
                ],
                if (ayah != null) ...[
                  Text(
                    '﴿$ayah﴾',
                    key: const ValueKey('khatm-dua-ayah'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'UthmanicHafs',
                      fontSize: 22,
                      height: 2,
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                for (final p in d.after) ...[
                  Text(p, style: style, textAlign: TextAlign.justify),
                  const SizedBox(height: 14),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l.khatmDuaSource,
            key: const ValueKey('khatm-dua-source'),
            textAlign: TextAlign.center,
            style: TextStyle(color: t.muted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// «دعاء ختم القرآن» in the adhkar.
class KhatmDuaScreen extends StatelessWidget {
  const KhatmDuaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return LookScaffold(
      maxWidth: ContentWidth.text,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LookTopBar(title: l.khatmDuaTitle),
            const Expanded(child: KhatmDuaBody()),
          ],
        ),
      ),
    );
  }
}

/// The congratulation sheet when the reader finishes al-Nas or a khatma
/// reaches 100%: [title] and [body] are the app's own interface lines,
/// with a way to the dua.
Future<void> showKhatmCongrats(
  BuildContext context, {
  required String title,
  String? body,
}) {
  final l = AppLocalizations.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        key: const ValueKey('khatm-congrats'),
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.auto_awesome_outlined, size: 36),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(sheet).textTheme.titleLarge,
            ),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const ValueKey('khatm-congrats-dua'),
              onPressed: () {
                Navigator.of(sheet).pop();
                context.push(khatmDuaLocation);
              },
              icon: const Icon(Icons.menu_book_outlined),
              label: Text(l.khatmDuaTitle),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The page after the mushaf's last page, in every edition: swiped to
/// past al-Nas. It takes the reading theme's paper and ink (day, night
/// and the looks).
class KhatmDuaPage extends StatelessWidget {
  const KhatmDuaPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens.colors;
    return ColoredBox(
      key: const ValueKey('khatm-dua-page'),
      color: t.paper,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: t.ink),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: const KhatmDuaBody(
                padding: EdgeInsets.fromLTRB(24, 32, 24, 32),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
