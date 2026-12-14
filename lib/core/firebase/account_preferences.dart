/// Device preferences have fixed value types. Reject invalid local writes and
/// ignore corrupt/obsolete remote values instead of poisoning device settings.
class AccountPreferences {
  static const keys = {
    'name',
    'language',
    'explanationLanguage',
    'exam',
    'level',
    'fieldId',
    'examDate',
    'goal',
    'furigana',
    'translations',
    'romaji',
    'theme',
    'country',
    'analytics',
  };

  static Map<String, dynamic> sanitize(Map settings, {bool strict = false}) {
    final result = <String, dynamic>{};
    for (final entry in settings.entries) {
      if (!keys.contains(entry.key)) continue;
      final key = entry.key.toString(), value = entry.value;
      final valid = switch (key) {
        'translations' || 'romaji' || 'analytics' => value is bool,
        'goal' => value is int && value >= 1 && value <= 1440,
        'name' =>
          value is String && value.trim().isNotEmpty && value.length <= 80,
        'language' || 'explanationLanguage' =>
          value is String && {'en', 'ja', 'ne', 'hi'}.contains(value),
        'exam' =>
          value is String && {'jlpt', 'jpt', 'jft', 'ssw'}.contains(value),
        'theme' =>
          value is String && {'System', 'Light', 'Dark'}.contains(value),
        'furigana' =>
          value is String &&
              {'Always', 'Learning mode', 'Never'}.contains(value),
        'examDate' =>
          value is String &&
              value.length <= 40 &&
              (value.isEmpty || DateTime.tryParse(value) != null),
        'level' => value is String && value.length <= 40,
        'fieldId' => value is String && value.length <= 160,
        'country' => value is String && value.length <= 120,
        _ => false,
      };
      if (valid) {
        result[key] = value;
      } else if (strict) {
        throw StateError('Invalid value for the $key preference.');
      }
    }
    return result;
  }
}
