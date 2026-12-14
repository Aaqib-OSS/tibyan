import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/db/user_database.dart' show QiblaSpotRow;
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../mushaf/presentation/widgets/illuminated_frame.dart'
    show NumberFormatter;
import '../data/qibla_places_repository.dart';
import '../domain/qibla_places.dart';
import 'prayer_times_screen.dart' show prayerTimesLocation;

/// Whether «أماكني» is offered: everywhere but Windows and Linux (no
/// compass to save a place from, no cloud to bring places in).
final qiblaPlacesSupportedProvider = Provider<bool>(
  (ref) => !kIsWeb && !(Platform.isWindows || Platform.isLinux),
);

/// The qibla screen.
const qiblaLocation = '$prayerTimesLocation/qibla';

/// «أماكني», opened from the qibla screen only.
const qiblaPlacesLocation = '$qiblaLocation/places';

/// The qibla screen with its camera open to take [spot]'s photo.
String qiblaCaptureLocation(String spot) =>
    Uri(path: qiblaLocation, queryParameters: {'capture': spot}).toString();

String placeKindLabel(AppLocalizations l, QiblaPlaceKind k) => switch (k) {
  QiblaPlaceKind.home => l.qiblaKindHome,
  QiblaPlaceKind.work => l.qiblaKindWork,
  QiblaPlaceKind.mosque => l.qiblaKindMosque,
  QiblaPlaceKind.family => l.qiblaKindFamily,
  QiblaPlaceKind.study => l.qiblaKindStudy,
  QiblaPlaceKind.travel => l.qiblaKindTravel,
  QiblaPlaceKind.other => l.qiblaKindOther,
};

IconData placeKindIcon(QiblaPlaceKind k) => switch (k) {
  QiblaPlaceKind.home => Icons.home_outlined,
  QiblaPlaceKind.work => Icons.work_outline,
  QiblaPlaceKind.mosque => Icons.mosque_outlined,
  QiblaPlaceKind.family => Icons.family_restroom,
  QiblaPlaceKind.study => Icons.school_outlined,
  QiblaPlaceKind.travel => Icons.luggage_outlined,
  QiblaPlaceKind.other => Icons.place_outlined,
};

String roomKindLabel(AppLocalizations l, QiblaRoomKind k) => switch (k) {
  QiblaRoomKind.living => l.qiblaRoomLiving,
  QiblaRoomKind.kids => l.qiblaRoomKids,
  QiblaRoomKind.bedroom => l.qiblaRoomBedroom,
  QiblaRoomKind.hall => l.qiblaRoomHall,
  QiblaRoomKind.office => l.qiblaRoomOffice,
  QiblaRoomKind.other => l.qiblaRoomOther,
};

IconData roomKindIcon(QiblaRoomKind k) => switch (k) {
  QiblaRoomKind.living => Icons.weekend_outlined,
  QiblaRoomKind.kids => Icons.child_care,
  QiblaRoomKind.bedroom => Icons.bed_outlined,
  QiblaRoomKind.hall => Icons.chair_outlined,
  QiblaRoomKind.office => Icons.desk,
  QiblaRoomKind.other => Icons.meeting_room_outlined,
};

QiblaRoomKind roomKindOf(QiblaSpotRow s) =>
    byName(QiblaRoomKind.values, s.kind, QiblaRoomKind.other);

/// «أماكني» in the qibla screen: the way into the saved places, with how
/// many there are (or what they are for, before the first).
class QiblaPlacesCard extends ConsumerWidget {
  const QiblaPlacesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens.colors;
    final digits = NumberFormatter(Locale(l.localeName));
    final count = ref.watch(qiblaPlacesProvider).value?.length ?? 0;
    return Card(
      key: const ValueKey('qibla-places-card'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(qiblaPlacesLocation),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: t.goldText.withValues(alpha: .14),
                child: Icon(Icons.bookmarks_outlined, color: t.goldText),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.qiblaPlacesTitle,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      count == 0
                          ? l.qiblaPlacesEmpty
                          : l.qiblaPlacesCount(count, digits(count)),
                      style: TextStyle(color: t.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

/// «احفظ هذا الاتجاه؟»: offered once the reader faces the qibla in a place
/// not saved yet. The kind is chosen here; «احفظ» saves the place (and
/// then asks for the room), «ليس الآن» puts it off.
class QiblaSaveCard extends StatefulWidget {
  const QiblaSaveCard({
    super.key,
    required this.onSave,
    required this.onNotNow,
  });

  final ValueChanged<QiblaPlaceKind> onSave;
  final VoidCallback onNotNow;

  @override
  State<QiblaSaveCard> createState() => _QiblaSaveCardState();
}

class _QiblaSaveCardState extends State<QiblaSaveCard> {
  var _kind = QiblaPlaceKind.home;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens.colors;
    return Card(
      key: const ValueKey('qibla-save-card'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.qiblaSaveAsk,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              l.qiblaSaveBody,
              style: TextStyle(color: t.muted, height: 1.5),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final k in QiblaPlaceKind.values)
                  ChoiceChip(
                    key: ValueKey('qibla-save-kind-${k.name}'),
                    avatar: Icon(placeKindIcon(k), size: 18),
                    label: Text(placeKindLabel(l, k)),
                    selected: k == _kind,
                    onSelected: (_) => setState(() => _kind = k),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: const ValueKey('qibla-not-now'),
                  onPressed: widget.onNotNow,
                  child: Text(l.qiblaNotNow),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const ValueKey('qibla-save'),
                  onPressed: () => widget.onSave(_kind),
                  child: Text(l.qiblaSave),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// «أنت في: المنزل»: the saved place the reader is at, with its rooms.
class QiblaHereStrip extends StatelessWidget {
  const QiblaHereStrip({super.key, required this.place, required this.onRoom});

  final QiblaPlace place;
  final ValueChanged<String> onRoom;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens.colors;
    return Container(
      key: const ValueKey('qibla-here'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: t.goldText.withValues(alpha: .08),
        border: Border.all(color: t.goldText.withValues(alpha: .35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(placeKindIcon(place.kind), color: t.goldText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.qiblaHere(place.row.name),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (place.spots.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final s in place.spots)
                  ActionChip(
                    key: ValueKey('qibla-here-room-${s.uuid}'),
                    avatar: Icon(roomKindIcon(roomKindOf(s)), size: 18),
                    label: Text(s.name),
                    onPressed: () => onRoom(s.uuid),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
