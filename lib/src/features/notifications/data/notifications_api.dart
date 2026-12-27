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
        'locale': ?locale,
        'app_version': ?appVersion,
      }),
    );
    if (resp.statusCode >= 200 && resp.statusCode < 300) return;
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
        'locale': ?locale,
        'app_version': ?appVersion,
      }),
    );
    if (resp.statusCode >= 200 && resp.statusCode < 300) return;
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
    if (resp.statusCode >= 200 && resp.statusCode < 300) return;
    throw ApiException(
      'Suppression du device impossible',
      statusCode: resp.statusCode,
    );
  }
}
