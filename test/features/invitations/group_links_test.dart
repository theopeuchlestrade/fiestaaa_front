import 'dart:async';
import 'dart:convert';

import 'package:fiestaaa_front/l10n/fiestaaa_localizations.dart';
import 'package:fiestaaa_front/src/core/api_http_client.dart';
import 'package:fiestaaa_front/src/core/event_data_store.dart';
import 'package:fiestaaa_front/src/features/auth/domain/session_data.dart';
import 'package:fiestaaa_front/src/features/invitations/data/group_links_api.dart';
import 'package:fiestaaa_front/src/features/invitations/presentation/pages/group_links_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  final session = SessionData(
    token: 'fixture',
    publicId: 'owner',
    email: 'qa@example.invalid',
  );
  const token = '00000000-0000-4000-8000-000000000001';
  const date = '2030-07-14';
  final link = {
    'active': true,
    'label': 'Picnic',
    'date': date,
    'capacity': 8,
    'occupied': 1,
    'expires_at': 1900000000,
  };

  for (final enabled in [true, false]) {
    testWidgets('owner lifecycle with creation enabled=$enabled', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1024, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var exists = !enabled, revoked = false, changed = false, copied = false;
      final decisions = {'first': 'pending', 'second': 'pending'};
      final writes = <String>[];
      Map<String, dynamic>? approval;
      Future<http.Response> respond(http.Request r) async {
        final path = r.url.path;
        if (path == '/me') {
          return http.Response(
            jsonEncode({'public_id': changed ? 'other' : 'owner'}),
            200,
          );
        }
        if (r.method != 'GET') writes.add(r.method);
        if (path == '/events/42/group-link') {
          if (r.method == 'POST') {
            exists = true;
            approval = jsonDecode(r.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({'token': token, 'expires_at': 1900000000}),
              201,
            );
          }
          if (r.method == 'DELETE') {
            revoked = true;
            return http.Response('', 204);
          }
          if (!exists) return http.Response('{}', 404);
          return http.Response(jsonEncode({...link, 'active': !revoked}), 200);
        }
        if (path == '/events/42/group-responses') {
          return http.Response(
            jsonEncode([
              for (final entry in decisions.entries)
                {
                  'response_id': entry.key,
                  'name': entry.key,
                  'attending': entry.key == 'first',
                  'decision': entry.value,
                },
            ]),
            200,
          );
        }
        if (path.endsWith('/review')) {
          decisions[r.url.pathSegments[3]] =
              jsonDecode(r.body)['decision'] as String;
          return http.Response('', 204);
        }
        return http.Response('{}', 500);
      }

      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            final uri = Uri.parse(call.arguments['text'] as String);
            copied = uri.path == '/i' && uri.fragment == token && !uri.hasQuery;
          }
          return null;
        },
      );
      Future<void> tap(Finder item) async {
        await tester.ensureVisible(item);
        await tester.tap(item);
        await tester.pump();
        if (find.byType(AlertDialog).evaluate().isNotEmpty) {
          // The page keeps its busy indicator active behind modal controls.
          await tester.pump(const Duration(milliseconds: 500));
        } else {
          await tester.pumpAndSettle();
        }
      }

      Future<void> press(String label) => tap(find.text(label).first);
      await runZoned(() async {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: fiestaaaLocalizationsDelegates,
            supportedLocales: S.supportedLocales,
            locale: const Locale('en'),
            home: GroupLinksPage(
              session: session,
              eventId: 42,
              date: DateTime(2030, 7, 14),
              creationEnabled: enabled,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Unverified replies'), findsOneWidget);
        if (enabled) {
          expect(find.text('No replies'), findsOneWidget);
          expect(
            tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
            isNull,
          );
          await tap(find.byType(CheckboxListTile));
          await press('Enable sharing');
          expect(find.textContaining('Check the label'), findsOneWidget);
          final fields = find.byType(TextField);
          await tester.enterText(fields.at(0), 'Picnic');
          await tester.enterText(fields.at(1), '8');
          await tester.enterText(fields.at(2), '72');
          await tester.pumpAndSettle();
          expect(
            tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
            isNull,
          );
          await tap(find.byType(CheckboxListTile));
          await press('Enable sharing');
          expect(approval, {
            'label': 'Picnic',
            'date': date,
            'capacity': 8,
            'ttl_hours': 72,
          });
          expect(find.text('Replace link'), findsOneWidget);
          await press('Copy link');
          expect(copied, isTrue);
          await press('Show QR');
          expect(find.byType(QrImageView), findsOneWidget);
          await press('Close');
          await press('Refresh');
        } else {
          expect(find.byType(TextField), findsNothing);
          expect(find.text('Replace link'), findsNothing);
        }
        expect(find.text('Copy link'), findsNothing);
        expect(find.text('Show QR'), findsNothing);
        expect(find.text('Yes'), findsOneWidget);
        expect(find.text('No'), findsOneWidget);
        await press('Confirm');
        await press('Cancel');
        expect(decisions.values, everyElement('pending'));
        for (final action in ['Confirm', 'Dismiss']) {
          await press(action);
          await tap(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text(action),
            ),
          );
        }
        expect(find.text('Confirmed'), findsOneWidget);
        expect(find.text('Dismissed'), findsOneWidget);
        changed = true;
        await press('Revoke link');
        expect(find.textContaining('Action unconfirmed'), findsOneWidget);
        expect(find.text('first'), findsNothing);
        expect(revoked, isFalse);
        changed = false;
        await press('Refresh');
        await press('Revoke link');
        expect(find.textContaining('Inactive'), findsOneWidget);
        expect(writes, [if (enabled) 'POST', 'POST', 'POST', 'DELETE']);
      }, zoneValues: {apiHttpClientFactoryKey: () => MockClient(respond)});
    });
  }
  test('in-flight account change prevents a mutation', () async {
    var mutations = 0;
    final api = GroupLinksApi(
      session,
      42,
      client: MockClient((request) async {
        if (request.method != 'GET') mutations++;
        EventDataStore.instance.clear();
        return http.Response('{"public_id":"owner"}', 200);
      }),
    );
    addTearDown(api.dispose);
    await expectLater(api.revoke(), throwsStateError);
    await expectLater(api.status(), throwsStateError);
    expect(mutations, 0);
  });
}
