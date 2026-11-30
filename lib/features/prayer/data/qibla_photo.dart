import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;

/// The longest side of a room's qibla photo, pixels.
const qiblaPhotoSide = 1280;

/// The photo's JPEG quality (about 150 KB at [qiblaPhotoSide]).
const qiblaPhotoQuality = 70;

/// The photo's lettering (Changa, the app's own).
const qiblaPhotoFont = 'Changa';

/// A room's qibla photo as the reader saw it: the camera's [picture]
/// cropped to the view's 3:4 (as the preview covers it), the view's
/// [overlay] over it (the green arrow toward the qibla and the Kaaba,
/// drawn by the camera view itself), and a band at the bottom: [title]
/// (what to do) over [subtitle] (the room, the place, the date), in
/// [qiblaPhotoFont]. JPEG, [qiblaPhotoSide] pixels high.
Future<Uint8List> composeQiblaPhoto(
  Uint8List picture, {
  required ui.Image overlay,
  required String title,
  required String subtitle,
  TextDirection textDirection = TextDirection.rtl,
}) async {
  const outH = qiblaPhotoSide;
  const outW = qiblaPhotoSide * 3 ~/ 4;
  final buffer = await ui.ImmutableBuffer.fromUint8List(picture);
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  // Decoded no larger than needed to cover the output.
  final scale = math.max(outW / descriptor.width, outH / descriptor.height);
  final codec = await descriptor.instantiateCodec(
    targetWidth: math.min(descriptor.width, (descriptor.width * scale).ceil()),
    targetHeight: math.min(
      descriptor.height,
      (descriptor.height * scale).ceil(),
    ),
  );
  final photo = (await codec.getNextFrame()).image;
  codec.dispose();
  descriptor.dispose();
  buffer.dispose();

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final out = Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble());
  // BoxFit.cover, centred: what the preview showed.
  final src = Size(photo.width.toDouble(), photo.height.toDouble());
  final fit = applyBoxFit(BoxFit.cover, src, out.size);
  final from = Alignment.center.inscribe(fit.source, Offset.zero & src);
  final paint = Paint()..filterQuality = FilterQuality.high;
  canvas.drawImageRect(photo, from, out, paint);
  canvas.drawImageRect(
    overlay,
    Rect.fromLTWH(0, 0, overlay.width.toDouble(), overlay.height.toDouble()),
    out,
    paint,
  );
  // The band: what to do, then where, readable on any picture.
  const white = Color(0xFFFFFFFF);
  final text = TextPainter(
    text: TextSpan(
      children: [
        TextSpan(
          text: '$title\n',
          style: const TextStyle(
            fontFamily: qiblaPhotoFont,
            fontSize: 44,
            fontWeight: FontWeight.w700,
            height: 1.3,
            color: white,
          ),
        ),
        TextSpan(
          text: subtitle,
          style: const TextStyle(
            fontFamily: qiblaPhotoFont,
            fontSize: 28,
            height: 1.4,
            color: Color(0xE6FFFFFF),
          ),
        ),
      ],
    ),
    textDirection: textDirection,
    textAlign: TextAlign.center,
    maxLines: 3,
    ellipsis: '…',
  )..layout(maxWidth: outW - 64);
  final band = text.height + 48;
  canvas.drawRect(
    Rect.fromLTWH(0, outH - band, outW.toDouble(), band),
    Paint()..color = const Color(0xB3000000),
  );
  text.paint(canvas, Offset((outW - text.width) / 2, outH - band + 24));

  final image = await recorder.endRecording().toImage(outW, outH);
  photo.dispose();
  final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return compute(_jpeg, (rgba!.buffer.asUint8List(), outW, outH));
}

Uint8List _jpeg((Uint8List, int, int) raw) {
  final (bytes, w, h) = raw;
  final image = img.Image.fromBytes(
    width: w,
    height: h,
    bytes: bytes.buffer,
    numChannels: 4,
  );
  return img.encodeJpg(image, quality: qiblaPhotoQuality);
}
