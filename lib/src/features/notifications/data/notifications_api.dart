import 'dart:convert';

import 'package:fiestaaa_front/src/core/api_http_client.dart';
import 'package:fiestaaa_front/src/core/config.dart';
import 'package:http/http.dart' as http;

import 'package:fiestaaa_front/src/features/auth/data/auth_api.dart';

class NotificationsApi {
  NotificationsApi({http.Client? client})
    : _client = client ?? createApiHttpClient();

  final http.Client _client;

  // This app registers Firebase Installation IDs (FID direct-send) since
  // firebase_messaging 17; every device identifier sent here is a FID.
  static const String _identifierKind = 'fid';

  Future<void> registerDevice({
    required String authToken,
    required String token,
    required String platform,
    String? webBinding,
    String? locale,
    String? appVersion,
  }) async {
    final resp = await _client.post(
      buildApiUri('/me/devices'),
      headers: {
        'Authorization': 'Bearer $authToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'token': token,
        'kind': _identifierKind,
        'platform': platform,
        'web_binding': ?webBinding,
        'locale': ?locale,
        'app_version': ?appVersion,
      }),
    );
    if (webBinding != null) return _confirm(resp, 'saved');
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return;
    }
    throw ApiException(
      'Enregistrement du device impossible',
      statusCode: resp.statusCode,
    );
  }

  Future<void> refreshDevice({
    required String authToken,
    required String oldToken,
    required String newToken,
    required String platform,
    String? webBinding,
    String? locale,
    String? appVersion,
  }) async {
    final resp = await _client.post(
      buildApiUri('/me/devices/refresh'),
      headers: {
        'Authorization': 'Bearer $authToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'old_token': oldToken,
        'new_token': newToken,
        'kind': _identifierKind,
        'platform': platform,
        'web_binding': ?webBinding,
        'locale': ?locale,
        'app_version': ?appVersion,
      }),
    );
    if (webBinding != null) return _confirm(resp, 'refreshed');
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return;
    }
    throw ApiException(
      'Rafraîchissement du device impossible',
      statusCode: resp.statusCode,
    );
  }

  Future<void> deleteDevice({
    required String authToken,
    required String token,
  }) async {
    final resp = await _client.post(
      buildApiUri('/me/devices/revoke'),
      headers: {
        'Authorization': 'Bearer $authToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'token': token}),
    );
    if (authToken.isEmpty) return _confirm(resp, 'deleted');
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return;
    }
    throw ApiException(
      'Suppression du device impossible',
      statusCode: resp.statusCode,
    );
  }

  void _confirm(http.Response response, String expected) {
    if (response.statusCode != 200 ||
        (jsonDecode(response.body) as Map)['status'] != expected) {
      throw ApiException(
        'Device operation failed',
        statusCode: response.statusCode,
      );
    }
  }

  /// Do not trust a cached event or a previously validated browser session
  /// to authorize a notification click. The cookie may have changed.
  Future<String> verifyWeb(String owner, String eventId) async {
    final session = await _client.get(buildApiUri('/me'));
    if (session.statusCode != 200) return '';
    final data = jsonDecode(session.body) as Map;
    final exp = data['exp'];
    if (data['public_id'] != owner ||
        exp is! int ||
        exp <= DateTime.now().millisecondsSinceEpoch ~/ 1000) {
      return '';
    }
    if (eventId.isNotEmpty) {
      final id = int.tryParse(eventId);
      if (id == null || id < 1 || id > 9007199254740991) return 'home';
      final event = await _client.get(buildApiUri('/events/$id'));
      if (event.statusCode != 200) return 'home';
    }
    return exp.toString();
  }
}
