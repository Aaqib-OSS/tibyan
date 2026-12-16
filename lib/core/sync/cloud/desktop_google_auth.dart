import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import 'cloud_store.dart';
import 'google_drive_store.dart';

/// The OAuth client for desktop (Windows / Linux), of Google's «Desktop app»
/// type, given at build time (`--dart-define-from-file=…`, see
/// `docs/SYNC.md`). Google's installed-app clients are not confidential, but
/// the values stay out of the repository like the other Google settings.
const googleDesktopClientId = String.fromEnvironment(
  'TIBYAN_GOOGLE_DESKTOP_CLIENT_ID',
);
const googleDesktopClientSecret = String.fromEnvironment(
  'TIBYAN_GOOGLE_DESKTOP_CLIENT_SECRET',
);

/// Google sign-in on desktop, where `google_sign_in` has no plugin.
///
/// The OAuth 2.0 authorization code flow with PKCE through the loopback
/// redirect (RFC 8252): the browser is opened on Google's consent page, the
/// redirect comes back to a local port on `127.0.0.1`, and the code is
/// exchanged for an access token and a refresh token. The tokens are kept in
/// [SharedPreferences]; the access token is refreshed silently when it
/// expires.
class DesktopGoogleAuth {
  DesktopGoogleAuth({
    required this._prefs,
    String? clientId,
    String? clientSecret,
    http.Client? client,
    Future<bool> Function(Uri url)? launch,
    Future<void> Function()? bringToFront,
    this._timeout = const Duration(minutes: 3),
  }) : _clientId = clientId ?? googleDesktopClientId,
       _clientSecret = clientSecret ?? googleDesktopClientSecret,
       _client = client ?? http.Client(),
       // ignore: prefer_initializing_formals
       _launch = launch,
       // ignore: prefer_initializing_formals
       _bringToFront = bringToFront;

  static const _authEndpoint = 'https://accounts.google.com/o/oauth2/v2/auth';
  static const _tokenEndpoint = 'https://oauth2.googleapis.com/token';
  static const _revokeEndpoint = 'https://oauth2.googleapis.com/revoke';
  static const _scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const _callbackPath = '/';

  static const _accessKey = 'sync.gdrive.accessToken';
  static const _refreshKey = 'sync.gdrive.refreshToken';
  static const _expiresKey = 'sync.gdrive.expiresAt';

