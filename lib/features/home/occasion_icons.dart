import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/interface_style.dart';

import '../prayer/domain/countdown_occasions.dart';

/// Each countdown occasion's mark: solid glyphs after Tabler Icons' filled
/// style (MIT), in the look's accent colour (light and dark), kept in
/// `assets/icons/occasions/`.
class OccasionIcon extends StatelessWidget {
  const OccasionIcon(this.occasion, {super.key, this.size = 16, this.color});

  final CountdownOccasion occasion;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SvgPicture.asset(
      'assets/icons/occasions/${occasion.name}.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(
        color ?? context.look.accent,
        BlendMode.srcIn,
      ),
    ),
  );
}
