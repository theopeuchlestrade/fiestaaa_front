import 'package:fiestaaa_front/src/features/auth/domain/session_data.dart';
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

abstract class SessionStorageBackend {
  Future<void> write({required String key, String? value});
  Future<String?> read({required String key});
  Future<void> delete({required String key});
}

class SessionStorage {
  static const _publicIdKey = 'fiestaaa_public_id';
  static const _emailKey = 'fiestaaa_email';
  static const _handleKey = 'fiestaaa_handle';
  static const _cookieSessionHintKey = 'fiestaaa_cookie_session';

  static void _forgetLegacyIdentity() {
    web.window.sessionStorage.removeItem(_publicIdKey);
    web.window.sessionStorage.removeItem(_emailKey);
    web.window.sessionStorage.removeItem(_handleKey);
  }

  static Future<void> save(SessionData session) async {
    _forgetLegacyIdentity();
    web.window.sessionStorage.setItem(_cookieSessionHintKey, '1');
    web.window.localStorage.setItem(_cookieSessionHintKey, '1');
  }

  // A browser never restores an identity locally. Only /me can verify it.
  static Future<SessionData?> load() async => null;

  static Future<void> clear() async {
    _forgetLegacyIdentity();
    web.window.sessionStorage.removeItem(_cookieSessionHintKey);
    web.window.localStorage.removeItem(_cookieSessionHintKey);
  }

  static Future<bool> shouldProbeCookieSession() async {
    final tab = web.window.sessionStorage;
    if (tab.getItem(_emailKey) != null) {
      tab.setItem(_cookieSessionHintKey, '1');
    }
    _forgetLegacyIdentity();
    return tab.getItem(_cookieSessionHintKey) == '1' ||
        web.window.localStorage.getItem(_cookieSessionHintKey) == '1';
  }

  @visibleForTesting
  static void debugSetStorageBackend(SessionStorageBackend storage) {}

  @visibleForTesting
  static void debugResetStorageBackend() {}
}
