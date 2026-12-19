import 'package:firebase_core/firebase_core.dart';

/// FR-G18: the Firebase Android app's client config, passed at build time:
///
///   flutter build appbundle --dart-define-from-file=firebase.json
///
/// `firebase.json` (git-ignored; CI writes it from the FIREBASE_* Actions
/// secrets, the private salman1237/triptel-secrets repo has a copy) holds
/// FIREBASE_API_KEY, FIREBASE_APP_ID, FIREBASE_SENDER_ID, FIREBASE_PROJECT_ID
/// -- the same four values google-services.json carries. No Gradle
/// google-services plugin: a build without them simply has push turned off
/// (the in-app inbox still works), instead of failing to compile.
class FirebaseConfig {
  const FirebaseConfig._();

  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

  /// Null when this build has no Firebase config (push disabled).
  static FirebaseOptions? get options => optionsFrom(
        apiKey: apiKey,
        appId: appId,
        senderId: senderId,
        projectId: projectId,
      );

  static FirebaseOptions? optionsFrom({
    required String apiKey,
    required String appId,
    required String senderId,
    required String projectId,
  }) {
    if ([apiKey, appId, senderId, projectId].any((v) => v.trim().isEmpty)) {
      return null;
    }
    return FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: senderId,
      projectId: projectId,
    );
  }
}
