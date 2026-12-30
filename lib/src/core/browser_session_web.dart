import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Cookie changes affect every tab. An opaque generation contains no identity
/// and never authenticates a request. Recheck /me on foreground transitions.
class BrowserSession {
  static const _key = 'fiestaaa_session_generation';
  static String? _generation;
  static Future<bool> Function()? _verify;
  static Future<bool>? _checking;
  static bool _needsCheck = false;
  static bool _reloading = false;

  static final _onStorage = ((web.Event _) {
    _current();
  }).toJS;
  static final _onVisibility = ((web.Event _) {
    _needsCheck = true;
    if (!web.document.hidden) unawaited(allowWrite());
  }).toJS;

  static void bind(Future<bool> Function() verify, {required bool fresh}) {
    if (fresh || generation == null) {
      web.window.localStorage.setItem(_key, web.window.crypto.randomUUID());
    }
    _generation = generation;
    _verify = verify;
    _checking = null;
    _needsCheck = false;
    web.window.addEventListener('storage', _onStorage);
    web.document.addEventListener('visibilitychange', _onVisibility);
  }

  static String? get generation => web.window.localStorage.getItem(_key);

  static void clear() {
    if (_verify == null || _generation == generation) {
      web.window.localStorage.removeItem(_key);
    }
    detach();
  }

  static void detach() {
    web.window.removeEventListener('storage', _onStorage);
    web.document.removeEventListener('visibilitychange', _onVisibility);
    _verify = null;
    _checking = null;
    _needsCheck = false;
  }

  static bool stillCurrent(String? expected) {
    if (_reloading) return false;
    return expected == generation || _discardTab();
  }

  static bool _current() => _verify == null || stillCurrent(_generation);

  static bool _discardTab() {
    _reloading = true;
    final storage = web.window.sessionStorage;
    for (final key in [
      'cookie_session',
      'pending_share_token',
      'pending_verification_token',
    ]) {
      storage.removeItem('fiestaaa_$key');
    }
    web.window.location.replace('/');
    return false;
  }

  static Future<bool> allowWrite() async {
    if (!_current()) return false;
    final verify = _verify;
    if (verify == null || !_needsCheck) return true;
    try {
      final current = await (_checking ??= verify());
      if (_verify != verify || !_current()) return false;
      if (!current) return _discardTab();
      _needsCheck = false;
      return true;
    } catch (_) {
      // Keep writes blocked until a subsequent cookie check succeeds.
      return false;
    } finally {
      if (_verify == verify) _checking = null;
    }
  }
}
