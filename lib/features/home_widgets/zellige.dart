// «الزليج»: the home screen widgets' ornament (approved 30 Nov 2026): a
// lattice of eight-point stars, a star medallion and a double rule, drawn
// in the look's own colours.
import 'package:flutter/material.dart';

import '../../core/theme/ornaments.dart' show starPath;

/// The lattice's tile: it repeats every this many units, both ways.
const zelligeCell = 40.0;

/// The radius of the lattice's stars.
const zelligeStar = zelligeCell * 13 / 40;

/// One line of a double rule: across at [at] (or down, [vertical]),
/// [width] thick, in [color].
typedef ZelligeLine = ({double at, double width, Color color, bool vertical});

/// A box of lattice in a widget's picture, on [ground] in [line], with the
/// [rules] along it, for Android to carry on past the picture's edges
/// (WidgetLooks.kt `tiles`).
class ZelligeTile {
  const ZelligeTile(this.box, this.ground, this.line, {this.rules = const []});

  final Rect box;
  final Color ground, line;
  final List<ZelligeLine> rules;

  Map<String, Object> toJson(Size s) => {
    'r': [
      box.left / s.width,
      box.top / s.height,
      box.width / s.width,
      box.height / s.height,
    ],
    'bg': _hex(ground),
    'line': _hex(line),
    'rules': [
      for (final l in rules)
        {
          'v': l.vertical,
          'at': l.vertical ? l.at / s.width : l.at / s.height,
          'w': l.width / s.height,
          'c': _hex(l.color),
        },
    ],
  };
}

String _hex(Color c) =>
    '#${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

/// The lattice: eight-point stars (two squares) at the corners and the
/// centre of each [cell]-wide tile, their points almost touching.
class ZelligeLattice extends CustomPainter {
  const ZelligeLattice(this.color, {this.cell = zelligeCell, this.stroke = 1});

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
    final r = cell * zelligeStar / zelligeCell;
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

  /// The two lines of a rule painted from [at] (its box's left, or top):
  /// where they fall in the picture, for [ZelligeTile].
  static List<ZelligeLine> linesAt(
    double at,
    Color color, {
    bool vertical = false,
    double gap = 4,
  }) => [
    (at: at + .5, width: 1, color: color, vertical: vertical),
    (
      at: at + .5 + gap,
      width: .7,
      color: color.withValues(alpha: color.a * .45),
      vertical: vertical,
    ),
  ];

  @override
  bool shouldRepaint(ZelligeRule o) =>
      o.color != color || o.vertical != vertical || o.gap != gap;
}
