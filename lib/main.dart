import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:fiestaaa_front/firebase_options.dart';
import 'package:fiestaaa_front/src/app.dart';
import 'package:fiestaaa_front/src/core/config.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:timezone/data/latest.dart' as tz;

Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

Future<T> _timedStartup<T>(String label, Future<T> Function() action) async {
  final watch = Stopwatch()..start();
  try {
    return await action();
  } finally {
    debugPrint('Fiestaaa startup $label: ${watch.elapsedMilliseconds}ms');
  }
}

Future<void> _bootstrap() async {
  final startupWatch = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  tz.initializeTimeZones();
  // Web messaging initializes Firebase only when a session needs push.
  if (!kIsWeb) {
    try {
      await _timedStartup(
        'Firebase.initializeApp',
        () => Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        ),
      );
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );
    } catch (error) {
      debugPrint('Fiestaaa startup Firebase initialization failed: $error');
    }
  }
  try {
    await _timedStartup(
      'initializeDateFormatting',
      () => initializeDateFormatting(),
    );
  } catch (error) {
    debugPrint('Fiestaaa startup initializeDateFormatting failed: $error');
  }
  runApp(const FiestaaaApp());
  if (kIsWeb) {
    // Expose semantic controls without requiring the hidden opt-in button.
    WidgetsBinding.instance.ensureSemantics();
  }
  WidgetsBinding.instance.addPostFrameCallback((_) {
    debugPrint(
      'Fiestaaa startup first frame scheduled after '
      '${startupWatch.elapsedMilliseconds}ms',
    );
  });
}

Future<void> main() async {
  if (sentryDsn.isEmpty) {
    await _bootstrap();
    return;
  }

  await SentryFlutter.init(configureSentry, appRunner: _bootstrap);
}

@visibleForTesting
void configureSentry(SentryFlutterOptions options) {
  options.dsn = sentryDsn;
  options.environment = sentryEnvironment;
  if (sentryRelease.isNotEmpty) {
    options.release = sentryRelease;
  }
  options.tracesSampleRate = sentryTracesSampleRate;
  options.traceLifecycle = SentryTraceLifecycle.static;
  options.sendDefaultPii = false;
}
