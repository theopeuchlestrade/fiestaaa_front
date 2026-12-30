import 'dart:convert';

import 'package:fiestaaa_front/src/core/api_response.dart';
import 'package:fiestaaa_front/src/core/api_http_client.dart';
import 'package:fiestaaa_front/src/core/config.dart';
import 'package:fiestaaa_front/src/features/auth/domain/session_data.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

export 'package:fiestaaa_front/src/core/api_response.dart' show ApiException;

enum PasswordAccess { enabled, available, unavailable }

class AuthApi {
  AuthApi({http.Client? client}) : _client = client ?? createApiHttpClient();

  final http.Client _client;

  Future<String> register({required String email}) async {
    final response = await _post('/auth/register', body: {'email': email});

    if (response.statusCode == 201) {
      final decoded = decodeJsonBody<Map<String, dynamic>>(response);
      return decoded['status'] as String? ?? 'verification_pending';
    }

    throw _apiError(response);
  }

  Future<String> verifyEmail(String token) async {
    final response = await _post('/auth/verify-email', body: {'token': token});

    if (response.statusCode == 200) {
      final decoded = decodeJsonBody<Map<String, dynamic>>(response);
      return decoded['status'] as String? ?? 'verified';
    }

    throw _apiError(response);
  }

  Future<SessionData> completeRegistration({
    required String token,
    required String password,
    String? handle,
  }) async {
    final response = await _post(
      '/auth/complete-registration',
      body: {
        'token': token,
        'password': password,
        if (handle != null && handle.trim().isNotEmpty) 'handle': handle.trim(),
      },
      includeBearerResponse: true,
    );

    if (response.statusCode == 200) {
      return _sessionFromResponse(response);
    }

    throw _apiError(response);
  }

  Future<SessionData> login({
    required String identifier,
    required String password,
  }) async {
    final response = await _post(
      '/auth/login',
      body: {'identifier': identifier, 'password': password},
      includeBearerResponse: true,
    );

    if (response.statusCode == 200) {
      return _sessionFromResponse(response, fallbackIdentifier: identifier);
    }

    throw _apiError(response);
  }

  Future<SessionData> loginWithProvider({
    required String provider,
    String? idToken,
    String? accessToken,
    String? authorizationCode,
    bool android = false,
    String? email,
    String? displayName,
  }) async {
    final trimmedIdToken = idToken?.trim();
    final trimmedAccessToken = accessToken?.trim();
    final normalizedIdToken = trimmedIdToken == null || trimmedIdToken.isEmpty
        ? null
        : trimmedIdToken;
    final normalizedAccessToken =
        trimmedAccessToken == null || trimmedAccessToken.isEmpty
        ? null
        : trimmedAccessToken;
    if (normalizedIdToken == null && normalizedAccessToken == null) {
      throw ApiException('Token OAuth manquant ou invalide');
    }

    final response = await _post(
      '/auth/oauth/$provider',
      body: {
        'idToken': ?normalizedIdToken,
        'accessToken': ?normalizedAccessToken,
        'authorizationCode': ?authorizationCode,
        if (android) 'android': true,
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        if (displayName != null && displayName.trim().isNotEmpty)
          'name': displayName.trim(),
      },
      includeBearerResponse: true,
    );

    if (response.statusCode == 200) {
      return _sessionFromResponse(response, fallbackIdentifier: email);
    }

    throw _apiError(response);
  }

  Future<PasswordAccess> passwordAccess() async {
    final response = await _client.get(buildApiUri('/me/login-methods'));
    if (response.statusCode != 200) throw _apiError(response);
    final data = decodeJsonBody<Map<String, dynamic>>(response);
    return switch ((data['password_enabled'], data['can_add_password'])) {
      (true, _) => PasswordAccess.enabled,
      (false, true) => PasswordAccess.available,
      _ => PasswordAccess.unavailable,
    };
  }

  Future<void> requestPasswordLink(String publicId) async {
    final response = await _post(
      '/me/password-link/request',
      body: {'public_id': publicId},
    );
    _expectStatus(response, 202, 'verification_requested');
  }

  Future<void> confirmPasswordLink({
    required String publicId,
    required String code,
    required String password,
  }) async {
    final response = await _post(
      '/me/password-link/confirm',
      body: {'public_id': publicId, 'code': code, 'password': password},
    );
    _expectStatus(response, 200, 'password_linked');
  }

  void _expectStatus(http.Response response, int statusCode, String status) {
    if (response.statusCode != statusCode) throw _apiError(response);
    if (decodeJsonBody<Map<String, dynamic>>(response)['status'] != status) {
      throw InvalidApiResponseException();
    }
  }

  Future<SessionData?> validateSession(String token) async {
    final response = await _client.get(
      buildApiUri('/me'),
      headers: token.isEmpty ? null : {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode == 200) {
      final decoded = decodeJsonBody<Map<String, dynamic>>(response);
      final publicId = decoded['public_id'] as String?;
      final email = decoded['email'] as String?;
      final handle = decoded['handle'] as String?;
      if (email == null || email.trim().isEmpty) {
        throw InvalidApiResponseException();
      }
      return SessionData(
        token: kIsWeb ? '' : token,
        email: email,
        handle: handle,
        publicId: publicId,
      );
    }
    if (response.statusCode == 401) {
      return null;
    }

    throw _apiError(response);
  }

  Future<http.Response> _post(
    String path, {
    required Map<String, dynamic> body,
    bool includeBearerResponse = false,
  }) {
    final headers = {
      'Content-Type': 'application/json',
      if (includeBearerResponse && !kIsWeb)
        'X-Fiestaaa-Auth-Response': 'bearer-refresh',
    };
    return _client.post(
      buildApiUri(path),
      headers: headers,
      body: jsonEncode(body),
    );
  }

  Future<void> logout({String? token, String? refreshToken}) async {
    final headers = <String, String>{};
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    await _client.post(
      buildApiUri('/auth/logout'),
      headers: {...headers, 'Content-Type': 'application/json'},
      body: jsonEncode({'refresh_token': refreshToken}),
    );
  }

  ApiException _apiError(http.Response response) {
    return apiExceptionFromResponse(
      response,
      fallbackMessage: 'Erreur inattendue',
    );
  }

  void dispose() {
    _client.close();
  }

  SessionData _sessionFromResponse(
    http.Response response, {
    String? fallbackIdentifier,
  }) {
    final decoded = decodeJsonBody<Map<String, dynamic>>(response);
    final token = decoded['token'] as String?;
    final publicId = decoded['public_id'] as String?;
    final email = decoded['email'] as String? ?? fallbackIdentifier;
    final handle = decoded['handle'] as String?;
    final resolvedToken = kIsWeb ? '' : token;
    if ((resolvedToken == null || resolvedToken.isEmpty) && !kIsWeb ||
        email == null ||
        email.isEmpty) {
      throw ApiException(
        'Réponse invalide du serveur',
        statusCode: response.statusCode,
      );
    }
    return SessionData(
      token: resolvedToken ?? '',
      refreshToken: kIsWeb ? null : decoded['refresh_token'] as String?,
      email: email,
      handle: handle,
      publicId: publicId,
    );
  }
}