  static const _successHtml = r'''<!doctype html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>تبيان — تم تسجيل الدخول</title>
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 32 32'%3E%3Ccircle cx='16' cy='16' r='16' fill='%230F6660'/%3E%3C/svg%3E">
<style>
  :root { color-scheme: light dark; }
  * { box-sizing: border-box; }
  html, body { height: 100%; margin: 0; }
  body {
    display: grid; place-items: center; padding: 24px;
    font-family: system-ui, -apple-system, "Segoe UI", Roboto,
      "Noto Naskh Arabic", "Amiri", serif;
    background: #f7f5f0;
    background-image: radial-gradient(60% 50% at 50% 0%, #e8f1ef 0%, #f7f5f0 70%);
    color: #16241f;
  }
  .card {
    width: min(400px, 100%);
    background: #fff; border: 1px solid #e8e3d8; border-radius: 22px;
    padding: 40px 28px 32px; text-align: center;
    box-shadow: 0 20px 60px rgba(18, 60, 54, .10);
  }
  .mark {
    width: 66px; height: 66px; border-radius: 50%; margin: 0 auto 20px;
    display: grid; place-items: center;
    background: #0F6660; box-shadow: 0 8px 22px rgba(15, 102, 96, .28);
    animation: pop .5s cubic-bezier(.2, .9, .3, 1.4) both;
  }
  .mark svg { width: 32px; height: 32px; }
  .mark path {
    fill: none; stroke: #fff; stroke-width: 3; stroke-linecap: round;
    stroke-linejoin: round;
    stroke-dasharray: 26; stroke-dashoffset: 26;
    animation: draw .45s .25s ease-out forwards;
  }
  h1 { font-size: 21px; font-weight: 700; margin: 0 0 10px; letter-spacing: -.2px; }
  p { margin: 0; font-size: 15px; line-height: 1.75; color: #4c5c57; }
  .en { margin-top: 6px; font-size: 13px; color: #7b8a85; }
  #hint {
    margin-top: 22px; font-size: 12.5px; color: #8a9893;
    opacity: 0; transition: opacity .4s ease;
  }
  @keyframes pop { from { transform: scale(.6); opacity: 0 } to { transform: scale(1); opacity: 1 } }
  @keyframes draw { to { stroke-dashoffset: 0 } }
  @media (prefers-color-scheme: dark) {
    body { background: #101917; background-image: radial-gradient(60% 50% at 50% 0%, #16302b 0%, #101917 70%); color: #e9f0ee; }
    .card { background: #16211f; border-color: #24332f; box-shadow: 0 20px 60px rgba(0, 0, 0, .35); }
    p { color: #a9bab5; }
    .en { color: #7f908b; }
    #hint { color: #6f817c; }
  }
  @media (prefers-reduced-motion: reduce) {
    .mark, .mark path { animation: none; }
    .mark path { stroke-dashoffset: 0; }
  }
</style>
</head>
<body>
  <main class="card">
    <div class="mark" aria-hidden="true">
      <svg viewBox="0 0 32 32"><path d="M9 16.5l4.5 4.5L23 11"/></svg>
    </div>
    <h1>تم تسجيل الدخول</h1>
    <p>حساب Google متصل بتبيان. نرجعك للتطبيق الآن.</p>
    <p class="en">Signed in. Bringing Tibyan back to the front.</p>
    <p id="hint">إن ظلت هذه النافذة مفتوحة فيمكنك إغلاقها — تبيان جاهز.</p>
  </main>
  <script>
    (function () {
      function closeTab() {
        try { window.open('', '_self', ''); } catch (e) {}
        try { window.close(); } catch (e) {}
        setTimeout(function () {
          if (!window.closed) {
            var hint = document.getElementById('hint');
            if (hint) hint.style.opacity = '1';
          }
        }, 600);
      }
      window.addEventListener('load', function () { setTimeout(closeTab, 350); });
    })();
  </script>
</body>
</html>''';

  static const _failureHtml = r'''<!doctype html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>تبيان — لم يكتمل تسجيل الدخول</title>
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 32 32'%3E%3Ccircle cx='16' cy='16' r='16' fill='%230F6660'/%3E%3C/svg%3E">
<style>
  :root { color-scheme: light dark; }
  * { box-sizing: border-box; }
  html, body { height: 100%; margin: 0; }
  body {
    display: grid; place-items: center; padding: 24px;
    font-family: system-ui, -apple-system, "Segoe UI", Roboto,
      "Noto Naskh Arabic", "Amiri", serif;
    background: #f7f5f0;
    background-image: radial-gradient(60% 50% at 50% 0%, #f4ece4 0%, #f7f5f0 70%);
    color: #241d16;
  }
  .card {
    width: min(400px, 100%);
    background: #fff; border: 1px solid #e8e3d8; border-radius: 22px;
    padding: 40px 28px 32px; text-align: center;
    box-shadow: 0 20px 60px rgba(60, 40, 18, .10);
  }
  .mark {
    width: 66px; height: 66px; border-radius: 50%; margin: 0 auto 20px;
    display: grid; place-items: center;
    background: #b3541e; box-shadow: 0 8px 22px rgba(179, 84, 30, .25);
    font-size: 30px; font-weight: 600; color: #fff; line-height: 1;
  }
  h1 { font-size: 21px; font-weight: 700; margin: 0 0 10px; letter-spacing: -.2px; }
  p { margin: 0; font-size: 15px; line-height: 1.75; color: #574c42; }
  .en { margin-top: 6px; font-size: 13px; color: #8a7d72; }
  #hint { margin-top: 22px; font-size: 12.5px; color: #9a8d82; opacity: 0; transition: opacity .4s ease; }
  @media (prefers-color-scheme: dark) {
    body { background: #191411; background-image: radial-gradient(60% 50% at 50% 0%, #2e2118 0%, #191411 70%); color: #f0e9e2; }
    .card { background: #211a15; border-color: #332821; box-shadow: 0 20px 60px rgba(0, 0, 0, .35); }
    p { color: #b9aaa0; }
    .en { color: #93867c; }
    #hint { color: #83766c; }
  }
</style>
</head>
<body>
  <main class="card">
    <div class="mark" aria-hidden="true">!</div>
    <h1>لم يكتمل تسجيل الدخول</h1>
    <p>ارجع إلى تبيان وحاول مرة أخرى من «المزامنة».</p>
    <p class="en">Sign-in did not finish. Go back to Tibyan and try again.</p>
    <p id="hint">يمكنك إغلاق هذه النافذة.</p>
  </main>
  <script>
    setTimeout(function () {
      var hint = document.getElementById('hint');
      if (hint) hint.style.opacity = '1';
    }, 800);
  </script>
</body>
</html>''';

