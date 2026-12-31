import 'dart:async';
import 'dart:js_interop';

import 'package:fiestaaa_front/src/features/auth/data/auth_api.dart';
import 'package:fiestaaa_front/src/features/beta_pages.dart';
import 'package:fiestaaa_front/src/features/notifications/data/notifications_api.dart';
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'firebase_messaging_support.dart';

@JS('fiestaaaReminders')
external _Reminders? get _reminders;

extension type _Reminders(JSObject _) implements JSObject {
  external JSPromise<JSAny?> bind(
    String owner,
    bool enabled,
    String vapid,
    JSFunction initialize,
    JSFunction verify,
    JSFunction send,
    JSFunction changed,
    JSFunction navigate,
  );
  external JSPromise<JSAny?> enable();
  external JSPromise<JSAny?> disable();
  external JSPromise<JSAny?> logout();
}

const _enabled = bool.fromEnvironment('FIESTAAA_WEB_PUSH_ENABLED');
final _status = ValueNotifier(('hidden', false));
final _api = NotificationsApi();

Future<String> _send(String fid, String previous, String binding) async {
  try {
    if (binding.isEmpty) {
      await _api.deleteDevice(authToken: '', token: fid);
    } else if (previous.isEmpty) {
      await _api.registerDevice(
        authToken: '',
        token: fid,
        platform: 'web',
        webBinding: binding,
      );
    } else {
      await _api.refreshDevice(
        authToken: '',
        oldToken: previous,
        newToken: fid,
        platform: 'web',
        webBinding: binding,
      );
    }
    return 'ok';
  } on ApiException catch (error) {
    return switch (error.statusCode) {
      403 => 'conflict',
      503 => 'unavailable',
      _ => 'error',
    };
  } catch (_) {
    return 'error';
  }
}

Future<void> bind(String? owner, void Function(String, int?) navigate) async {
  final bridge = _reminders;
  if (bridge == null || owner == null || owner.isEmpty) return;
  await _run(
    bridge.bind(
      owner,
      _enabled,
      fcmWebVapidKey,
      (() => isFirebaseMessagingSupported()
              .then((supported) => supported.toJS)
              .toJS)
          .toJS,
      ((
        String event,
      ) => _api.verifyWeb(owner, event).then((value) => value.toJS).toJS).toJS,
      ((String fid, String previous, String binding) => _send(
        fid,
        previous,
        binding,
      ).then((status) => status.toJS).toJS).toJS,
      ((String status, bool enrolled) {
        _status.value = (status, enrolled);
      }).toJS,
      ((String destination, String event) => navigate(
        destination,
        int.tryParse(event),
      )).toJS,
    ),
  );
}

Future<void> _run(JSPromise<JSAny?>? task, {bool logout = false}) async {
  try {
    await task?.toDart.timeout(Duration(seconds: logout ? 4 : 20));
  } catch (_) {
    if (!logout) _status.value = ('error', _status.value.$2);
  }
}

Future<void> logout() async {
  _status.value = ('hidden', false);
  await _run(_reminders?.logout(), logout: true);
}

List<Widget> reminderPreferences() => [
  ValueListenableBuilder(
    valueListenable: _status,
    builder: (context, value, _) {
      final (status, subscribed) = value;
      if (status == 'hidden') return const SizedBox.shrink();
      String text(String fr, String en) => betaText(context, fr, en);
      final description = switch (status) {
        'install' => text(
          'Ouvrez Fiestaaa depuis l’écran d’accueil.',
          'Open Fiestaaa from your Home Screen.',
        ),
        'unsupported' => text(
          'Navigateur incompatible.',
          'Browser not supported.',
        ),
        'denied' => text(
          'Autorisez les notifications dans les réglages du navigateur.',
          'Allow notifications in browser settings.',
        ),
        'busy' => text('Mise à jour…', 'Updating…'),
        'active' => text(
          'Activés sur cet appareil.',
          'Enabled on this device.',
        ),
        'existing' => text(
          'Nouvelles inscriptions désactivées. Votre abonnement reste actif.',
          'New subscriptions disabled. Your existing subscription remains active.',
        ),
        'legacy' => text(
          'Ancien abonnement en pause. Désactivez-le si nécessaire.',
          'Previous subscription paused. Turn it off if needed.',
        ),
        'conflict' => text(
          'Ce navigateur est lié à un autre compte. Revenez au compte initial pour désactiver les rappels ou utilisez un autre profil de navigateur.',
          'Browser linked to another account. Disable reminders in the original account or use a different browser profile.',
        ),
        'unavailable' => text(
          'Service de rappels indisponible.',
          'Reminder service unavailable.',
        ),
        'off' => text(
          'Recevoir les rappels sur cet appareil.',
          'Get reminders on this device.',
        ),
        'revokeError' => text(
          'Arrêt local effectué. Réessayez la désactivation du service.',
          'Stopped locally. Retry removal from the service.',
        ),
        _ => text(
          'Activation à vérifier. Réessayez.',
          'Activation not confirmed. Try again.',
        ),
      };
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.notifications_outlined),
        title: Text(text('Rappels web', 'Web reminders')),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(description),
            Text(
              text(
                'Les invitations par e-mail restent disponibles.',
                'Email invitations remain available.',
              ),
            ),
            Wrap(
              children: [
                if (_enabled &&
                    const {
                      'off',
                      'legacy',
                      'unavailable',
                      'error',
                    }.contains(status))
                  TextButton(
                    onPressed: () => unawaited(_run(_reminders?.enable())),
                    child: Text(
                      status == 'off' || status == 'legacy'
                          ? text('Activer', 'Enable')
                          : text('Réessayer', 'Retry'),
                    ),
                  ),
                if (subscribed && status != 'busy')
                  TextButton(
                    onPressed: () => unawaited(_run(_reminders?.disable())),
                    child: Text(text('Désactiver', 'Disable')),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  ),
];
