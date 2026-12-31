import 'dart:convert';

import 'package:fiestaaa_front/src/features/auth/data/auth_api.dart';
import 'package:fiestaaa_front/src/features/notifications/data/notifications_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'web device changes require confirmation and reuse the session binding',
    () async {
      const binding = '22222222-2222-4222-8222-222222222222';
      var confirmed = true;
      final api = NotificationsApi(
        client: MockClient((req) async {
          final body = jsonDecode(req.body) as Map;
          expect(req.method, 'POST');
          if (req.url.path.endsWith('/revoke')) {
            expect(body.keys, ['token']);
            return http.Response('{"status":"deleted"}', 200);
          }
          expect(body['web_binding'], binding);
          expect(body['kind'], 'fid');
          expect(body['platform'], 'web');
          if (!confirmed) return http.Response('{"status":"unexpected"}', 200);
          return http.Response(
            req.url.path.endsWith('/refresh')
                ? '{"status":"refreshed"}'
                : '{"status":"saved"}',
            200,
          );
        }),
      );
      Future<void> enroll() => api.registerDevice(
        authToken: '',
        token: 'one',
        platform: 'web',
        webBinding: binding,
      );
      await enroll();
      await api.refreshDevice(
        authToken: '',
        oldToken: 'one',
        newToken: 'two',
        platform: 'web',
        webBinding: binding,
      );
      await api.deleteDevice(authToken: '', token: 'two');
      confirmed = false;
      await expectLater(enroll(), throwsA(isA<ApiException>()));
    },
  );

  test(
    'web clicks recheck the account, expiry and event without a cache',
    () async {
      var exp = 4102444800;
      var eventStatus = 200;
      var sessionStatus = 200;
      var checked = 0;
      final api = NotificationsApi(
        client: MockClient((req) async {
          expect(req.method, 'GET');
          if (req.url.path == '/me') {
            return http.Response(
              jsonEncode({'exp': exp, 'public_id': 'owner'}),
              sessionStatus,
            );
          }
          expect(req.url.path, '/events/42');
          checked++;
          return http.Response('{}', eventStatus);
        }),
      );
      expect(await api.verifyWeb('owner', ''), exp.toString());
      expect(await api.verifyWeb('owner', '42'), exp.toString());
      eventStatus = 403;
      expect(await api.verifyWeb('owner', '42'), 'home');
      expect(await api.verifyWeb('other', '42'), isEmpty);
      for (final value in [
        'https://example.test',
        '0',
        '-1',
        '9007199254740992',
      ]) {
        expect(await api.verifyWeb('owner', value), 'home');
      }
      exp = 1;
      expect(await api.verifyWeb('owner', '42'), isEmpty);
      sessionStatus = 401;
      expect(await api.verifyWeb('owner', '42'), isEmpty);
      expect(checked, 2);
    },
  );

  test('registerDevice posts token metadata to the device endpoint', () async {
    late http.Request capturedRequest;
    final api = NotificationsApi(
      client: MockClient((request) async {
        capturedRequest = request;
        return http.Response('', 201);
      }),
    );

    await api.registerDevice(
      authToken: 'session-token',
      token: 'fid-one',
      platform: 'web',
      locale: 'fr',
      appVersion: '0.1.0',
    );

    final body = jsonDecode(capturedRequest.body) as Map<String, dynamic>;
    expect(capturedRequest.method, 'POST');
    expect(capturedRequest.url.path, endsWith('/me/devices'));
    expect(capturedRequest.headers['Authorization'], 'Bearer session-token');
    expect(capturedRequest.headers['Content-Type'], 'application/json');
    expect(body, {
      'token': 'fid-one',
      'kind': 'fid',
      'platform': 'web',
      'locale': 'fr',
      'app_version': '0.1.0',
    });
  });

  test('refreshDevice posts old and new tokens', () async {
    late http.Request capturedRequest;
    final api = NotificationsApi(
      client: MockClient((request) async {
        capturedRequest = request;
        return http.Response('', 200);
      }),
    );

    await api.refreshDevice(
      authToken: 'session-token',
      oldToken: 'old-token',
      newToken: 'new-token',
      platform: 'ios',
    );

    final body = jsonDecode(capturedRequest.body) as Map<String, dynamic>;
    expect(capturedRequest.method, 'POST');
    expect(capturedRequest.url.path, endsWith('/me/devices/refresh'));
    expect(body['old_token'], 'old-token');
    expect(body['new_token'], 'new-token');
    expect(body['kind'], 'fid');
    expect(body['platform'], 'ios');
    expect(body.containsKey('locale'), isFalse);
    expect(body.containsKey('app_version'), isFalse);
  });

  test('deleteDevice surfaces non-success responses as ApiException', () async {
    final api = NotificationsApi(
      client: MockClient((request) async => http.Response('', 500)),
    );

    await expectLater(
      api.deleteDevice(authToken: 'session-token', token: 'fid-one'),
      throwsA(
        isA<ApiException>().having((e) => e.statusCode, 'statusCode', 500),
      ),
    );
  });
}
