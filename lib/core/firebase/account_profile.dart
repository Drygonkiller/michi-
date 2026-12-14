import 'account_preferences.dart';

/// Provider names can exceed the Firestore profile limit. Keep valid Unicode
/// code points intact when applying the same limit to every profile write.
String boundedProfileDisplayName(String? value) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return 'Learner';
  return String.fromCharCodes(name.runes.take(80));
}

/// Used only when a Google learner has no cloud profile yet. Device-only keys,
/// authentication state and obsolete settings never become cloud preferences.
Map<String, dynamic> initialGoogleProfileFields({
  required String? displayName,
  required Map devicePreferences,
}) => {
  'displayName': boundedProfileDisplayName(displayName),
  'settings': AccountPreferences.sanitize(devicePreferences),
};
