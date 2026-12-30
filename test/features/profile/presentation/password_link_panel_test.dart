import 'dart:async';
import 'dart:convert';

import 'package:fiestaaa_front/l10n/fiestaaa_localizations.dart';
import 'package:fiestaaa_front/src/core/api_http_client.dart';
import 'package:fiestaaa_front/src/features/profile/presentation/pages/password_link_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> run(
    WidgetTester tester,
    Future<http.Response> Function(http.Request) reply,
    Future<void> Function(S) exercise, {
    VoidCallback? onLinked,
  }) async {
    await runZoned(() async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: fiestaaaLocalizationsDelegates,
          supportedLocales: S.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: SingleChildScrollView(
              child: PasswordLinkPanel(
                publicId: 'id-a',
                email: 'a@privaterelay.appleid.com',
                onLinked: onLinked ?? () => fail('unexpected link'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l = S.of(tester.element(find.byType(PasswordLinkPanel)));
      await tester.tap(find.text(l.linkTitle));
      await tester.pumpAndSettle();
      await exercise(l);
    }, zoneValues: {apiHttpClientFactoryKey: () => MockClient(reply)});
  }

  for (final enabled in [false, true]) {
    testWidgets('password availability when already enabled=$enabled', (
      tester,
    ) async {
      await run(
        tester,
        (r) async => http.Response(
          jsonEncode({'password_enabled': enabled, 'can_add_password': false}),
          200,
        ),
        (l) async {
          expect(
            find.text(enabled ? l.linkEnabled : l.linkUnavailable),
            findsOneWidget,
          );
          expect(find.text(l.linkSend), findsNothing);
        },
      );
    });
  }
  testWidgets('failed request, offline and malformed status do not advance', (
    tester,
  ) async {
    var calls = 0;
    await run(
      tester,
      (r) async {
        if (++calls == 1) throw http.ClientException('offline');
        if (calls == 2) return http.Response('{}', 503);
        if (calls == 3) {
          return http.Response(
            '{"password_enabled":false,"can_add_password":true}',
            200,
          );
        }
        return http.Response('{}', 202);
      },
      (l) async {
        for (var i = 0; i < 2; i++) {
          expect(find.text(l.linkUnavailable), findsOneWidget);
          await tester.tap(find.text(l.linkTitle));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text(l.linkSend));
        await tester.pumpAndSettle();
        expect(find.text(l.linkUnavailable), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
      },
    );
  });

  testWidgets(
    'relay account verifies ownership and never sends an address, retries until confirmed',
    (tester) async {
      var linked = 0;
      final requests = <http.Request>[];
      final errors = [
        'method_unavailable',
        'recent_login_required',
        'rate_limited',
        'recovery_unavailable',
        'invalid_or_expired_proof',
        'weak_password',
      ];
      await run(
        tester,
        (r) async {
          requests.add(r);
          if (r.url.path == '/me/login-methods') {
            return http.Response(
              '{"password_enabled":false,"can_add_password":true}',
              200,
            );
          }
          if (r.url.path == '/me/password-link/request') {
            return http.Response('{"status":"verification_requested"}', 202);
          }
          if (errors.isNotEmpty) {
            return http.Response(
              jsonEncode({'error': errors.removeAt(0)}),
              400,
            );
          }
          return http.Response('{"status":"password_linked"}', 200);
        },
        (l) async {
          expect(find.text(l.linkRelay), findsOneWidget);
          await tester.tap(find.text(l.linkSend));
          await tester.pumpAndSettle();
          expect(requests.first.method, 'GET');
          expect(requests.last.method, 'POST');
          expect(jsonDecode(requests.last.body), {'public_id': 'id-a'});
          expect(find.text(l.linkSent), findsOneWidget);
          Future<void> submit() async {
            final button = find.text(l.linkConfirm);
            await tester.ensureVisible(button);
            await tester.tap(button);
            await tester.pumpAndSettle();
          }

          await submit();
          expect(requests.length, 2);
          final fields = find.byType(TextField);
          await tester.enterText(fields.first, '01234567');
          await submit();
          expect(find.text(l.passwordRequired), findsOneWidget);
          await tester.enterText(fields.at(1), 'synthetic');
          await submit();
          expect(find.text(l.passwordsDoNotMatch), findsOneWidget);
          await tester.enterText(fields.last, 'synthetic');
          for (final message in [
            l.linkCollision,
            l.linkReauthenticate,
            l.linkThrottled,
            l.linkUnavailable,
            l.linkExpired,
            l.passwordHelperText,
          ]) {
            await submit();
            expect(find.text(message), findsWidgets);
            expect(linked, 0);
          }
          await submit();
          expect(linked, 1);
          expect(requests.last.method, 'POST');
          expect(requests.last.url.path, '/me/password-link/confirm');
          expect(jsonDecode(requests.last.body), {
            'public_id': 'id-a',
            'code': '01234567',
            'password': 'synthetic',
          });
        },
        onLinked: () => linked++,
      );
    },
  );
}
