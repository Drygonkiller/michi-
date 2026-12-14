import 'package:flutter/foundation.dart';

enum FirebaseConfigurationSource { nativeResources, dartDefines, unavailable }

/// Selects client setup without accessing a plugin, a file or a remote service.
/// Android/iOS SDKs can read the owner's bundled native registration files.
class FirebaseClientConfiguration {
  const FirebaseClientConfiguration({
    this.apiKey = '',
    this.appId = '',
    this.projectId = '',
    this.messagingSenderId = '',
    this.storageBucket = '',
    this.authDomain = '',
    this.iosBundleId = '',
    this.recaptchaSiteKey = '',
  });

  static const environment = FirebaseClientConfiguration(
    apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_APP_ID'),
    projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
    messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    storageBucket: String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
    authDomain: String.fromEnvironment('FIREBASE_AUTH_DOMAIN'),
    iosBundleId: String.fromEnvironment('FIREBASE_IOS_BUNDLE_ID'),
    recaptchaSiteKey: String.fromEnvironment('FIREBASE_RECAPTCHA_SITE_KEY'),
  );

  final String apiKey;
  final String appId;
  final String projectId;
  final String messagingSenderId;
  final String storageBucket;
  final String authDomain;
  final String iosBundleId;
  final String recaptchaSiteKey;

  bool get hasRequiredDefines => [
    apiKey,
    appId,
    projectId,
    messagingSenderId,
  ].every((value) => value.trim().isNotEmpty);

  bool get hasAnyFirebaseDefines => [
    apiKey,
    appId,
    projectId,
    messagingSenderId,
    storageBucket,
    authDomain,
    iosBundleId,
  ].any((value) => value.trim().isNotEmpty);

  FirebaseConfigurationSource source({
    required bool isWeb,
    required TargetPlatform platform,
  }) {
    if (hasRequiredDefines) return FirebaseConfigurationSource.dartDefines;
    if (hasAnyFirebaseDefines) return FirebaseConfigurationSource.unavailable;
    if (!isWeb &&
        (platform == TargetPlatform.android ||
            platform == TargetPlatform.iOS)) {
      return FirebaseConfigurationSource.nativeResources;
    }
    return FirebaseConfigurationSource.unavailable;
  }

  String? configurationError({
    required bool isWeb,
    required TargetPlatform platform,
  }) {
    final selected = source(isWeb: isWeb, platform: platform);
    if (selected == FirebaseConfigurationSource.unavailable) {
      return hasAnyFirebaseDefines
          ? 'Firebase configuration is incomplete. Supply the API key, app ID, project ID and messaging sender ID together.'
          : 'Cloud features are not configured. Guest study and downloaded lessons remain available.';
    }
    if (isWeb && recaptchaSiteKey.trim().isEmpty) {
      return 'Web App Check requires FIREBASE_RECAPTCHA_SITE_KEY for your registered web app.';
    }
    return null;
  }

  static bool useNativeDebugAppCheck({
    required bool requested,
    required bool debugBuild,
    required bool isWeb,
  }) => requested && debugBuild && !isWeb;
}
