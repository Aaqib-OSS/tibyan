import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One page's saved zoom: the scale and the pan as fractions of the
/// viewport (so it fits any window size).
@immutable
class MushafZoom {
  const MushafZoom(this.scale, this.dx, this.dy);

  final double scale;
  final double dx;
  final double dy;
}

/// Remembers every page's zoom and pan on the device, so reopening the
/// mushaf — or the app — returns to the very same place on the page.
class MushafZoomMemory {
  MushafZoomMemory(this._prefs);

  static const _key = 'mushaf.zoom.v1';
  final SharedPreferences _prefs;
  Timer? _saveTimer;

  Map<String, MushafZoom>? _cache;

  static String _k(String edition, int page) => '$edition:$page';

  Map<String, MushafZoom> _read() {
    final cached = _cache;
    if (cached != null) return cached;
    final out = <String, MushafZoom>{};
    try {
      final raw = _prefs.getString(_key);
      final j = raw == null ? null : jsonDecode(raw);
      if (j is Map) {
        for (final e in j.entries) {
          final v = e.value;
          if (v is Map && v['s'] is num && v['x'] is num && v['y'] is num) {
            final s = (v['s'] as num).toDouble();
            if (s > 1.001) {
              out['${e.key}'] = MushafZoom(
                s,
                (v['x'] as num).toDouble(),
                (v['y'] as num).toDouble(),
              );
            }
          }
        }
      }
    } catch (_) {}
    return _cache = out;
  }

  /// The saved zoom of [page] in [edition], or null when it is at 1×.
  MushafZoom? of(String edition, int page) => _read()[_k(edition, page)];

  /// Saves [page]'s zoom (or forgets it, back at 1×). The pan is the
  /// offset as fractions of the viewport. Written to the device after a
  /// short pause, while a gesture may still be running.
  void save(String edition, int page, double scale, Offset normalized) {
    final map = _read();
    final key = _k(edition, page);
    if (scale <= 1.001) {
      if (map.remove(key) == null) return;
    } else {
      map[key] = MushafZoom(scale, normalized.dx, normalized.dy);
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), flush);
  }

  /// Writes what is kept now to the device (leaving the app, closing the
  /// screen).
  void flush() {
    _saveTimer?.cancel();
    _saveTimer = null;
    final map = _read();
    final j = {
      for (final e in map.entries)
        e.key: {'s': e.value.scale, 'x': e.value.dx, 'y': e.value.dy},
    };
    unawaited(_prefs.setString(_key, jsonEncode(j)));
  }

  void dispose() => flush();
}
