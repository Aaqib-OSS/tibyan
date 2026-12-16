import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tibyan/core/sync/cloud/cloud_store.dart';
import 'package:tibyan/core/sync/cloud/desktop_google_auth.dart';
import 'package:tibyan/core/sync/cloud/google_drive_store.dart';

void main() {
  // flutter_test blocks real HTTP; the browser round-trip is to 127.0.0.1.
  setUpAll(() => HttpOverrides.global = null);

  Future<SharedPreferences> prefs([
    Map<String, Object> initial = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(initial);
    return SharedPreferences.getInstance();
  }

  test('no client id: not in this build, never opens the browser', () async {
    final p = await prefs();
    var opened = false;
    final store = desktopGoogleDriveStore(
      prefs: p,
      clientId: '',
      launch: (_) async {
        opened = true;
        return true;
      },
    );
    expect(await store.unavailable(), CloudUnavailable.notInThisBuild);
    expect(await store.connect(), isFalse);
    expect(opened, isFalse);
  });

  test('signs in through the loopback redirect and syncs the same Drive '
      'files as Android', () async {
    final p = await prefs();
    final calls = <String>[];
    Uri? seenAuth;
    final client = MockClient((r) async {
      calls.add('${r.method} ${r.url.host}${r.url.path}');
      if (r.url.host == 'oauth2.googleapis.com' && r.url.path == '/token') {
        final body = r.bodyFields;
        expect(body['grant_type'], 'authorization_code');
        expect(body['client_id'], 'cid');
        expect(body['code_verifier'], isNotEmpty);
        expect(body['redirect_uri'], startsWith('http://127.0.0.1:'));
        return http.Response(
          jsonEncode({
            'access_token': 'access-1',
            'refresh_token': 'refresh-1',
            'expires_in': 3600,
          }),
          200,
        );
      }
      if (r.url.host == 'www.googleapis.com' &&
          r.url.path == '/drive/v3/files') {
        expect(r.headers['Authorization'], 'Bearer access-1');
        return http.Response(jsonEncode({'files': <Object>[]}), 200);
      }
      if (r.url.host == 'www.googleapis.com' &&
          r.url.path == '/upload/drive/v3/files') {
        expect(r.headers['Authorization'], 'Bearer access-1');
        return http.Response('{}', 200);
      }
      return http.Response('unexpected ${r.url}', 500);
    });
    var raised = false;
    String? page;
    final store = desktopGoogleDriveStore(
      prefs: p,
      clientId: 'cid',
      client: client,
      bringToFront: () async => raised = true,
      launch: (url) async {
        seenAuth = url;
        final redirect = url.queryParameters['redirect_uri']!;
        expect(url.queryParameters['code_challenge_method'], 'S256');
        expect(url.queryParameters['access_type'], 'offline');
        expect(url.queryParameters['scope'], driveAppDataScope);
        final back = Uri.parse(redirect).replace(
          queryParameters: {
            'code': 'the-code',
            'state': url.queryParameters['state']!,
          },
        );
        // The browser's redirect reaches the local listener.
        unawaited(() async {
          try {
            page = (await http.get(back)).body;
          } on Object {
            // The listener may already be closed: the code is what matters.
          }
        }());
        return true;
      },
    );
    expect(seenAuth, isNull);
    expect(await store.unavailable(), CloudUnavailable.noAccount);
    expect(await store.connect(), isTrue);
    expect(seenAuth, isNotNull);
    // The page the browser lands on closes itself, and Tibyan comes back
    // to the front.
    expect(page, contains('تم تسجيل الدخول'));
    expect(page, contains('window.close'));
    expect(raised, isTrue);
    expect(p.getString('sync.gdrive.accessToken'), 'access-1');
    expect(p.getString('sync.gdrive.refreshToken'), 'refresh-1');
    expect(await store.unavailable(), isNull);
    expect(await store.readAll(), isEmpty);
    await store.write('tibyan-sync-a.json', '{}');
    expect(calls, contains('POST www.googleapis.com/upload/drive/v3/files'));
  });

  test(
    'the sign-in window is Edge on Windows, Chrome or Chromium on Linux',
    () {
      final edge =
          r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe';
      expect(
        DesktopGoogleAuth.chromiumExecutable(
          os: 'windows',
          environment: {'ProgramFiles(x86)': r'C:\Program Files (x86)'},
          exists: (p) => p == edge,
        ),
        edge,
      );
      expect(
        DesktopGoogleAuth.chromiumExecutable(
          os: 'windows',
          environment: const {},
          exists: (_) => true,
        ),
        isNull,
      );
      expect(
        DesktopGoogleAuth.chromiumExecutable(
          os: 'linux',
          environment: const {},
          exists: (p) => p == '/usr/bin/chromium',
        ),
        '/usr/bin/chromium',
      );
      // Firefox only: no app window, the default browser opens instead.
      expect(
        DesktopGoogleAuth.chromiumExecutable(
          os: 'linux',
          environment: const {},
          exists: (_) => false,
        ),
        isNull,
      );
      expect(
        DesktopGoogleAuth.chromiumExecutable(
          os: 'macos',
          environment: const {},
          exists: (_) => true,
        ),
        isNull,
      );
    },
  );

  test('a refused sign-in comes back as cancelled', () async {
    final p = await prefs();
    final store = desktopGoogleDriveStore(
      prefs: p,
      clientId: 'cid',
      launch: (url) async {
        final back = Uri.parse(url.queryParameters['redirect_uri']!).replace(
          queryParameters: {
            'error': 'access_denied',
            'state': url.queryParameters['state']!,
          },
        );
        unawaited(http.get(back));
        return true;
      },
    );
    await expectLater(
      store.connect(),
      throwsA(
        isA<CloudConnectException>().having(
          (e) => e.cancelled,
          'cancelled',
          true,
        ),
      ),
    );
  });

  test('an expired access token is refreshed silently', () async {
    final p = await prefs({
      'sync.gdrive.accessToken': 'old',
      'sync.gdrive.refreshToken': 'refresh-1',
      'sync.gdrive.expiresAt': DateTime.now()
          .subtract(const Duration(minutes: 5))
          .millisecondsSinceEpoch,
    });
    final client = MockClient((r) async {
      expect(r.url.path, '/token');
      expect(r.bodyFields['grant_type'], 'refresh_token');
      expect(r.bodyFields['refresh_token'], 'refresh-1');
      expect(r.bodyFields['client_id'], 'cid');
      expect(r.bodyFields['client_secret'], 'secret');
      return http.Response(
        jsonEncode({'access_token': 'new', 'expires_in': 3600}),
        200,
      );
    });
    final store = desktopGoogleDriveStore(
      prefs: p,
      clientId: 'cid',
      clientSecret: 'secret',
      client: client,
    );
    expect(await store.unavailable(), isNull);
    expect(p.getString('sync.gdrive.accessToken'), 'new');
    expect(p.getString('sync.gdrive.refreshToken'), 'refresh-1');
  });

  test('sign out revokes the refresh token and forgets everything', () async {
    final p = await prefs({
      'sync.gdrive.accessToken': 'a',
      'sync.gdrive.refreshToken': 'r',
      'sync.gdrive.expiresAt': DateTime.now()
          .add(const Duration(hours: 1))
          .millisecondsSinceEpoch,
    });
    var revoked = false;
    final client = MockClient((r) async {
      if (r.url.host == 'oauth2.googleapis.com' && r.url.path == '/revoke') {
        expect(r.bodyFields['token'], 'r');
        revoked = true;
        return http.Response('', 200);
      }
      return http.Response('?', 500);
    });
    final store = desktopGoogleDriveStore(
      prefs: p,
      clientId: 'cid',
      client: client,
    );
    await store.disconnect();
    expect(revoked, isTrue);
    expect(p.getString('sync.gdrive.accessToken'), isNull);
    expect(p.getString('sync.gdrive.refreshToken'), isNull);
    expect(await store.unavailable(), CloudUnavailable.noAccount);
  });
}
