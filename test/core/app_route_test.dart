import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:fiestaaa_front/src/core/api_http_client.dart';
import 'package:fiestaaa_front/src/features/home/presentation/pages/home_page.dart';
import 'package:fiestaaa_front/src/features/beta_pages.dart';
import 'package:fiestaaa_front/src/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:fiestaaa_front/src/features/auth/data/auth_api.dart';
import 'package:fiestaaa_front/src/features/auth/data/session_storage.dart';
import 'package:fiestaaa_front/src/features/auth/domain/session_data.dart';
import 'package:fiestaaa_front/src/features/auth/presentation/pages/auth_page.dart';
import 'package:fiestaaa_front/src/features/events/presentation/pages/event_route_page.dart';

class _Storage implements SessionStorageBackend {
  final values = <String, String>{};
  @override
  Future<void> write({required String key, String? value}) async {
    if (value != null) values[key] = value;
  }

  @override
  Future<String?> read({required String key}) async => values[key];
  @override
  Future<void> delete({required String key}) async {
    values.remove(key);
  }
}

class _Auth extends AuthApi {
  @override
  Future<SessionData?> validateSession(String token) async =>
      SessionData(token: token, email: 'demo@example.invalid');
}

class _RestoredAuth extends _Auth {
  _RestoredAuth(this.mode);
  final String mode;
  int logouts = 0;
  @override
  Future<SessionData?> validateSession(String token) async {
    if (mode == 'offline') throw StateError('offline');
    if (mode == 'expired') return null;
    return SessionData(
      token: token,
      email: 'demo@example.invalid',
      handle: 'restored',
    );
  }

  @override
  Future<void> logout({String? token, String? refreshToken}) async {
    logouts++;
    if (mode == 'offline') throw StateError('offline');
  }
}

