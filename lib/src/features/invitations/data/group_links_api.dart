import 'dart:convert';

import 'package:fiestaaa_front/src/core/api_http_client.dart';
import 'package:fiestaaa_front/src/core/api_response.dart';
import 'package:fiestaaa_front/src/core/config.dart';
import 'package:fiestaaa_front/src/core/event_data_store.dart';
import 'package:fiestaaa_front/src/features/auth/domain/session_data.dart';
import 'package:http/http.dart' as http;

typedef GroupStatus = ({
  bool active,
  String label,
  String date,
  int capacity,
  int occupied,
  DateTime expires,
});
typedef GuestReply = ({
  String id,
  String name,
  bool attending,
  String decision,
});

class GroupLinksApi {
  GroupLinksApi(this.session, this.eventId, {http.Client? client})
    : _client = client ?? createApiHttpClient();
  final SessionData session;
  final int eventId;
  final http.Client _client;
  final _generation = EventDataStore.instance.generation;
  bool _closed = false;
  void dispose() {
    _closed = true;
    _client.close();
  }

  void _checkScope() {
    if (_closed || _generation != EventDataStore.instance.generation) {
      throw StateError('Account changed');
    }
  }

  // Verify the live cookie before reading replies, disclosing the QR/link or
  // sending a mutation. The server independently checks event ownership.
  Future<void> checkAccount() async {
    _checkScope();
    final response = await _client.get(
      buildApiUri('/me'),
      headers: apiAuthHeaders(session.token),
    );
    _checkScope();
    if (response.statusCode != 200 ||
        session.publicId == null ||
        decodeJsonBody<Map<String, dynamic>>(response)['public_id'] !=
            session.publicId) {
      throw StateError('Account unavailable');
    }
  }

  Future<http.Response> _request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
    int expected = 200,
  }) async {
    await checkAccount();
    _checkScope();
    final request = http.Request(method, buildApiUri('/events/$eventId/$path'));
    request.headers.addAll(apiAuthHeaders(session.token));
    if (data != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(data);
    }
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    _checkScope();
    if (response.statusCode != expected) {
      throw apiExceptionFromResponse(
        response,
        fallbackMessage: 'group_request_failed',
      );
    }
    return response;
  }

  Future<GroupStatus?> status() async {
    try {
      final result = decodeJsonBody<Map<String, dynamic>>(
        await _request('group-link'),
      );
      return (
        active: result['active'] as bool,
        label: result['label'] as String,
        date: result['date'] as String,
        capacity: result['capacity'] as int,
        occupied: result['occupied'] as int,
        expires: DateTime.fromMillisecondsSinceEpoch(
          (result['expires_at'] as int) * 1000,
        ),
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<List<GuestReply>> replies() async {
    final results = decodeJsonBody<List<dynamic>>(
      await _request('group-responses'),
    );
    return [
      for (final item in results)
        (
          id: item['response_id'] as String,
          name: item['name'] as String,
          attending: item['attending'] as bool,
          decision: item['decision'] as String,
        ),
    ];
  }

  Future<Uri> create({
    required String label,
    required String date,
    required int capacity,
    required int hours,
  }) async {
    final response = await _request(
      'group-link',
      method: 'POST',
      expected: 201,
      data: {
        'label': label,
        'date': date,
        'capacity': capacity,
        'ttl_hours': hours,
      },
    );
    final result = decodeJsonBody<Map<String, dynamic>>(response);
    final token = result['token'] as String;
    if (!RegExp(r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$')
        .hasMatch(token)) {
      throw InvalidApiResponseException();
    }
    return Uri.parse(appBaseUrl).resolve('/i').replace(fragment: token);
  }

  Future<void> revoke() async {
    await _request('group-link', method: 'DELETE', expected: 204);
  }

  Future<void> review(GuestReply reply, {required bool confirm}) async {
    await _request(
      'group-responses/${Uri.encodeComponent(reply.id)}/review',
      method: 'POST',
      expected: 204,
      data: {'decision': confirm ? 'confirmed' : 'dismissed'},
    );
  }
}