  final SharedPreferences _prefs;
  final String _clientId;
  final String _clientSecret;
  final http.Client _client;
  final Future<bool> Function(Uri url)? _launch;
  final Future<void> Function()? _bringToFront;
  final Duration _timeout;

  Future<String?>? _refreshing;

  /// The sign-in window this class opened itself (a Chromium-family browser
  /// in app mode, its own profile): closing it is what closes the window by
  /// itself once the code is in, exactly like a native sheet would.
  Process? _signInWindow;

  /// Whether this build carries the desktop OAuth client id.
  bool get configured => _clientId.isNotEmpty;

  /// Opens Google's consent page, in a window this class can close again
  /// when it is done: `--app=` on a Chromium-family browser (Edge on
  /// Windows, Chrome/Chromium/Edge on Linux), with a profile of its own
  /// under the app's support folder so the reader stays signed in there.
  /// Without one, the reader's default browser, which may stay open.
  Future<bool> _openSignIn(Uri url) async {
    final test = _launch;
    if (test != null) return test(url);
    final exe = chromiumExecutable();
    if (exe != null) {
      try {
        final profile = await _profileDir();
        final p = await Process.start(exe, [
          '--app=${url.toString()}',
          '--user-data-dir=$profile',
          '--window-size=520,760',
          '--no-first-run',
          '--no-default-browser-check',
          // The window is closed as soon as the code arrives; without this
          // the next sign-in would open with a «restore pages?» bubble.
          '--hide-crash-restore-bubble',
          '--disable-sync',
        ]);
        _signInWindow = p;
        // Nobody reads its output; draining keeps the pipes from filling.
        unawaited(p.stdout.drain<void>());
        unawaited(p.stderr.drain<void>());
        return true;
      } on Object catch (e) {
        debugPrint('desktop drive window: $e');
      }
    }
    return launchUrl(url, mode: LaunchMode.externalApplication);
  }

  /// Closes the window [_openSignIn] opened, if it opened one.
  Future<void> _closeSignInWindow() async {
    final p = _signInWindow;
    _signInWindow = null;
    if (p == null) return;
    try {
      p.kill();
    } on Object catch (e) {
      debugPrint('desktop drive window close: $e');
    }
  }