void main() {
  testWidgets(
    'a successful invitation goes straight to the event and Back restores the list',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      SessionStorage.debugSetStorageBackend(_Storage());
      addTearDown(SessionStorage.debugResetStorageBackend);
      var claims = 0;
      await runZoned(
        () async {
          await tester.pumpWidget(
            FiestaaaApp(
              initialLocation: '/link?shareToken=fixture',
              authApi: _Auth(),
            ),
          );
          await tester.pumpAndSettle();
          await tester
              .widget<AuthPage>(find.byType(AuthPage))
              .onAuthenticated(
                SessionData(token: 'test', email: 'demo@example.invalid'),
              );
          await tester.pumpAndSettle();
          expect(claims, 1);
          expect(
            tester.widget<EventRoutePage>(find.byType(EventRoutePage)).eventId,
            42,
          );
          final router = GoRouter.of(
            tester.element(find.byType(EventRoutePage)),
          );
          router.pop();
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, '/events');
          expect(claims, 1);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
        zoneValues: {
          apiHttpClientFactoryKey: () => MockClient((request) async {
            if (request.url.path == '/share/claim') {
              claims++;
              return http.Response(
                jsonEncode({
                  'event': {
                    'event_id': 42,
                    'name_event': 'Picnic',
                    'description': 'Fictional',
                    'date_event': '2099-01-01',
                    'start_time': '18:00:00',
                    'address': 'Fictional',
                    'owner_email': 'owner@example.invalid',
                  },
                }),
                200,
              );
            }
            return http.Response('{}', 503);
          }),
        },
      );
    },
  );

  for (final expired in [true, false]) {
    testWidgets(
      'cookie verification blocks access through retries, then ${expired ? "expires" : "restores"}',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        SessionStorage.debugSetStorageBackend(_Storage());
        addTearDown(SessionStorage.debugResetStorageBackend);
        var calls = 0;
        final auth = AuthApi(
          client: MockClient((r) async {
            expect(r.headers.containsKey('Authorization'), isFalse);
            switch (++calls) {
              case 1:
                throw const ApiTransportException(ApiTransportError.network);
              case 2:
                throw const ApiTransportException(ApiTransportError.timeout);
              case 3:
                return http.Response('{}', 503);
              case 4:
                return http.Response('{}', 200);
              default:
                return expired
                    ? http.Response('{}', 401)
                    : http.Response(
                        '{"email":"verified@example.invalid","public_id":"account-a"}',
                        200,
                      );
            }
          }),
        );
        await runZoned(
          () async {
            await tester.pumpWidget(
              FiestaaaApp(
                initialLocation: '/profile',
                authApi: auth,
                shouldProbeCookieSession: () async => true,
              ),
            );
            await tester.pumpAndSettle();
            for (final message in [
              'Check your connection',
              'timed out',
              'temporarily unavailable',
              'temporarily unavailable',
            ]) {
              expect(find.byType(HomePage), findsNothing);
              expect(find.byType(AuthPage), findsNothing);
              expect(find.textContaining(message), findsOneWidget);
              await tester.tap(find.text('Retry'));
              await tester.pumpAndSettle();
            }
            expect(calls, 5);
            if (expired) {
              expect(find.byType(AuthPage), findsOneWidget);
              expect(await SessionStorage.load(), isNull);
            } else {
              final home = tester.widget<HomePage>(find.byType(HomePage));
              expect(home.session.publicId, 'account-a');
              expect(home.destination, HomeDestination.profile);
            }
            await tester.pumpWidget(const SizedBox());
            await tester.pumpAndSettle();
          },
          zoneValues: {
            apiHttpClientFactoryKey: () =>
                MockClient((_) async => http.Response('{}', 503)),
          },
        );
      },
    );
  }

  testWidgets(
    'reopening after 48 hours renews credentials and stays on the signed-in page',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      SessionStorage.debugSetStorageBackend(_Storage());
      addTearDown(SessionStorage.debugResetStorageBackend);
      String token(int seconds) =>
          'header.${base64Url.encode(utf8.encode(jsonEncode({'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + seconds})))}.signature';
      final old = token(-48 * 3600);
      final renewed = token(3600);
      await SessionStorage.save(
        SessionData(
          token: old,
          refreshToken: 'saved-refresh',
          email: 'demo@example.invalid',
        ),
      );
      var renewals = 0;
      await runZoned(
        () async {
          await tester.pumpWidget(
            const FiestaaaApp(initialLocation: '/events'),
          );
          await tester.pumpAndSettle();
          expect(find.byType(HomePage), findsOneWidget);
          expect(find.byType(AuthPage), findsNothing);
          final saved = await SessionStorage.load();
          expect(saved!.token, renewed);
          expect(saved.refreshToken, 'rotated-refresh');
          expect(renewals, 1);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
        },
        zoneValues: {
          apiHttpClientFactoryKey: () => ApiHttpClient(
            MockClient((request) async {
              if (request.url.path == '/auth/refresh') {
                renewals++;
                return http.Response(
                  jsonEncode({
                    'token': renewed,
                    'refresh_token': 'rotated-refresh',
                  }),
                  200,
                );
              }
              if (request.url.path == '/me') {
                expect(request.headers['Authorization'], 'Bearer $renewed');
                return http.Response(
                  jsonEncode({'email': 'demo@example.invalid'}),
                  200,
                );
              }
              return http.Response('{}', 503);
            }),
            clientVersion: Future.value('test'),
          ),
        },
      );
    },
  );
  for (final mode in ['valid', 'expired', 'offline']) {
    testWidgets(
      'restored session $mode validates without confusing outage with expiry',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        SessionStorage.debugSetStorageBackend(_Storage());
        addTearDown(SessionStorage.debugResetStorageBackend);
        await SessionStorage.save(
          SessionData(token: 'saved-token', email: 'demo@example.invalid'),
        );
        final auth = _RestoredAuth(mode);
        await runZoned(
          () async {
            await tester.pumpWidget(
              FiestaaaApp(initialLocation: '/events', authApi: auth),
            );
            await tester.pumpAndSettle();
            if (mode == 'expired') {
              expect(find.byType(AuthPage), findsOneWidget);
              expect(await SessionStorage.load(), isNull);
            } else {
              expect(find.byType(HomePage), findsOneWidget);
              expect((await SessionStorage.load())!.token, 'saved-token');
              tester.widget<HomePage>(find.byType(HomePage)).onLogout();
              await tester.pumpAndSettle();
              expect(auth.logouts, 1);
              expect(find.byType(AuthPage), findsOneWidget);
              expect(await SessionStorage.load(), isNull);
            }
            await tester.pumpWidget(const SizedBox());
            await tester.pumpAndSettle();
          },
          zoneValues: {
            apiHttpClientFactoryKey: () =>
                MockClient((_) async => http.Response('{}', 503)),
          },
        );
      },
    );
  }
  for (final page in ['privacy', 'terms', 'support', 'delete-account']) {
    testWidgets('public $page route is accessible without a session', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      SessionStorage.debugSetStorageBackend(_Storage());
      addTearDown(SessionStorage.debugResetStorageBackend);
      await tester.pumpWidget(
        FiestaaaApp(initialLocation: '/$page', authApi: _Auth()),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(LegalPage), findsOneWidget);
      expect(tester.widget<LegalPage>(find.byType(LegalPage)).page, page);
      expect(find.byType(AuthPage), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }
  testWidgets(
    'reset token link remains public and is passed to the recovery page',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      SessionStorage.debugSetStorageBackend(_Storage());
      addTearDown(SessionStorage.debugResetStorageBackend);
      await tester.pumpWidget(
        FiestaaaApp(
          initialLocation: '/reset-password?token=fictional-reset',
          authApi: _Auth(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PasswordResetPage), findsOneWidget);
      expect(
        tester.widget<PasswordResetPage>(find.byType(PasswordResetPage)).token,
        'fictional-reset',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  test('event route IDs accept positive integers only', () {
    expect(parseEventRouteId('42'), 42);
    expect(parseEventRouteId('0'), isNull);
    expect(parseEventRouteId('-1'), isNull);
    expect(parseEventRouteId('not-an-id'), isNull);
    expect(parseEventRouteId(null), isNull);
  });
  for (final module in EventModule.values) {
    testWidgets('direct ${module.name} link resumes after sign-in', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      SessionStorage.debugSetStorageBackend(_Storage());
      addTearDown(SessionStorage.debugResetStorageBackend);
      final path = '/events/42/${module.name}';
      await tester.pumpWidget(
        FiestaaaApp(initialLocation: path, authApi: _Auth()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AuthPage), findsOneWidget);
      await tester
          .widget<AuthPage>(find.byType(AuthPage))
          .onAuthenticated(
            SessionData(token: 'test', email: 'demo@example.invalid'),
          );
      await tester.pumpAndSettle();
      final page = tester.widget<EventRoutePage>(find.byType(EventRoutePage));
      expect(page.eventId, 42);
      expect(page.module, module);
      expect(
        GoRouter.of(tester.element(find.byType(EventRoutePage)))
            .routeInformationProvider
            .value
            .uri
            .path,
        path,
      );
      final router = GoRouter.of(tester.element(find.byType(EventRoutePage)));
      router.push('/events/43/${module.name}');
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        '/events/43/${module.name}',
      );
      router.pop();
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, path);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
