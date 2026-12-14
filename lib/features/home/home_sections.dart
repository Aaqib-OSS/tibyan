import 'package:flutter/material.dart';

import '../../core/theme/interface_style.dart';
import '../../core/ui/look_tile.dart';

/// A section of the home: its icon, name, a short note and where it goes.
typedef HomeSection = ({
  IconData icon,
  String label,
  // A live line under the label (today's portion, verses due); null when
  // there is nothing to say, rather than a filler «افتح».
  String? note,
  VoidCallback onTap,
});

/// Wide windows: the sections as a mosaic beside the reading column, as
/// tall as it ([height]; until it is measured, rows of [_minRow]). The
/// first section is the large card (two rows, two columns), the second the
/// wide one beside it; the others are small cards, four a row.
class HomeBento extends StatelessWidget {
  const HomeBento({
    super.key,
    required this.sections,
    required this.height,
    required this.firstHint,
    required this.secondHint,
  });

  final List<HomeSection> sections;
  final double? height;
  final String firstHint;
  final String secondHint;

  static const _gap = 12.0;

  /// Before the column beside it is measured: rows of this height.
  static const _minRow = 128.0;

  /// The mosaic fills exactly the room it is given, so both columns end on
  /// the same line; this is only the floor that keeps the cards legible at
  /// a large text size (the small card's emblem and two lines need it).
  static const _floorRow = 116.0;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final rowHeight = height == null
        ? _minRow * scale
        : ((height! - 3 * _gap) / 4).clamp(_floorRow * scale, 400.0);
    final s = sections;
    final rest = s.sublist(2);
    Widget small(HomeSection x) => Expanded(child: _BentoSmall(x));
    Widget rowOf(Iterable<HomeSection> xs) => Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, x) in xs.indexed) ...[
            if (i > 0) const SizedBox(width: _gap),
            small(x),
          ],
        ],
      ),
    );
    return SizedBox(
      height: rowHeight * 4 + _gap * 3,
      child: Column(
        children: [
          SizedBox(
            height: rowHeight * 2 + _gap,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _BentoBig(s[0], firstHint)),
                const SizedBox(width: _gap),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(child: _BentoWide(s[1], secondHint)),
                      const SizedBox(height: _gap),
                      rowOf(rest.take(2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: _gap),
          rowOf(rest.skip(2).take(4)),
          const SizedBox(height: _gap),
          rowOf(rest.skip(6).take(4)),
        ],
      ),
    );
  }
}

class _BentoBig extends StatelessWidget {
  const _BentoBig(this.s, this.hint);

  final HomeSection s;
  final String hint;

  @override
  Widget build(BuildContext context) => LookCard(
    label: s.label,
    hint: hint,
    onTap: s.onTap,
    ornament: 240,
    inset: true,
    child: Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LookEmblem(s.icon, size: 68),
          const Spacer(),
          Text(
            s.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: lookCardName(context, size: 32, ruqaa: 40),
          ),
          const SizedBox(height: 4),
          Text(
            hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 15, color: context.look.sub),
          ),
        ],
      ),
    ),
  );
}

class _BentoWide extends StatelessWidget {
  const _BentoWide(this.s, this.hint);

  final HomeSection s;
  final String hint;

  @override
  Widget build(BuildContext context) => LookCard(
    label: s.label,
    hint: hint,
    onTap: s.onTap,
    inset: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          LookEmblem(s.icon, size: 52),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: lookCardName(context, size: 22, ruqaa: 27),
                ),
                const SizedBox(height: 2),
                Text(
                  hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, color: context.look.sub),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _BentoSmall extends StatelessWidget {
  const _BentoSmall(this.s);

  final HomeSection s;

  @override
  Widget build(BuildContext context) => LookCard(
    label: s.label,
    hint: s.note,
    onTap: s.onTap,
    inset: true,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          LookEmblem(s.icon, size: 42),
          Text(
            s.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: lookCardName(
              context,
              size: 17,
              ruqaa: 20,
              weight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Phones and narrow windows: the sections as medallions, three a row
/// (two on the narrowest, or at a large text size), the emblem in its halo
/// and the name under it.
class HomeMedallions extends StatelessWidget {
  const HomeMedallions({super.key, required this.sections});

  final List<HomeSection> sections;

  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return LayoutBuilder(
      builder: (context, box) {
        final minTile = 100.0 * scale;
        final n = ((box.maxWidth + _gap) / (minTile + _gap)).floor().clamp(
          2,
          3,
        );
        return Column(
          children: [
            for (var i = 0; i < sections.length; i += n) ...[
              if (i > 0) const SizedBox(height: _gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + n; j++) ...[
                      if (j > i) const SizedBox(width: _gap),
                      Expanded(
                        child: j < sections.length
                            ? _Medallion(sections[j])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _Medallion extends StatelessWidget {
  const _Medallion(this.s);

  final HomeSection s;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 124),
    child: LookCard(
      label: s.label,
      hint: s.note,
      onTap: s.onTap,
      inset: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            LookHalo(size: 66, child: LookEmblem(s.icon, size: 42)),
            const SizedBox(height: 8),
            Text(
              s.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: lookCardName(
                context,
                size: 14.5,
                ruqaa: 17,
                weight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
