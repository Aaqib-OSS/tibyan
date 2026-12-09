import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:tibyan/features/prayer/domain/countdown_occasions.dart';

/// Each countdown occasion's mark: outline icons in the Tabler Icons style
/// (MIT; 24 px grid, 1.5 stroke, round caps), kept in
/// `assets/icons/occasions/`.
class OldOccasionIcon extends StatelessWidget {
  const OldOccasionIcon(this.occasion, {super.key, this.size = 16, this.color});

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
        color ?? IconTheme.of(context).color ?? Colors.black,
        BlendMode.srcIn,
      ),
    ),
  );
}