  Future<String> _profileDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/oauth-browser');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir.path;
  }

  /// Brings Tibyan back to the front once the browser has done its part.
  /// Windows raises the window only from the app that already has the
  /// user's attention; there it may stay behind, and the page says so.
  Future<void> _raiseApp() async {
    final test = _bringToFront;
    if (test != null) return test();
    if (!Platform.isWindows && !Platform.isLinux) return;
    try {
      await windowManager.ensureInitialized();
      if (await windowManager.isMinimized()) await windowManager.restore();
      await windowManager.show();
      await windowManager.focus();
    } on Object catch (e) {
      debugPrint('desktop drive focus: $e');
    }
  }

  /// The browser to open the sign-in window in, or null. Edge ships with
  /// Windows; on Linux one of Chrome, Chromium or Edge may be installed.
  /// All of them take `--app=<url>` and exit with their own process.
  static String? chromiumExecutable({
    String? os,
    Map<String, String>? environment,
    bool Function(String path)? exists,
  }) {
    final system = os ?? Platform.operatingSystem;
    final env = environment ?? Platform.environment;
    final has = exists ?? _fileExists;
    String? envVar(String name) {
      for (final e in env.entries) {
        if (e.key.toLowerCase() == name.toLowerCase()) return e.value;
      }
      return null;
    }

    if (system == 'windows') {
      final pf = envVar('ProgramFiles');
      final pf86 = envVar('ProgramFiles(x86)');
      final local = envVar('LOCALAPPDATA');
      final candidates = <String>[
        if (pf86 != null) '$pf86\\Microsoft\\Edge\\Application\\msedge.exe',
        if (pf != null) '$pf\\Microsoft\\Edge\\Application\\msedge.exe',
        if (pf != null) '$pf\\Google\\Chrome\\Application\\chrome.exe',
        if (pf86 != null) '$pf86\\Google\\Chrome\\Application\\chrome.exe',
        if (local != null) '$local\\Google\\Chrome\\Application\\chrome.exe',
      ];
      for (final c in candidates) {
        if (has(c)) return c;
      }
      return null;
    }

    if (system == 'linux') {
      const candidates = [
        '/usr/bin/google-chrome-stable',
        '/usr/bin/google-chrome',
        '/usr/bin/chromium',
        '/usr/bin/chromium-browser',
        '/usr/bin/microsoft-edge-stable',
        '/usr/bin/microsoft-edge',
        '/snap/bin/chromium',
      ];
      for (final c in candidates) {
        if (has(c)) return c;
      }
    }
    return null;
  }

  static bool _fileExists(String path) {
    try {
      return File(path).existsSync();
    } on Object {
      return false;
    }
  }

  /// An access token for Drive; [interactive] opens the browser to sign in
  /// when there is no usable token. Null when there is none.
  Future<String?> token({required bool interactive}) async {
    if (!configured) return null;
    final fresh = await _freshToken();
    if (fresh != null || !interactive) return fresh;
    return _authorize();
  }

  /// Called by the Drive store when Google refused the token: drop it so the
  /// next call refreshes it (the refresh token stays).
  Future<void> forget(String token) async {
    if (_prefs.getString(_accessKey) != token) return;
    await _prefs.remove(_accessKey);
    await _prefs.remove(_expiresKey);
  }

  /// Forgets the account, asks Google to revoke the refresh token, and
  /// deletes the browser profile the sign-in window kept its session in.
  Future<void> signOut() async {
    final refresh = _prefs.getString(_refreshKey);
    await _clear();
    await _deleteProfile();
    if (refresh == null || refresh.isEmpty) return;
    try {
      await _client.post(
        Uri.parse(_revokeEndpoint),
        headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {'token': refresh},
      );
    } on Object catch (e) {
      debugPrint('desktop drive revoke: $e');
    }
  }

  Future<void> _deleteProfile() async {
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/oauth-browser');
      if (await dir.exists()) await dir.delete(recursive: true);
    } on Object catch (e) {
      debugPrint('desktop drive profile: $e');
    }
  }

  Future<void> _clear() async {
    await _prefs.remove(_accessKey);
    await _prefs.remove(_refreshKey);
    await _prefs.remove(_expiresKey);
  }

  Future<void> _save({
    required String access,
    String? refresh,
    required int expiresIn,
  }) async {
    await _prefs.setString(_accessKey, access);
    if (refresh != null && refresh.isNotEmpty) {
      await _prefs.setString(_refreshKey, refresh);
    }
    await _prefs.setInt(
      _expiresKey,
      DateTime.now().add(Duration(seconds: expiresIn)).millisecondsSinceEpoch,
    );
  }

  Future<String?> _freshToken() async {
    final access = _prefs.getString(_accessKey);
    final expiresAt = _prefs.getInt(_expiresKey);
    if (access != null &&
        expiresAt != null &&
        DateTime.fromMillisecondsSinceEpoch(expiresAt)
            .isAfter(DateTime.now().add(const Duration(seconds: 60)))) {
      return access;
    }
    final refresh = _prefs.getString(_refreshKey);
    if (refresh == null || refresh.isEmpty) {
      if (access != null) {
        await _prefs.remove(_accessKey);
        await _prefs.remove(_expiresKey);
      }
      return null;
    }
    final running = _refreshing;
    if (running != null) return running;
    final f = _refresh(refresh);
    _refreshing = f;
    try {
      return await f;
    } finally {
      if (identical(_refreshing, f)) _refreshing = null;
    }
  }

  Future<String?> _refresh(String refreshToken) async {
    http.Response res;
    try {
      res = await _client.post(
        Uri.parse(_tokenEndpoint),
        headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'client_id': _clientId,
          'refresh_token': refreshToken,
          'grant_type': 'refresh_token',
          if (_clientSecret.isNotEmpty) 'client_secret': _clientSecret,
        },
      );
    } on Object catch (e) {
      debugPrint('desktop drive refresh: $e');
      return null;
    }
    if (res.statusCode >= 300) {
      debugPrint('desktop drive refresh: ${_errorReason(res)}');
      // The refresh token itself was refused: signing in again is needed.
      if (res.statusCode == 400 || res.statusCode == 401) await _clear();
      return null;
    }
    try {
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final access = j['access_token'] as String?;
      if (access == null || access.isEmpty) return null;
      await _save(
        access: access,
        refresh: j['refresh_token'] as String?,
        expiresIn: (j['expires_in'] as num?)?.toInt() ?? 3600,
      );
      return access;
    } on Object catch (e) {
      debugPrint('desktop drive refresh: $e');
      return null;
    }
  }

  static String _randomToken(int bytes) {
    final r = Random.secure();
    final b = List<int>.generate(bytes, (_) => r.nextInt(256));
    return base64Url.encode(b).replaceAll('=', '');
  }

  static String _challenge(String verifier) => base64Url
      .encode(sha256.convert(utf8.encode(verifier)).bytes)
      .replaceAll('=', '');

  Future<String?> _authorize() async {
    final state = _randomToken(24);
    final verifier = _randomToken(48);
    final HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    } on Object catch (e) {
      throw CloudConnectException(
        cancelled: false,
        detail: 'Could not open a local sign-in port: $e',
      );
    }
    final redirect = 'http://127.0.0.1:${server.port}$_callbackPath';
    final authUri = Uri.parse(_authEndpoint).replace(
      queryParameters: {
        'client_id': _clientId,
        'redirect_uri': redirect,
        'response_type': 'code',
        'scope': _scope,
        'access_type': 'offline',
        'prompt': 'consent',
        'state': state,
        'code_challenge': _challenge(verifier),
        'code_challenge_method': 'S256',
      },
    );
    final completer = Completer<String>();
    var handled = false;
    late final StreamSubscription<HttpRequest> sub;
    sub = server.listen((request) async {
      if (request.uri.path != _callbackPath) {
        request.response.statusCode = 404;
        await request.response.close();
        return;
      }
      if (handled) {
        request.response.statusCode = 400;
        await request.response.close();
        return;
      }
      handled = true;
      final q = request.uri.queryParameters;
      final error = q['error'];
      final code = q['code'];
      final gotState = q['state'];
      if (error == null && code != null && gotState == state) {
        await _reply(request, 200, _successHtml);
        if (!completer.isCompleted) completer.complete(code);
      } else {
        await _reply(request, 400, _failureHtml);
        if (!completer.isCompleted) {
          if (error == 'access_denied') {
            completer.completeError(
              const CloudConnectException(cancelled: true),
            );
          } else if (error == null && code != null) {
            completer.completeError(
              const CloudConnectException(
                cancelled: false,
                detail: 'The sign-in response did not match this request.',
              ),
            );
          } else {
            completer.completeError(
              CloudConnectException(
                cancelled: false,
                detail: error ?? 'Google did not return a code.',
              ),
            );
          }
        }
      }
      await sub.cancel();
      await server.close(force: true);
    });

    try {
      final opened = await _openSignIn(authUri);
      if (!opened) {
        throw const CloudConnectException(
          cancelled: false,
          detail: 'Could not open the browser.',
        );
      }
      final code = await completer.future.timeout(_timeout);
      return await _exchangeCode(code, redirect, verifier);
    } on CloudConnectException {
      rethrow;
    } on TimeoutException {
      throw const CloudConnectException(
        cancelled: true,
        detail: 'Sign-in timed out.',
      );
    } on Object catch (e) {
      throw CloudConnectException(cancelled: false, detail: e.toString());
    } finally {
      await sub.cancel();
      await server.close(force: true);
      // The window we opened has done its part: it closes by itself, and
      // Tibyan comes back to the front, whatever the outcome.
      await _closeSignInWindow();
      await _raiseApp();
    }
  }

  static Future<void> _reply(
    HttpRequest request,
    int status,
    String html,
  ) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType(
      'text',
      'html',
      charset: 'utf-8',
    );
    request.response.write(html);
    await request.response.close();
  }

  Future<String> _exchangeCode(
    String code,
    String redirect,
    String verifier,
  ) async {
    http.Response res;
    try {
      res = await _client.post(
        Uri.parse(_tokenEndpoint),
        headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'code': code,
          'client_id': _clientId,
          'redirect_uri': redirect,
          'grant_type': 'authorization_code',
          'code_verifier': verifier,
          if (_clientSecret.isNotEmpty) 'client_secret': _clientSecret,
        },
      );
    } on Object catch (e) {
      throw CloudConnectException(cancelled: false, detail: e.toString());
    }
    if (res.statusCode >= 300) {
      throw CloudConnectException(cancelled: false, detail: _errorReason(res));
    }
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(res.body) as Map<String, dynamic>;
    } on Object catch (e) {
      throw CloudConnectException(cancelled: false, detail: e.toString());
    }
    final access = j['access_token'] as String?;
    if (access == null || access.isEmpty) {
      throw const CloudConnectException(
        cancelled: false,
        detail: 'Google did not return a token.',
      );
    }
    await _save(
      access: access,
      refresh: j['refresh_token'] as String?,
      expiresIn: (j['expires_in'] as num?)?.toInt() ?? 3600,
    );
    return access;
  }

  static String _errorReason(http.Response res) {
    try {
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final text = j['error_description'] ?? j['error'];
      if (text is String && text.isNotEmpty) return text;
    } on Object {
      // Not JSON: fall through to the status.
    }
    return 'HTTP ${res.statusCode}';
  }
}

/// The Google Drive store of a Windows or Linux build: the same Drive files
/// as Android, signed in through [DesktopGoogleAuth]'s browser flow.
GoogleDriveStore desktopGoogleDriveStore({
  required SharedPreferences prefs,
  String? clientId,
  String? clientSecret,
  http.Client? client,
  Future<bool> Function(Uri url)? launch,
  Future<void> Function()? bringToFront,
  Duration timeout = const Duration(minutes: 3),
}) {
  final auth = DesktopGoogleAuth(
    prefs: prefs,
    clientId: clientId,
    clientSecret: clientSecret,
    client: client,
    launch: launch,
    bringToFront: bringToFront,
    timeout: timeout,
  );
  return GoogleDriveStore(
    configured: auth.configured,
    token: auth.token,
    forgetToken: auth.forget,
    signOut: auth.signOut,
    client: client,
  );
}
