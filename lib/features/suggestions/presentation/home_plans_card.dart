import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/interface_style.dart';
import '../../../l10n/app_localizations.dart';
import '../../mushaf/mushaf_providers.dart' show surahsProvider;
import '../../mushaf/presentation/mushaf_screen.dart' show surahName;
import '../../mushaf/presentation/widgets/illuminated_frame.dart'
    show NumberFormatter;
import '../domain/mushaf_map.dart';
import '../domain/suggestion_routes.dart';
import '../suggestion_providers.dart';
import 'hifz_plan_screen.dart' show hifzPlanProvider;
import 'journey_screen.dart' show surahJourneyProvider;
import 'mushaf_map_screen.dart' show mushafMapProvider;
import 'ramadan_plan_screen.dart' show ramadanAheadProvider;

/// What the home card «الخطة والخريطة والرحلة» shows, each part null
/// while it is worked out or when it cannot be.
class HomePlans {
  const HomePlans({
    this.due,
    this.newVerses,
    this.readShare,
    this.strip = const [],
    this.journeyDone,
    this.journeySteps,
  });

  /// Reviews due today and the new verses of today's plan.
  final int? due;
  final int? newVerses;

  /// The share of the mushaf read (0…1), and 30 parts of it for the strip
  /// (each the share of its cells read or memorized).
  final double? readShare;
  final List<double> strip;

  /// Steps done of the surah's journey, of [journeySteps].
  final int? journeyDone;
  final int? journeySteps;
}

/// The three parts, for the surah being read.
final homePlansProvider = FutureProvider.family<HomePlans, int>((
  ref,
  surah,
) async {
  int? due, fresh, done, steps;
  double? share;
  var strip = const <double>[];
  try {
    final p = await ref.watch(hifzPlanProvider.future);
    due = p.due.length;
    fresh = p.amount;
  } catch (_) {}
  try {
    final m = await ref.watch(mushafMapProvider.future);
    if (m.cells.isNotEmpty) {
      share = m.read / m.cells.length;
      const parts = 30;
      strip = [
        for (var i = 0; i < parts; i++)
          () {
            final from = i * m.cells.length ~/ parts;
            final to = (i + 1) * m.cells.length ~/ parts;
            if (to <= from) return 0.0;
            final part = m.cells.sublist(from, to);
            return part.where((c) => c.state != CellState.unread).length /
                part.length;
          }(),
      ];
    }
  } catch (_) {}
  try {
    final j = await ref.watch(surahJourneyProvider(surah).future);
    done = j.doneCount;
    steps = j.steps.length;
  } catch (_) {}
  return HomePlans(
    due: due,
    newVerses: fresh,
    readShare: share,
    strip: strip,
    journeyDone: done,
    journeySteps: steps,
  );
});

/// «الخطة والخريطة والرحلة»: a home card like «مسيرة الحفظ», with the
/// hifz plan, the mushaf map and the surah's journey, each with its state
/// now; «خطة رمضان» joins them in the two weeks before Ramadan and
/// during it (never after).
class HomePlansCard extends ConsumerWidget {
  const HomePlansCard({
    super.key,
    required this.surah,
    required this.surface,
    this.scale = 1,
  });

  /// The surah being read, for its journey.
  final int surah;

  /// The home card's frame.
  final Widget Function(Widget child) surface;

  /// The home's size factor (larger on wide screens).
  final double scale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(homePlansCardProvider)) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final look = context.look;
    final k = scale;
    final digits = NumberFormatter(Localizations.localeOf(context));
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final plans = ref.watch(homePlansProvider(surah)).value;
    final ramadan = ref.watch(ramadanAheadProvider(false)).value;
    final surahs = ref.watch(surahsProvider).value;
    final name = surahs == null || surah < 1 || surah > surahs.length
        ? digits(surah)
        : surahName(context, surahs[surah - 1]);

    String percent(double v) {
      final n = digits((v * 100).round());
      return arabic ? '$n٪' : '$n%';
    }

    final hifzLine = plans?.due == null
        ? null
        : plans!.due! > 0
        ? l.hcHifzDue(digits(plans.due!))
        : l.hcHifzNew(
            l.ayahCount(plans.newVerses ?? 0, digits(plans.newVerses ?? 0)),
          );
    final mapLine = plans?.readShare == null
        ? null
        : l.hcMapRead(percent(plans!.readShare!));
    final journeyLine = plans?.journeySteps == null
        ? null
        : plans!.journeyDone! >= plans.journeySteps!
        ? l.hcJourneyDone(name)
        : l.hcJourneyStep(
            name,
            digits(plans.journeyDone! + 1),
            digits(plans.journeySteps!),
          );

    Widget entry({
      required Key key,
      required IconData icon,
      required String title,
      required String? line,
      required String route,
      Widget? extra,
    }) => InkWell(
      key: key,
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.push(route),
      child: Semantics(
        button: true,
        label: line == null ? title : '$title. $line',
        excludeSemantics: true,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 8 * k),
          child: Row(
            children: [
              Container(
                width: 36 * k,
                height: 36 * k,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: look.accent.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20 * k, color: look.accent),
              ),
              SizedBox(width: 12 * k),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14 * k,
                        fontWeight: FontWeight.w600,
                        color: look.ink,
                      ),
                    ),
                    if (line != null)
                      Text(
                        line,
                        style: TextStyle(fontSize: 12 * k, color: look.sub),
                      ),
                    ?extra,
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: look.sub),
            ],
          ),
        ),
      ),
    );

    final strip = plans?.strip ?? const <double>[];
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: surface(
        Padding(
          key: const ValueKey('home-plans'),
          padding: EdgeInsets.fromLTRB(16 * k, 14 * k, 16 * k, 8 * k),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l.sgHomeMore,
                  style: TextStyle(
                    fontSize: 16 * k,
                    fontWeight: FontWeight.w600,
                    color: look.ink,
                  ),
                ),
              ),
              SizedBox(height: 4 * k),
              entry(
                key: const ValueKey('home-plans-hifz'),
                icon: Icons.trending_up,
                title: l.hpTitle,
                line: hifzLine,
                route: hifzPlanRoute,
              ),
              Divider(height: 1, color: look.line),
              entry(
                key: const ValueKey('home-plans-map'),
                icon: Icons.grid_view,
                title: l.mapTitle,
                line: mapLine,
                route: mushafMapRoute,
                extra: strip.isEmpty
                    ? null
                    : Padding(
                        padding: EdgeInsets.only(top: 6 * k),
                        child: SizedBox(
                          height: 6 * k,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < strip.length; i++) ...[
                                if (i > 0) const SizedBox(width: 2),
                                Expanded(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: strip[i] == 0
                                          ? look.line
                                          : look.accent.withValues(
                                              alpha: .25 + .75 * strip[i],
                                            ),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
              ),
              Divider(height: 1, color: look.line),
              entry(
                key: const ValueKey('home-plans-journey'),
                icon: Icons.route_outlined,
                title: l.jrTitle(name),
                line: journeyLine,
                route: journeyRoute(surah),
              ),
              if (ramadan != null) ...[
                Divider(height: 1, color: look.line),
                entry(
                  key: const ValueKey('home-ramadan'),
                  icon: Icons.nightlight_outlined,
                  title: l.rmCardTitle,
                  line: ramadan.days == 0
                      ? l.rmDaysLeft(
                          ramadan.readingDays,
                          digits(ramadan.readingDays),
                        )
                      : l.rmBefore(
                          l.sgDaysObl(ramadan.days, digits(ramadan.days)),
                        ),
                  route: ramadanRoute,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
