// «الزليج»: the home screen widgets' ornament (approved 30 Nov 2026): a
// lattice of eight-point stars, a star medallion and a double rule, drawn
// in the look's own colours.
import 'package:flutter/material.dart';

import '../../core/theme/ornaments.dart' show starPath;

/// The lattice: eight-point stars (two squares) at the corners and the
/// centre of each [cell]-wide tile, their points almost touching.
class ZelligeLattice extends CustomPainter {
  const ZelligeLattice(this.color, {this.cell = 40, this.stroke = 1});

  final Color color;
  final double cell, stroke;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final r = cell * 13 / 40;
    for (var y = 0.0; y <= size.height + cell; y += cell) {
      for (var x = 0.0; x <= size.width + cell; x += cell) {
        canvas.drawPath(starPath(Offset(x, y), r), p);
        canvas.drawPath(starPath(Offset(x + cell / 2, y + cell / 2), r), p);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ZelligeLattice o) =>
      o.color != color || o.cell != cell || o.stroke != stroke;
}

/// The medallion: an eight-point star filling its box, [fill] inside and
/// [stroke] around it.
class ZelligeStar extends CustomPainter {
  const ZelligeStar({
    required this.fill,
    required this.stroke,
    this.width = 1.3,
  });

  final Color fill, stroke;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final star = starPath(
      size.center(Offset.zero),
      size.shortestSide / 2 - width / 2,
    );
    canvas.drawPath(star, Paint()..color = fill);
    canvas.drawPath(
      star,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeJoin = StrokeJoin.miter,
    );
  }

  @override
  bool shouldRepaint(ZelligeStar o) =>
      o.fill != fill || o.stroke != stroke || o.width != width;
}

/// The double rule between a Zellige panel and the rest: a line on the
/// panel's edge, and a fainter one [gap] inside the widget's face.
class ZelligeRule extends CustomPainter {
  const ZelligeRule(this.color, {this.vertical = false, this.gap = 4});

  final Color color;
  final bool vertical;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    void line(double at, double width, double alpha) => canvas.drawLine(
      vertical ? Offset(at, 0) : Offset(0, at),
      vertical ? Offset(at, size.height) : Offset(size.width, at),
      Paint()
        ..color = color.withValues(alpha: color.a * alpha)
        ..strokeWidth = width,
    );
    line(.5, 1, 1);
    line(.5 + gap, .7, .45);
  }

  @override
  bool shouldRepaint(ZelligeRule o) =>
      o.color != color || o.vertical != vertical || o.gap != gap;
}
