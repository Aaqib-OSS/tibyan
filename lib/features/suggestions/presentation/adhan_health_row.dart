import 'package:flutter/material.dart';

import '../../prayer/services/prayer_runtime.dart' show prayerNativeProvider;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../suggestion_providers.dart';
import 'adhan_fix.dart';
import 'suggestion_text.dart';

/// At the top of «إعدادات الأذان»: the same problem as the home card
/// (and the battery warning), with its one button. Hidden when all is
/// fine; read again on resume.
class AdhanHealthRow extends ConsumerWidget {
  const AdhanHealthRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(adhanHealthProvider).value?.first;
    if (p == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final t = context.tokens.colors;
    final text = adhanProblemText(l, p);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Material(
        color: t.goldText.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: t.goldText),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      text.title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(text.body),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton(
                    key: const ValueKey('adhan-health-fix'),
                    onPressed: () => fixAdhanProblem(
                      ref.read(prayerNativeProvider),
                      p,
                      download: () => downloadSelectedAdhan(ref),
                    ),
                    child: Text(text.action),
                  ),
                  AdhanGuideButton(problem: p),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
