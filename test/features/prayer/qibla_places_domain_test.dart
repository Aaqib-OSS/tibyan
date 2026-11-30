import 'package:flutter_test/flutter_test.dart';
import 'package:tibyan/features/prayer/domain/qibla_places.dart';

typedef P = ({String n, double? lat, double? lon});

void main() {
  test('distance: a degree of latitude is about 111 km', () {
    expect(distanceMeters(30, 31, 31, 31), closeTo(111195, 200));
    expect(distanceMeters(30, 31, 30, 31), 0);
  });

  test('rounding keeps 3 decimals', () {
    expect(roundCoord(30.04449), 30.044);
    expect(roundCoord(-0.0006), -0.001);
  });

  test('the nearest place within the radius; places without a fix skipped', () {
    const places = <P>[
      (n: 'home', lat: 30.044, lon: 31.236),
      (n: 'work', lat: 30.050, lon: 31.240),
      (n: 'nofix', lat: null, lon: null),
    ];
    final near = nearestPlace<P>(
      places,
      30.0445,
      31.2365,
      latOf: (p) => p.lat,
      lonOf: (p) => p.lon,
    );
    expect(near!.place.n, 'home');
    expect(near.meters, lessThan(150));
    expect(
      nearestPlace<P>(
        places,
        30.2,
        31.5,
        latOf: (p) => p.lat,
        lonOf: (p) => p.lon,
      ),
      isNull,
    );
  });

  test('the radius follows a coarse fix, from 150 m to 3 km', () {
    expect(recognitionRadius(null), 150);
    expect(recognitionRadius(20), 150);
    expect(recognitionRadius(900), 900);
    expect(recognitionRadius(9000), 3000);
  });

  test('unknown names fall back', () {
    expect(
      byName(QiblaPlaceKind.values, 'mosque', QiblaPlaceKind.other),
      QiblaPlaceKind.mosque,
    );
    expect(
      byName(QiblaRoomKind.values, 'garage', QiblaRoomKind.other),
      QiblaRoomKind.other,
    );
  });
}
