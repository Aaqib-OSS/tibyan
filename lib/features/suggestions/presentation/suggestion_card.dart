import 'dart:async';

import '../../prayer/services/prayer_runtime.dart' show prayerNativeProvider;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/db/content_database.dart' show SurahRow;
import '../../../core/theme/interface_style.dart';
import '../../../core/ui/look_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../mushaf/mushaf_providers.dart' show surahsProvider;
import '../domain/signals.dart' show AdhanProblem;
import '../domain/suggestion.dart';
import 'adhan_fix.dart';
import '../suggestion_providers.dart';
import 'suggestion_text.dart';
import '../../../core/ui/app_toast.dart';

/// Home's «الاقتراحات» card, under «متابعة القراءة»: the best suggestion,
/// with dots to the next two. Nothing when the card is off or nothing is
/// due. [surface] draws the home card's own frame for the current look.
class SuggestionCarousel extends ConsumerWidget {
  const SuggestionCarousel({super.key, required this.surface});

  final Widget Function(Widget child) surface;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(suggestionsProvider).value ?? const [];
    // With the card off, «الأذان» still shows: it cannot be switched off.
    final list = ref.watch(suggestionsCardProvider)
        ? all
        : [
            for (final s in all)
              if (s.kind == SuggestionKind.adhanHealth) s,
          ];
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: SuggestionPager(
        suggestions: list.take(3).toList(),
        surface: surface,
      ),
    );
  }
}

/// Up to three suggestions, one at a time, with dots.
class SuggestionPager extends ConsumerStatefulWidget {
  const SuggestionPager({
    super.key,
    required this.suggestions,
    required this.surface,
  });

  final List<Suggestion> suggestions;
  final Widget Function(Widget child) surface;

  @override
  ConsumerState<SuggestionPager> createState() => _SuggestionPagerState();
}

class _SuggestionPagerState extends ConsumerState<SuggestionPager> {
  int _at = 0;
  final _marked = <String>{};

  /// How far the card follows the finger, in logical pixels.
  double _drag = 0;

  /// The side the new card slides in from: +1 from the right, -1 from
  /// the left (screen sides, whatever the text direction).
  int _from = 1;

  /// A drag past this (or a fling) turns to the next or previous card.
  static const _turnAt = 56.0;

  void _go(int step, int from) {
    final n = widget.suggestions.length;
    setState(() {
      _from = from;
      _drag = 0;
      _at = (_at + step + n) % n;
    });
  }

  void _dragEnd(DragEndDetails d, bool rtl) {
    final v = d.primaryVelocity ?? 0;
    final dx = _drag;
    if (dx.abs() < _turnAt && v.abs() < 300) {
      setState(() => _drag = 0);
      return;
    }
    // Leftward (negative) is «next» in LTR; in RTL, rightward is.
    final leftward = (dx.abs() >= _turnAt ? dx : v) < 0;
    final next = leftward != rtl;
    // The new card comes in from the side opposite the swipe.
    _go(next ? 1 : -1, leftward ? 1 : -1);
  }

