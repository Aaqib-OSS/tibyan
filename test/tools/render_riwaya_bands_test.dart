import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/mushaf/data/compiled_svg.dart';
import 'package:tibyan/features/mushaf/presentation/widgets/mushaf_page.dart';

/// Not a test: draws SVG pages the way the reader does in spread-out lines
/// ([pageLineClips], one clipped band per line), each line moved down by
/// `line * $BANDS_SPREAD` page units, in black on white, at
/// `$BANDS_SCALE` pixels per unit. tools/compare_riwaya_bands.py writes
/// the input (`$BANDS_IN/NNN.svg` and `geometry.json`) and compares the
/// output (`$BANDS_OUT/NNN_s<spread>.png`) with rsvg-convert.
/// Runs only with RENDER_RIWAYA_BANDS=1.
void main() {
  final run = Platform.environment['RENDER_RIWAYA_BANDS'] == '1';
  final env = Platform.environment;

  testWidgets(
    'render riwaya bands',
    (tester) async {
      final inDir = Directory(env['BANDS_IN']!);
      final out = Directory(env['BANDS_OUT']!)..createSync(recursive: true);
      final spreads = env['BANDS_SPREAD']!.split(',').map(double.parse);
      final scale = double.parse(env['BANDS_SCALE'] ?? '3');
      final geometry = jsonDecode(
        File('${inDir.path}/geometry.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      await tester.runAsync(() async {
        for (final e in geometry.entries) {
          final g = e.value as Map<String, dynamic>;
          final svg = File('${inDir.path}/${e.key}.svg').readAsStringSync();
          final info = await compiledSvgPicture(svg, name: e.key);
          final vb = (g['viewBox'] as List).cast<num>();
          final viewBox = Rect.fromLTWH(
            vb[0].toDouble(),
            vb[1].toDouble(),
            vb[2].toDouble(),
            vb[3].toDouble(),
          );
          final overflow = <int, List<Path>>{};
          for (final o in g['overflow'] as List) {
            overflow
                .putIfAbsent(o[0] as int, () => [])
                .add(parseOutline(o[1] as String));
          }
          final grid = (g['grid'] as List).cast<num>();
          final clips = pageLineClips(
            viewBox,
            [for (final c in g['cuts'] as List) (c as num).toDouble()],
            overflow,
            firstLine: grid[0].toDouble(),
            pitch: grid[1].toDouble(),
          );
          for (final spread in spreads) {
            final w = (viewBox.width * scale).round();
            final h = ((viewBox.height + 14 * spread) * scale).round();
            final rec = ui.PictureRecorder();
            final c = Canvas(rec);
            c.drawRect(
              Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
              Paint()..color = Colors.white,
            );
            c.saveLayer(
              null,
              Paint()
                ..colorFilter = const ColorFilter.mode(
                  Colors.black,
                  BlendMode.srcIn,
                ),
            );
            for (var j = 0; j < 15; j++) {
              c.save();
              c.scale(scale);
              c.translate(-viewBox.left, -viewBox.top + j * spread);
              c.clipPath(clips[j]);
              // As the reader draws it: the picture starts at the viewBox
              // corner.
              c.translate(viewBox.left, viewBox.top);
              c.drawPicture(info.picture);
              c.restore();
            }
            c.restore();
            final img = await rec.endRecording().toImage(w, h);
            final png = await img.toByteData(format: ui.ImageByteFormat.png);
            File('${out.path}/${e.key}_s${spread.toStringAsFixed(0)}.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          }
          info.picture.dispose();
        }
      });
    },
    skip: !run,
    timeout: const Timeout(Duration(minutes: 30)),
  );
}
