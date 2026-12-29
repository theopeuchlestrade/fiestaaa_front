import 'package:fiestaaa_front/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

// Share initialization across concurrent session syncs and keep signed-out
// startup independent of the Firebase CDN.
final _firebaseApp = Firebase.initializeApp(
  options: DefaultFirebaseOptions.currentPlatform,
);

Future<bool> messagingSupported() async {
  try {
    await _firebaseApp;
    return await FirebaseMessaging.instance.isSupported();
  } catch (_) {
    return false;
  }
}
