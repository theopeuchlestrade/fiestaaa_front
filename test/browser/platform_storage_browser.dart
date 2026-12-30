@TestOn('browser')
library;

import 'dart:async';

import 'package:fiestaaa_front/src/core/browser_session_web.dart';
import 'package:fiestaaa_front/src/core/api_http_client.dart';
import 'package:fiestaaa_front/src/core/config.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;
import 'package:fiestaaa_front/src/features/auth/data/session_storage.dart';
import 'package:fiestaaa_front/src/features/auth/domain/session_data.dart';
import 'package:fiestaaa_front/src/core/pending_token_storage.dart';
import 'package:fiestaaa_front/src/core/query_param_sanitizer_web.dart';

void main() {
  test(
    'foreground writes wait for one cookie check and fail closed offline',
    () async {
      final verification = Completer<bool>();
      var checks = 0;
      var writes = 0;
      BrowserSession.bind(() async {
        checks++;
        if (checks == 1) return verification.future;
        return true;
      }, fresh: true);
      addTearDown(BrowserSession.clear);
      final client = ApiHttpClient(
        MockClient((request) async {
          writes++;
          return http.Response('{}', 200);
        }),
        clientVersion: Future.value('test'),
      );
      addTearDown(client.close);
      web.document.dispatchEvent(web.Event('visibilitychange'));
      final pending = client.post(buildApiUri('/me/password-link/request'));
      await Future<void>.delayed(Duration.zero);
      expect(writes, 0);
      expect(checks, 1);
      verification.completeError(StateError('offline'));
      await expectLater(pending, throwsA(isA<ApiTransportException>()));
      expect(writes, 0);
      await client.post(buildApiUri('/me/password-link/request'));
      expect(writes, 1);
      expect(checks, 2);
    },
  );
  test(
    'browser stores only a session hint and migrates legacy tab identity',
    () async {
      await SessionStorage.clear();
      await SessionStorage.save(
        SessionData(
          token: 'fixture-bearer',
          email: 'qa@example.invalid',
          handle: 'guest',
          publicId: 'fixture-public-id',
        ),
      );
      expect(await SessionStorage.load(), isNull);
      final tab = web.window.sessionStorage;
      final shared = web.window.localStorage;
      for (final storage in [tab, shared]) {
        expect(storage.getItem('fiestaaa_cookie_session'), '1');
        for (final key in [
          'token',
          'refresh_token',
          'public_id',
          'email',
          'handle',
        ]) {
          expect(storage.getItem('fiestaaa_$key'), isNull);
        }
      }
      tab.removeItem('fiestaaa_cookie_session');
      expect(await SessionStorage.shouldProbeCookieSession(), isTrue);
      shared.removeItem('fiestaaa_cookie_session');
      expect(await SessionStorage.shouldProbeCookieSession(), isFalse);
      tab.setItem('fiestaaa_email', 'old@example.invalid');
      expect(await SessionStorage.shouldProbeCookieSession(), isTrue);
      expect(tab.getItem('fiestaaa_email'), isNull);
      expect(await SessionStorage.shouldProbeCookieSession(), isTrue);
      await SessionStorage.clear();
      expect(await SessionStorage.load(), isNull);
      expect(await SessionStorage.shouldProbeCookieSession(), isFalse);
    },
  );
  test(
    'pending links survive read and are removed only on explicit completion',
    () {
      const key = 'coverage-fixture-link';
      PendingTokenStorage.write(key, 'fictional-token');
      expect(PendingTokenStorage.read(key), 'fictional-token');
      expect(PendingTokenStorage.read(key), 'fictional-token');
      PendingTokenStorage.remove(key);
      expect(PendingTokenStorage.read(key), isNull);
    },
  );
  test('URL cleanup removes only sensitive fields and preserves destination and filters', () {
    final original = web.window.location.href;
    try {
      web.window.history.replaceState(
        null,
        '',
        '/events/7/items?token=fixture&q=dinner&view=invitations#needs',
      );
      removeQueryParameters(['token', 'missing']);
      final cleaned = Uri.parse(web.window.location.href);
      expect(cleaned.path, '/events/7/items');
      expect(cleaned.queryParameters, {'q': 'dinner', 'view': 'invitations'});
      expect(cleaned.fragment, 'needs');
      removeQueryParameters(['q', 'view']);
      expect(Uri.parse(web.window.location.href).query, isEmpty);
      final before = web.window.location.href;
      removeQueryParameters(['absent']);
      expect(web.window.location.href, before);
    } finally {
      web.window.history.replaceState(null, '', original);
    }
  });
}
