import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/theme/interface_style.dart';
import '../../core/ui/look_kit.dart';
import '../../core/ui/look_tile.dart';
import '../../l10n/app_localizations.dart';
import 'settings_catalog.dart';
import '../../core/ui/responsive.dart';

export 'settings_widgets.dart'
    show InterfaceStylePicker, LightModePicker, appVersionProvider;

/// The settings: a search over every setting, then eight ornamented
/// tiles (two columns on a phone, four on a wide window), each opening its
/// own section.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final look = context.look;
    final query = _query.text.trim();
    return LookScaffold(
      selected: RailItem.settings,
      body: SafeArea(
        child: Column(
          children: [
            LookTopBar(title: l.settingsTitle),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: ContentWidth.wide,
                  ),
                  // The search stays pinned; only what is under it scrolls.
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: TextField(
                          key: const ValueKey('settings-search'),
                          controller: _query,
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: l.settingsSearchHint,
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: MaterialLocalizations.of(context)
                                        .deleteButtonTooltip,
                                    icon: const Icon(Icons.close),
                                    onPressed: _query.clear,
                                  ),
                            filled: true,
                            fillColor: look.surface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(look.radius),
                              borderSide: BorderSide(color: look.line),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(look.radius),
                              borderSide: BorderSide(color: look.line),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: CustomScrollView(
                          slivers: [
                            if (query.isEmpty) ...[
                              const _DownloadsCard(),
                              const _Grid(),
                            ] else
                              _Results(query: query),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final look = context.look;
    final hits = searchSettings(query);
    if (hits.isEmpty) {
      return SliverPadding(
        padding: const EdgeInsets.all(32),
        sliver: SliverToBoxAdapter(
          child: Semantics(
            liveRegion: true,
            child: Text(
              l.settingsSearchEmpty,
              textAlign: TextAlign.center,
              style: TextStyle(color: look.sub),
            ),
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      sliver: SliverList.list(
        children: [
          for (final (section, e) in hits)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                key: ValueKey('settings-hit.${e.id}'),
                leading: Icon(section.icon, color: look.goldText),
                title: Text(e.title(l)),
                subtitle: Text(
                  section.title(l),
                  style: TextStyle(color: look.sub),
                ),
                trailing: Icon(Icons.chevron_right, color: look.sub),
                onTap: () {
                  FocusScope.of(context).unfocus();
                  if (e.link case final link?) {
                    context.push(link);
                  } else {
                    context.go('${section.location}?focus=${e.id}');
                  }
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Grid extends ConsumerWidget {
  const _Grid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final elderly = ref.watch(settingsProvider.select((s) => s.elderlyMode));
    final wide = isWide(context);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: wide ? 4 : 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          // The texts grow with the reader's text size; the emblem does not.
          mainAxisExtent:
              (elderly ? 198 : 160) +
              MediaQuery.textScalerOf(context).scale(96) -
              96,
        ),
        delegate: SliverChildListDelegate([
          for (final s in SettingsSection.values)
            _Tile(section: s, elderly: elderly),
        ]),
      ),
    );
  }
}

/// A large tile: the section's emblem in the style's medallion, a corner
/// ornament, its name and what it holds.
class _Tile extends StatelessWidget {
  const _Tile({required this.section, required this.elderly});

  final SettingsSection section;
  final bool elderly;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return LookTile(
      inkKey: ValueKey('settings-tile.${section.name}'),
      icon: section.icon,
      title: section.title(l),
      hint: section.hint(l),
      hintLines: elderly ? 1 : 2,
      large: elderly,
      onTap: () => context.go(section.location),
    );
  }
}

/// «مركز التحميلات» first, across the whole width: a shortcut only (the
/// same entry stays in «التخزين والنسخ الاحتياطي»).
class _DownloadsCard extends StatelessWidget {
  const _DownloadsCard();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final look = context.look;
    final radius = BorderRadius.circular(look.radius);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      sliver: SliverToBoxAdapter(
        child: Material(
          color: look.surface,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: look.line),
          ),
          child: InkWell(
            key: const ValueKey('settings-downloads-card'),
            borderRadius: radius,
            onTap: () => context.push('/downloads'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: look.accent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.download_for_offline_outlined,
                      color: look.onControl,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.downloadsOpen,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l.downloadsOpenHint,
                          style: TextStyle(color: look.sub, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: look.sub),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
