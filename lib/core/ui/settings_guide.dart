import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../../features/mushaf/presentation/widgets/illuminated_frame.dart'
    show NumberFormatter;

/// What a row of a drawn settings screen ends with.
enum GuideControl { chevron, toggle, radio, none }

/// One row of a drawn system screen.
class GuideRow {
  const GuideRow(
    this.label, {
    this.control = GuideControl.chevron,
    this.on = false,
  });

  final String label;
  final GuideControl control;

  /// A toggle switched on, a radio chosen (as the reader should leave it).
  final bool on;
}

/// One step: a simplified system screen titled [screen], its [rows] with
/// [highlight] marked as the one to tap, and one sentence.
class GuideStep {
  const GuideStep({
    required this.screen,
    required this.rows,
    required this.highlight,
    required this.text,
  });

  final String screen;
  final List<GuideRow> rows;
  final int highlight;
  final String text;
}

/// A «كيف؟» guide: the steps, the link the card's own button opens, and
/// the check run again when the reader returns from the settings.
class SettingsGuide {
  const SettingsGuide({required this.steps, required this.open, this.isFixed});

  final List<GuideStep> steps;
  final Future<void> Function() open;

  /// True once the setting is right; null when the app cannot tell.
  final Future<bool> Function()? isFixed;
}

/// The «كيف؟» button beside a card's settings button.
class SettingsGuideButton extends StatelessWidget {
  const SettingsGuideButton({super.key, required this.guide});

  /// Built on tap (the OEM is read then).
  final Future<SettingsGuide> Function(BuildContext context) guide;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return TextButton.icon(
      key: const ValueKey('settings-guide-how'),
      onPressed: () async {
        final g = await guide(context);
        if (context.mounted) await showSettingsGuide(context, g);
      },
      icon: const Icon(Icons.help_outline, size: 18),
      label: Text(l.guideHow),
    );
  }
}

/// Shows [guide] as a bottom sheet; it closes itself with «تمّ» when the
/// setting is found fixed on return from the settings.
Future<void> showSettingsGuide(BuildContext context, SettingsGuide guide) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => SettingsGuideSheet(guide: guide),
    );

class SettingsGuideSheet extends StatefulWidget {
  const SettingsGuideSheet({super.key, required this.guide});

  final SettingsGuide guide;

  @override
  State<SettingsGuideSheet> createState() => _SettingsGuideSheetState();
}

class _SettingsGuideSheetState extends State<SettingsGuideSheet> {
  late final AppLifecycleListener _life;
  bool _away = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onResume: _check);
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final fixed = widget.guide.isFixed;
    if (!_away || fixed == null) return;
    _away = false;
    if (!await fixed() || !mounted) return;
    setState(() => _done = true);
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens.colors;
    final digits = NumberFormatter(Localizations.localeOf(context));
    final steps = widget.guide.steps;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      maxChildSize: .95,
      builder: (context, scroll) => Column(
        key: const ValueKey('settings-guide-sheet'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.guideSheetTitle,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: t.ink,
                    ),
                  ),
                ),
                if (_done)
                  Row(
                    key: const ValueKey('settings-guide-done'),
                    children: [
                      Icon(Icons.check_circle, color: t.control),
                      const SizedBox(width: 4),
                      Text(
                        l.guideDone,
                        style: TextStyle(
                          color: t.control,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              itemCount: steps.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) =>
                  _StepCard(number: digits(i + 1), step: steps[i]),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l.guideComeBack,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: t.muted),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    key: const ValueKey('settings-guide-open'),
                    onPressed: () async {
                      _away = true;
                      await widget.guide.open();
                    },
                    child: Text(l.guideOpen),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({required this.number, required this.step});

  final String number;
  final GuideStep step;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens.colors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.paper,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: t.accent,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  number,
                  semanticsLabel: l.guideStepLabel(number),
                  style: TextStyle(
                    color: t.accentFg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  step.text,
                  style: TextStyle(color: t.ink, fontSize: 14.5, height: 1.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ExcludeSemantics(child: _PhoneMock(step: step)),
        ],
      ),
    );
  }
}

/// A simplified phone settings screen, drawn (never a screenshot): neutral
/// system colours, the item to tap ringed in the app's accent.
class _PhoneMock extends StatelessWidget {
  const _PhoneMock({required this.step});

  final GuideStep step;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.tokens.colors.accent;
    final surface = dark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7);
    final row = dark ? const Color(0xFF2C2C2E) : Colors.white;
    final ink = dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E);
    final sub = dark ? const Color(0xFF8E8E93) : const Color(0xFF6C6C70);
    final on = dark ? const Color(0xFF8AB4F8) : const Color(0xFF1A73E8);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: sub.withValues(alpha: .5), width: 3),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: sub.withValues(alpha: .5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                child: Row(
                  children: [
                    Icon(Icons.arrow_back, size: 16, color: ink),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        step.screen,
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              for (final (i, r) in step.rows.indexed)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: row,
                    borderRadius: BorderRadius.circular(10),
                    border: i == step.highlight
                        ? Border.all(color: accent, width: 2.5)
                        : null,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          r.label,
                          style: TextStyle(
                            color: i == step.highlight ? ink : sub,
                            fontSize: 13,
                            fontWeight: i == step.highlight
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      switch (r.control) {
                        GuideControl.chevron => Icon(
                          // Mirrors itself in right-to-left text.
                          Icons.chevron_right,
                          size: 18,
                          color: sub,
                        ),
                        GuideControl.toggle => _MiniSwitch(
                          on: r.on,
                          color: on,
                          off: sub,
                        ),
                        GuideControl.radio => Icon(
                          r.on
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          size: 18,
                          color: r.on ? on : sub,
                        ),
                        GuideControl.none => const SizedBox.shrink(),
                      },
                      if (i == step.highlight) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.touch_app, size: 18, color: accent),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniSwitch extends StatelessWidget {
  const _MiniSwitch({required this.on, required this.color, required this.off});

  final bool on;
  final Color color;
  final Color off;

  @override
  Widget build(BuildContext context) => Container(
    width: 30,
    height: 18,
    padding: const EdgeInsets.all(2),
    alignment: on
        ? AlignmentDirectional.centerEnd
        : AlignmentDirectional.centerStart,
    decoration: BoxDecoration(
      color: on ? color : off.withValues(alpha: .4),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Container(
      width: 14,
      height: 14,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
    ),
  );
}