  void _mark() {
    if (_at >= widget.suggestions.length) return;
    final s = widget.suggestions[_at];
    if (!_marked.add(s.key)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(suggestionStoreProvider).shown(s).catchError((_) {}));
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.suggestions;
    if (_at >= list.length) _at = 0;
    _mark();
    final look = context.look;
    final surahs = ref.watch(surahsProvider).value;
    final card = SuggestionCardBody(
      key: ValueKey(list[_at].key),
      suggestion: list[_at],
      surahs: surahs,
    );
    return Column(
      children: [
        widget.surface(
          Builder(
            builder: (context) {
              final rtl = Directionality.of(context) == TextDirection.rtl;
              final w = MediaQuery.sizeOf(context).width;
              final from = _from.toDouble();
              final slideKey = ValueKey('slide:${list[_at].key}');
              return GestureDetector(
                // The card follows the finger; past a short distance or a
                // fling it turns to the next or previous suggestion.
                behavior: HitTestBehavior.translucent,
                onHorizontalDragUpdate: list.length < 2
                    ? null
                    : (d) => setState(
                        () => _drag = (_drag + d.delta.dx).clamp(-w, w),
                      ),
                onHorizontalDragCancel: () => setState(() => _drag = 0),
                onHorizontalDragEnd: list.length < 2
                    ? null
                    : (d) => _dragEnd(d, rtl),
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, a) {
                      final incoming = child.key == slideKey;
                      final dir = incoming ? from : -from;
                      return SlideTransition(
                        position: Tween(
                          begin: Offset(dir, 0),
                          end: Offset.zero,
                        ).animate(a),
                        child: FadeTransition(opacity: a, child: child),
                      );
                    },
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topCenter,
                      children: [...previous, ?current],
                    ),
                    child: Transform.translate(
                      key: slideKey,
                      offset: Offset(_drag, 0),
                      child: Opacity(
                        opacity: (1 - _drag.abs() / (w * 1.2)).clamp(.3, 1),
                        child: card,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (list.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < list.length; i++)
                  Semantics(
                    button: true,
                    selected: i == _at,
                    label: '${i + 1}/${list.length}',
                    child: GestureDetector(
                      onTap: () => i == _at
                          ? null
                          : _go(
                              i - _at,
                              (i > _at) !=
                                      (Directionality.of(context) ==
                                          TextDirection.rtl)
                                  ? 1
                                  : -1,
                            ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: i == _at ? 18 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: i == _at
                                ? look.accent
                                : look.sub.withValues(alpha: .35),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Opens a suggestion's place: always pushed over the current screen, so
/// back returns to it.
Future<void> openSuggestion(
  BuildContext context,
  WidgetRef ref,
  Suggestion s, {
  String? route,
}) async {
  if (s.kind == SuggestionKind.adhanHealth) {
    // A system page; the check runs again when the app resumes.
    await fixAdhanProblem(
      ref.read(prayerNativeProvider),
      AdhanProblem.values.byName(s.args['problem']! as String),
      download: () => downloadSelectedAdhan(ref),
    );
    return;
  }
  final store = ref.read(suggestionStoreProvider);
  unawaited(store.acted(s).catchError((_) {}));
  ref.read(suggestionsRefreshProvider.notifier).bump();
  await context.push(route ?? s.route);
}

/// One suggestion: its kind, title, words and buttons, and «لماذا؟».
class SuggestionCardBody extends ConsumerWidget {
  const SuggestionCardBody({
    super.key,
    required this.suggestion,
    required this.surahs,
  });

  final Suggestion suggestion;
  final List<SurahRow>? surahs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final look = context.look;
    final t = suggestionText(context, suggestion, surahs);
    final s = suggestion;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(t.icon, size: 18, color: look.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  t.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: look.accent,
                  ),
                ),
              ),
              _WhyChip(onTap: () => showWhySheet(context, ref, s, t)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            t.title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: look.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(t.body, style: TextStyle(fontSize: 13, color: look.sub)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const ValueKey('suggestion-action'),
                style: FilledButton.styleFrom(
                  backgroundColor: look.accent,
                  foregroundColor: look.onControl,
                ),
                onPressed: () => openSuggestion(context, ref, s),
                child: Text(t.action),
              ),
              if (s.kind == SuggestionKind.adhanHealth)
                AdhanGuideButton(
                  problem: AdhanProblem.values.byName(
                    s.args['problem']! as String,
                  ),
                ),
              if (t.secondary != null && s.secondaryRoute != null)
                OutlinedButton(
                  onPressed: () =>
                      openSuggestion(context, ref, s, route: s.secondaryRoute),
                  child: Text(t.secondary!),
                ),
              if (s.kind != SuggestionKind.adhanHealth)
                OutlinedButton(
                  key: const ValueKey('suggestion-later'),
                  style: OutlinedButton.styleFrom(foregroundColor: look.ink),
                  onPressed: () async {
                    await ref.read(suggestionStoreProvider).snooze(s);
                    ref.read(suggestionsRefreshProvider.notifier).bump();
                  },
                  child: Text(l.sgLater),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WhyChip extends StatelessWidget {
  const _WhyChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    return Semantics(
      button: true,
      child: InkWell(
        key: const ValueKey('suggestion-why'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          constraints: const BoxConstraints(minHeight: 28),
          decoration: BoxDecoration(
            border: Border.all(color: look.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            AppLocalizations.of(context).sgWhy,
            style: TextStyle(fontSize: 12, color: look.sub),
          ),
        ),
      ),
    );
  }
}

/// «لماذا؟»: the signals behind the suggestion, in plain words, and a
/// button that turns its kind off.
Future<void> showWhySheet(
  BuildContext context,
  WidgetRef ref,
  Suggestion s,
  SuggestionText t,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (sheet) => LookTheme(
    child: WhySheet(suggestion: s, text: t),
  ),
);

class WhySheet extends ConsumerWidget {
  const WhySheet({super.key, required this.suggestion, required this.text});

  final Suggestion suggestion;
  final SuggestionText text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final look = context.look;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l.sgWhyTitle,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: look.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(text.label, style: TextStyle(color: look.accent)),
          const SizedBox(height: 12),
          for (final r in text.reasons)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Icon(Icons.circle, size: 6, color: look.sub),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(r, style: TextStyle(color: look.ink)),
                  ),
                ],
              ),
            ),
          if (suggestion.kind != SuggestionKind.adhanHealth) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const ValueKey('suggestion-kind-off'),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  final done = l.sgKindOffDone;
                  await ref
                      .read(suggestionStoreProvider)
                      .setKindEnabled(suggestion.kind, false);
                  ref.read(suggestionsRefreshProvider.notifier).bump();
                  if (context.mounted) Navigator.of(context).pop();
                  messenger?.showSnackBar(appToast(content: Text(done)));
                },
                child: Text(l.sgKindOff),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
