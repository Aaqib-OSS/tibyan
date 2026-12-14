import 'dart:async';

/// Hands the app's language (`ar`, `en`) to the native side, which words
/// the adhan's buttons, the widgets and the tiles in it. Written whenever
/// it is known or changes, on its own: not only with «آية اليوم».
class AppLanguageSync {
  AppLanguageSync(this._write);

  final Future<void> Function(String lang) _write;
  String? _last;

  /// Writes [lang] unless it is the one written last; a failed write is
  /// tried again next time.
  Future<void> set(String lang) async {
    if (lang == _last) return;
    _last = lang;
    try {
      await _write(lang);
    } catch (_) {
      _last = null;
    }
  }
}
