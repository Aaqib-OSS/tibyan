import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/prayer/domain/qibla_places.dart';

void main() {
  // Saving a place ignored the live fix and waited up to 20 s for GPS indoors.
  test('a live fix within 100 m is used as is when saving a place', () {
    expect(fixPreciseEnough(12), isTrue);
    expect(fixPreciseEnough(100), isTrue);
    expect(fixPreciseEnough(101), isFalse);
    expect(fixPreciseEnough(null), isFalse);
  });
}
