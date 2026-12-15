import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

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
    this._timeout = const Duration(minutes: 3),
  }) : _clientId = clientId ?? googleDesktopClientId,
       _clientSecret = clientSecret ?? googleDesktopClientSecret,
       _client = client ?? http.Client(),
       _launch = launch ?? _openBrowser;

  static const _authEndpoint = 'https://accounts.google.com/o/oauth2/v2/auth';
  static const _tokenEndpoint = 'https://oauth2.googleapis.com/token';
  static const _revokeEndpoint = 'https://oauth2.googleapis.com/revoke';
  static const _scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const _callbackPath = '/callback';

  static const _accessKey = 'sync.gdrive.accessToken';
  static const _refreshKey = 'sync.gdrive.refreshToken';
  static const _expiresKey = 'sync.gdrive.expiresAt';

  static const _successHtml =
      '<!doctype html><html><head><meta charset="utf-8">'
      '<title>Tibyan</title></head><body>'
      '<h2>تم تسجيل الدخول إلى Google</h2>'
      '<p>يمكنك إغلاق هذه النافذة والعودة إلى تطبيق تبيان.</p>'
      '<p>Signed in. You can close this window and return to Tibyan.</p>'
      '</body></html>';

  static const _failureHtml =
      '<!doctype html><html><head><meta charset="utf-8">'
      '<title>Tibyan</title></head><body>'
      '<h2>لم يكتمل تسجيل الدخول</h2>'
      '<p>يمكنك إغلاق هذه النافذة والعودة إلى تطبيق تبيان.</p>'
      '<p>Sign-in did not finish. You can close this window and return to '
      'Tibyan.</p>'
      '</body></html>';

  final SharedPreferences _prefs;
  final String _clientId;
  final String _clientSecret;
  final http.Client _client;
  final Future<bool> Function(Uri url) _launch;
  final Duration _timeout;

  Future<String?>? _refreshing;

  /// Whether this build carries the desktop OAuth client id.
  bool get configured => _clientId.isNotEmpty;

  static Future<bool> _openBrowser(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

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

  /// Forgets the account, and asks Google to revoke the refresh token.
  Future<void> signOut() async {
    final refresh = _prefs.getString(_refreshKey);
    await _clear();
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
      final opened = await _launch(authUri);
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
  Duration timeout = const Duration(minutes: 3),
}) {
  final auth = DesktopGoogleAuth(
    prefs: prefs,
    clientId: clientId,
    clientSecret: clientSecret,
    client: client,
    launch: launch,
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
