import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tibyan/features/prayer/data/qibla_photo.dart';

void main() {
  testWidgets('the photo: 3:4, 1280 high, the overlay on it, the band', (
    tester,
  ) async {
    final out = await tester.runAsync(() async {
      // A landscape camera picture, green.
      final camera = img.Image(width: 2000, height: 1500);
      img.fill(camera, color: img.ColorRgb8(20, 160, 60));
      final picture = img.encodeJpg(camera);
      // The view's overlay: a red bar across its middle, 300×400.
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(
        const Rect.fromLTWH(0, 180, 300, 40),
        Paint()..color = const Color(0xFFFF0000),
      );
      final overlay = await recorder.endRecording().toImage(300, 400);
      return composeQiblaPhoto(
        picture,
        overlay: overlay,
        title: 'القبلة في اتجاه السهم',
        subtitle: 'غرفة المعيشة · المنزل · ٣٠ نوفمبر ٢٠٢٦',
      );
    });
    final jpeg = img.decodeJpg(out!)!;
    expect(jpeg.width, 960);
    expect(jpeg.height, qiblaPhotoSide);
    expect(out.length, lessThan(400 * 1024));
    // The camera's green where nothing is drawn.
    final top = jpeg.getPixel(480, 100);
    expect(top.g, greaterThan(120));
    expect(top.r, lessThan(60));
    // The overlay's red, scaled up to the middle.
    final mid = jpeg.getPixel(480, 640);
    expect(mid.r, greaterThan(200));
    expect(mid.g, lessThan(60));
    // The band at the bottom darkens the picture.
    final band = jpeg.getPixel(20, qiblaPhotoSide - 5);
    expect(band.g, lessThan(80));
  });
}
