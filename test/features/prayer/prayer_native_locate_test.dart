import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/prayer/services/prayer_native.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.tibyan/prayer');
  final calls = <MethodCall>[];
  Object? reply;

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return reply;
        });
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  test('asks as before by default; reads the accuracy', () async {
    reply = {'lat': 30.0444, 'lon': 31.2357, 'accuracy': 12.5};
    final fix = await PrayerNative(nativeForTest: true).locate();
    expect(calls.single.method, 'locate');
    expect(calls.single.arguments, {'ask': true, 'precise': false});
    expect(fix!.lat, 30.0444);
    expect(fix.accuracy, 12.5);
  });

  test('a prompt-free precise fix, without an accuracy', () async {
    reply = {'lat': 1, 'lon': 2};
    final fix = await PrayerNative(nativeForTest: true)
        .locate(ask: false, precise: true);
    expect(calls.single.arguments, {'ask': false, 'precise': true});
    expect(fix!.accuracy, isNull);
    reply = null;
    expect(await PrayerNative(nativeForTest: true).locate(ask: false), isNull);
  });
}
