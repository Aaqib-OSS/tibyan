import 'dart:math' as math;

import 'qibla.dart' show earthRadiusKm;

/// «أماكني»: what a saved place is.
enum QiblaPlaceKind { home, work, mosque, family, study, travel, other }

/// What a room of a place is.
enum QiblaRoomKind { living, kids, bedroom, hall, office, other }

/// «ليس الآن» keeps the suggestion away from a spot this long.
const qiblaSnoozeDays = 30;

/// The longest written mark («القبلة ناحية الشباك»).
const qiblaMarkMax = 80;

/// The value of [values] named [name], or [fallback] (a name from a newer
/// version).
T byName<T extends Enum>(List<T> values, String name, T fallback) =>
    values.where((v) => v.name == name).firstOrNull ?? fallback;

double _rad(double d) => d * math.pi / 180;

/// The great-circle distance in metres (haversine).
double distanceMeters(double lat1, double lon1, double lat2, double lon2) {
  final dp = _rad(lat2 - lat1), dl = _rad(lon2 - lon1);
  final a =
      math.pow(math.sin(dp / 2), 2) +
      math.cos(_rad(lat1)) *
          math.cos(_rad(lat2)) *
          math.pow(math.sin(dl / 2), 2);
  return 2 * earthRadiusKm * 1000 * math.asin(math.sqrt(a));
}

/// About 100 m: what is kept of a location.
double roundCoord(double v) => (v * 1000).round() / 1000;

/// A fix good enough to save a place with no new reading: within 100 m,
/// finer than the place is kept at ([roundCoord]).
bool fixPreciseEnough(double? accuracy) => accuracy != null && accuracy <= 100;

/// How far a saved place still counts as «here» for a fix of [accuracy]
/// metres: 150 m, or the fix's own error when larger (an approximate
/// location), at most 3 km.
double recognitionRadius(double? accuracy) =>
    math.max(150.0, accuracy ?? 0).clamp(150.0, 3000.0);

/// The nearest of [places] to ([lat], [lon]) within [radius] metres;
/// places without a location are skipped.
({T place, double meters})? nearestPlace<T>(
  Iterable<T> places,
  double lat,
  double lon, {
  required double? Function(T) latOf,
  required double? Function(T) lonOf,
  double radius = 150,
}) {
  ({T place, double meters})? best;
  for (final p in places) {
    final a = latOf(p), b = lonOf(p);
    if (a == null || b == null) continue;
    final d = distanceMeters(lat, lon, a, b);
    if (d <= radius && (best == null || d < best.meters)) {
      best = (place: p, meters: d);
    }
  }
  return best;
}
