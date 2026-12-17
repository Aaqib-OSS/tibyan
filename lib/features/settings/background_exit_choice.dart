import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/settings_controller.dart';
import '../../l10n/app_localizations.dart';

bool supportsBackgroundExitChoice() =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.macOS);

final backgroundExitChoiceProvider =
    NotifierProvider<BackgroundExitChoiceController, bool?>(
      BackgroundExitChoiceController.new,
    );

class BackgroundExitChoiceController extends Notifier<bool?> {
  static const _key = 'settings.backgroundExitChoice';

  @override
  bool? build() => ref.watch(sharedPreferencesProvider).getBool(_key);

  Future<void> remember(bool keep) async {
    if (await ref.read(sharedPreferencesProvider).setBool(_key, keep)) {
      state = keep;
    }
  }

  Future<void> reset() async {
    if (await ref.read(sharedPreferencesProvider).remove(_key)) {
      state = null;
    }
  }
}

class RememberBackgroundChoice extends StatefulWidget {
  const RememberBackgroundChoice({
    super.key,
    required this.title,
    required this.body,
    required this.otherAction,
  });

  final String title;
  final String body;
  final String otherAction;

  @override
  State<RememberBackgroundChoice> createState() =>
      _RememberBackgroundChoiceState();
}

class _RememberBackgroundChoiceState extends State<RememberBackgroundChoice> {
  bool _remember = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    void answer(bool keep) =>
        Navigator.pop(context, (keep: keep, remember: _remember));

    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.body),
          const SizedBox(height: 12),
          SwitchListTile(
            key: const ValueKey('background-exit-remember'),
            contentPadding: EdgeInsets.zero,
            title: Text(l.backgroundExitRemember),
            value: _remember,
            onChanged: (value) => setState(() => _remember = value),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('background-exit-other'),
          onPressed: () => answer(false),
          child: Text(widget.otherAction),
        ),
        FilledButton(
          key: const ValueKey('background-exit-keep'),
          onPressed: () => answer(true),
          child: Text(l.desktopCloseKeep),
        ),
      ],
    );
  }
}

class ResetBackgroundExitChoiceTile extends ConsumerWidget {
  const ResetBackgroundExitChoiceTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remembered = ref.watch(backgroundExitChoiceProvider);
    return ListTile(
      leading: const Icon(Icons.restart_alt),
      title: Text(AppLocalizations.of(context).backgroundExitReset),
      enabled: remembered != null,
      onTap: remembered == null
          ? null
          : () => ref.read(backgroundExitChoiceProvider.notifier).reset(),
    );
  }
}
