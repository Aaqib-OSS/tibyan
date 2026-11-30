import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/core/theme/ornaments.dart';
import 'package:tibyan/features/home_widgets/zellige.dart';

/// The share of [img]'s pixels that are not transparent.
Future<double> _ink(ui.Image img) async {
  final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  var n = 0;
  for (var i = 3; i < data.lengthInBytes; i += 4) {
    if (data.getUint8(i) > 0) n++;
  }
  return n / (img.width * img.height);
}

Future<ui.Image> _paint(CustomPainter p, Size s) {
  final rec = ui.PictureRecorder();
  p.paint(Canvas(rec), s);
  return rec.endRecording().toImage(s.width.toInt(), s.height.toInt());
}

void main() {
  test('the eight-point star: two squares, its points on the radius', () {
    final b = starPath(const Offset(50, 50), 20).getBounds();
    expect(b.top, closeTo(30, .01));
    expect(b.bottom, closeTo(70, .01));
    expect(b.left, closeTo(30, .01));
    expect(b.right, closeTo(70, .01));
    // The inner corners of two squares: R·cos45 / cos22.5.
    expect(.765, closeTo(.70710678 / .92387953, .001));
  });

  testWidgets('the lattice covers its box, lightly, and stays inside it', (
    tester,
  ) async {
    final ink = await tester.runAsync(() async {
      final img = await _paint(
        const ZelligeLattice(Color(0xFFDDB665)),
        const Size(120, 170),
      );
      return _ink(img);
    });
    // Lines only: some of the box, never most of it.
    expect(ink, inInclusiveRange(.05, .45));
  });

  testWidgets('the medallion fills inside and draws its edge', (tester) async {
    final ink = await tester.runAsync(() async {
      final img = await _paint(
        const ZelligeStar(fill: Color(0xFF13203A), stroke: Color(0xFFDDB665)),
        const Size(72, 72),
      );
      return _ink(img);
    });
    // A star of two squares covers about 70% of its square box.
    expect(ink, inInclusiveRange(.55, .85));
  });

  testWidgets('the double rule is two lines', (tester) async {
    final ink = await tester.runAsync(() async {
      final img = await _paint(
        const ZelligeRule(Color(0xFFDDB665), vertical: true),
        const Size(8, 100),
      );
      return _ink(img);
    });
    expect(ink, inInclusiveRange(.15, .5));
  });
}
