import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/prayer/data/m4a_duration.dart';
import 'package:tibyan/features/prayer/domain/prayer_plan.dart';
import 'package:tibyan/features/prayer/domain/prayer_settings.dart';
import 'package:tibyan/features/prayer/domain/salawat_cues.dart';
import 'package:tibyan/features/prayer/services/prayer_native.dart';

/// A tiny MP4: `ftyp`, then `moov` holding a version-0 `mvhd`.
Uint8List fakeM4a({required int scale, required int length}) {
  final mvhd = ByteData(8 + 100);
  mvhd.setUint32(0, 108);
  mvhd.buffer.asUint8List().setAll(4, 'mvhd'.codeUnits);
  mvhd.setUint32(8 + 12, scale);
  mvhd.setUint32(8 + 16, length);
  final moov = ByteData(8)..setUint32(0, 8 + 108);
  moov.buffer.asUint8List().setAll(4, 'moov'.codeUnits);
  final ftyp = ByteData(16)..setUint32(0, 16);
  ftyp.buffer.asUint8List().setAll(4, 'ftypM4A '.codeUnits);
  return Uint8List.fromList([
    ...ftyp.buffer.asUint8List(),
    ...moov.buffer.asUint8List(),
    ...mvhd.buffer.asUint8List(),
  ]);
}

void main() {
  final dhuhr = DateTime.utc(2026, 12, 8, 10, 8);
  PlannedAlert atTime(PrayerKind p, DateTime at, {bool late = false}) =>
      PlannedAlert(
        id: prayerIdBase,
        at: at,
        prayer: p,
        kind: AlertKind.atTime,
        sound: AlertSound.adhan,
        prayerAt: at,
        late: late,
      );

  test('off by default, kept per prayer, read back', () {
    const d = PrayerSettings();
    expect(d.salawatAdhan, SalawatPlacement.off);
    expect(d.salawatFor(PrayerKind.dhuhr), SalawatPlacement.off);
    final s = d.copyWith(
      salawatAdhan: SalawatPlacement.before,
      salawatSkip: {PrayerKind.fajr},
    );
    final back = PrayerSettings.decode(s.encode());
    expect(back.salawatAdhan, SalawatPlacement.before);
    expect(back.salawatFor(PrayerKind.fajr), SalawatPlacement.off);
    expect(back.salawatFor(PrayerKind.dhuhr), SalawatPlacement.before);
    // Not an adhan of its own: never with the salawat.
    expect(back.salawatFor(PrayerKind.shuruq), SalawatPlacement.off);
  });

  test(
    '«before» allows for player startup without moving the adhan, which keeps '
    'its time',
    () {
      const len = Duration(seconds: 28, milliseconds: 500);
      final s = const PrayerSettings().copyWith(
        salawatAdhan: SalawatPlacement.before,
      );
      final cues = planSalawatBefore(
        [atTime(PrayerKind.dhuhr, dhuhr)],
        s,
        len,
        dhuhr.subtract(const Duration(hours: 1)),
      );
      expect(cues, hasLength(1));
      expect(cues.single.start.add(len + salawatStartBuffer), dhuhr);
      expect(cues.single.adhanAt, dhuhr);
      expect(
        salawatAfterAdhan(s, PrayerKind.dhuhr, beforePlayed: true),
        isFalse,
      );
    },
  );

  test('no time left for «before»: no cue, it plays after the adhan', () {
    const len = Duration(seconds: 30);
    final s = const PrayerSettings().copyWith(
      salawatAdhan: SalawatPlacement.before,
    );
    final cues = planSalawatBefore(
      [
        atTime(PrayerKind.dhuhr, dhuhr),
        atTime(PrayerKind.asr, dhuhr, late: true),
      ],
      s,
      len,
      dhuhr.subtract(const Duration(seconds: 10)),
    );
    expect(cues, isEmpty);
    expect(salawatAfterAdhan(s, PrayerKind.dhuhr, beforePlayed: false), isTrue);
  });

  test('«after» and skipped prayers', () {
    final s = const PrayerSettings().copyWith(
      salawatAdhan: SalawatPlacement.after,
      salawatSkip: {PrayerKind.isha},
    );
    expect(
      planSalawatBefore(
        [atTime(PrayerKind.dhuhr, dhuhr)],
        s,
        const Duration(seconds: 30),
        dhuhr.subtract(const Duration(hours: 1)),
      ),
      isEmpty,
    );
    expect(salawatAfterAdhan(s, PrayerKind.dhuhr, beforePlayed: false), isTrue);
    expect(salawatAfterAdhan(s, PrayerKind.isha, beforePlayed: false), isFalse);
  });

  test('the recording length is read from its header', () async {
    final dir = Directory.systemTemp.createTempSync('m4a');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/s.m4a')
      ..writeAsBytesSync(fakeM4a(scale: 44100, length: 44100 * 28 + 22050));
    expect(
      await m4aDuration(f),
      const Duration(seconds: 28, milliseconds: 500),
    );
    expect(await m4aDuration(File('${dir.path}/none.m4a')), isNull);
  });

  test('after the adhan: the dua first by default, else the salawat; '
      'one after the other', () {
    expect(PrayerSettings.decode('{}').salawatFirst, isFalse);
    expect(afterAdhanQueue('adhan', salawat: 's', dua: 'd'), [
      'adhan',
      'd',
      's',
    ]);
    expect(
      afterAdhanQueue('adhan', salawat: 's', dua: 'd', salawatFirst: true),
      ['adhan', 's', 'd'],
    );
    expect(afterAdhanQueue('adhan', salawat: 's'), ['adhan', 's']);
    expect(afterAdhanQueue('adhan', dua: 'd', salawatFirst: true), [
      'adhan',
      'd',
    ]);
    final back = PrayerSettings.decode(
      const PrayerSettings().copyWith(salawatFirst: true).encode(),
    );
    expect(back.salawatFirst, isTrue);
  });

  group('a stopped salawat never holds the adhan', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    test('stopping the salawat leaves the adhan free', () async {
      final n = PrayerNative(nativeForTest: true);
      n.playingQuiet = true;
      await n.stop();
      expect(n.stoppedRecently, isTrue); // another salawat is held
      expect(n.adhanHeld, isFalse); // the adhan plays on time
    });

    test('stopping an adhan still holds a duplicate adhan', () async {
      final n = PrayerNative(nativeForTest: true);
      n.playingQuiet = false;
      await n.stop();
      expect(n.adhanHeld, isTrue);
    });

    test('a salawat is not counted as an adhan playing', () {
      final n = PrayerNative(nativeForTest: true);
      n.playing.value = true;
      n.playingQuiet = true;
      expect(n.adhanPlaying, isFalse);
      n.playingQuiet = false;
      expect(n.adhanPlaying, isTrue);
    });
  });
}
