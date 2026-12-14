import 'package:cloud_firestore/cloud_firestore.dart';

import 'jpt_models.dart';

abstract interface class JptRepository {
  Future<List<JptLevel>> loadLevels();
  Future<List<JptQuestion>> loadQuestions(String level);
  Future<String> resolveMediaUrl(String path);
}

/// Safe display text; raw SDK exceptions may expose internal request details.
class JptLoadException implements Exception {
  const JptLoadException(this.message);
  final String message;

  @override
  String toString() => message;
}

class FirebaseJptRepository implements JptRepository {
  FirebaseJptRepository({
    this.firestore,
    this.mediaBaseUrl = 'https://michi-jpt-media-20261013.web.app',
  });

  static const _timeout = Duration(seconds: 20);
  final FirebaseFirestore? firestore;
  final String mediaBaseUrl;

  FirebaseFirestore get _database => firestore ?? FirebaseFirestore.instance;

  @override
  Future<List<JptLevel>> loadLevels() async {
    try {
      final snapshot = await _database
          .collection('jpt_levels')
          .where('isActive', isEqualTo: true)
          .get(const GetOptions(source: Source.server))
          .timeout(_timeout);
      final levels = snapshot.docs
          .map((doc) => JptLevel.fromJson(doc.data(), id: doc.id))
          .where((level) => level.isActive)
          .toList();
      final ids = levels.map((level) => level.level).toSet();
      if (ids.length != levels.length || !ids.containsAll(JptConfig.levels)) {
        throw const JptLoadException(
          'JPT levels are not ready yet. Please try again shortly.',
        );
      }
      levels.sort(
        (a, b) => JptConfig.levels
            .indexOf(a.level)
            .compareTo(JptConfig.levels.indexOf(b.level)),
      );
      return List<JptLevel>.unmodifiable(levels);
    } on JptLoadException {
      rethrow;
    } on JptValidationException {
      throw const JptLoadException(
        'JPT content could not be verified. Please try again later.',
      );
    } catch (_) {
      throw const JptLoadException(
        'JPT needs an internet connection. Check your connection and try again.',
      );
    }
  }

  @override
  Future<List<JptQuestion>> loadQuestions(String level) async {
    JptConfig.validateLevel(level);
    try {
      final snapshot = await _database
          .collection('jpt_questions')
          .where('isActive', isEqualTo: true)
          .where('level', isEqualTo: level)
          .get(const GetOptions(source: Source.server))
          .timeout(_timeout);
      final questions = snapshot.docs
          .map((doc) => JptQuestion.fromJson(doc.data(), id: doc.id))
          .where((question) => question.isActive)
          .toList();
      validateJptQuestions(questions, level: level);
      if (questions.isEmpty) {
        throw const JptLoadException(
          'Questions for this level are coming soon.',
        );
      }
      return List<JptQuestion>.unmodifiable(questions);
    } on JptLoadException {
      rethrow;
    } on JptValidationException {
      throw const JptLoadException(
        'JPT questions could not be verified. Please try again later.',
      );
    } catch (_) {
      throw const JptLoadException(
        'Questions could not load. Check your internet connection and retry.',
      );
    }
  }

  @override
  Future<String> resolveMediaUrl(String path) async {
    final value = path.trim();
    final supplied = Uri.tryParse(value);
    if (supplied == null || value.isEmpty) {
      throw const JptLoadException('This media file is not available.');
    }
    if (supplied.hasScheme) {
      if (supplied.scheme != 'https' ||
          supplied.host.isEmpty ||
          supplied.userInfo.isNotEmpty) {
        throw const JptLoadException('This media address is not supported.');
      }
      return supplied.toString();
    }
    // Only the published JPT subtree is valid for relative Hosting media.
    final relative = value.startsWith('/') ? value : '/$value';
    // Uri.parse normalizes dot segments, so inspect the original decoded input
    // before resolution can turn /jpt/../private_source into another subtree.
    final String decodedPath;
    try {
      decodedPath = Uri.decodeComponent(relative);
    } on FormatException {
      throw const JptLoadException('This media address is not supported.');
    }
    final segments = decodedPath.split('/');
    if (!decodedPath.startsWith('/jpt/') ||
        segments.any((segment) => segment == '..' || segment == '.') ||
        supplied.hasAuthority ||
        supplied.hasQuery ||
        supplied.hasFragment ||
        decodedPath.contains('\\')) {
      throw const JptLoadException('This media address is not supported.');
    }
    final base = Uri.tryParse(mediaBaseUrl);
    if (base == null ||
        base.scheme != 'https' ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty) {
      throw const JptLoadException('JPT media hosting is not available.');
    }
    return base.resolve(relative).toString();
  }
}
