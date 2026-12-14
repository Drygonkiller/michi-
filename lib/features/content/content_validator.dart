import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import '../../core/models.dart';

class ContentValidationException implements Exception {
  ContentValidationException(this.errors);
  final List<String> errors;
  @override
  String toString() =>
      'Content validation failed: ${errors.take(8).join('; ')}';
}

class ValidatedPack {
  const ValidatedPack(this.manifest, this.questions);
  final PackageManifest manifest;
  final List<StudyQuestion> questions;
}

/// Keep downloadable units manageable on low-memory phones. A 100,000-question
/// library consists of multiple bounded packages, never one giant in-memory list.
const maximumCompressedBytes = 32 * 1024 * 1024;
const maximumExpandedBytes = 96 * 1024 * 1024;
const maximumQuestionsPerPack = 20000;

ValidatedPack decodeContentPack(Map<String, dynamic> args) {
  final bytes = (args['bytes'] as List).cast<int>();
  final manifest = PackageManifest.fromJson(
    Map<String, dynamic>.from(args['manifest'] as Map),
  );
  if (bytes.length > maximumCompressedBytes || bytes.length < 18) {
    throw ContentValidationException(['Invalid compressed package size']);
  }
  if (manifest.fileSize != bytes.length) {
    throw ContentValidationException(['File size does not match manifest']);
  }
  if (!RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(manifest.checksum) ||
      sha256.convert(bytes).toString() != manifest.checksum.toLowerCase()) {
    throw ContentValidationException([
      'SHA-256 checksum does not match manifest',
    ]);
  }
  if (bytes[0] != 0x1f || bytes[1] != 0x8b) {
    throw ContentValidationException(['Expected a gzip content package']);
  }
  final output = _BoundedOutput();
  final valid = const GZipDecoder().decodeStream(
    InputMemoryStream(bytes),
    output,
    verify: true,
  );
  if (!valid) {
    throw ContentValidationException(['Truncated gzip content package']);
  }
  final decoded = jsonDecode(utf8.decode(output.getBytes()));
  if (decoded is! Map) {
    throw ContentValidationException(['Expected a JSON object']);
  }
  final json = Map<String, dynamic>.from(decoded);
  if (json['manifest'] is Map) {
    final embedded = PackageManifest.fromJson(
      Map<String, dynamic>.from(json['manifest'] as Map),
    );
    if (embedded.id != manifest.id || embedded.version != manifest.version) {
      throw ContentValidationException([
        'Embedded manifest identity/version mismatch',
      ]);
    }
  }
  return validateContentPack(json, manifest);
}

ValidatedPack validateContentPack(
  Map<String, dynamic> json,
  PackageManifest manifest, {
  bool allowStarterReview = false,
}) {
  final errors = <String>[];
  if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}$').hasMatch(manifest.id)) {
    errors.add('Invalid package ID');
  }
  if (manifest.title.trim().isEmpty ||
      manifest.version < 1 ||
      !manifest.published) {
    errors.add('Package must have a title, positive version and be published');
  }
  final rawQuestions = json['questions'];
  if (rawQuestions is! List ||
      rawQuestions.isEmpty ||
      rawQuestions.length > maximumQuestionsPerPack) {
    throw ContentValidationException(['Package requires 1–20,000 questions']);
  }
  if (manifest.questionCount != rawQuestions.length) {
    errors.add('Question count does not match manifest');
  }
  final questions = <StudyQuestion>[];
  final ids = <String>{}, fingerprints = <String>{};
  for (var i = 0; i < rawQuestions.length; i++) {
    final label = 'Question ${i + 1}';
    if (rawQuestions[i] is! Map) {
      errors.add('$label: expected an object');
      continue;
    }
    try {
      final raw = Map<String, dynamic>.from(rawQuestions[i] as Map);
      for (final key in [
        'id',
        'exam',
        'category',
        'type',
        'prompt',
        'copyrightStatus',
        'reviewStatus',
      ]) {
        if (raw[key] is! String || (raw[key] as String).trim().isEmpty) {
          errors.add('$label: missing or invalid $key');
        }
      }
      if (raw['isPublished'] is! bool) {
        errors.add('$label: missing publication state');
      }
      if (raw['correctAnswers'] is! List ||
          (raw['correctAnswers'] as List).any((e) => e is! String)) {
        errors.add('$label: answers must be a string list');
      }
      for (final key in ['explanations', 'translations']) {
        if (raw[key] != null &&
            (raw[key] is! Map ||
                (raw[key] as Map).values.any((v) => v is! String))) {
          errors.add('$label: $key must contain authored text strings');
        }
      }
      if (raw['options'] is List) {
        for (final option in raw['options'] as List) {
          if (option is! Map ||
              option['id'] is! String ||
              option['text'] is! String) {
            errors.add('$label: options require string IDs and text');
          }
        }
      }
      final q = StudyQuestion.fromJson(raw);
      final prefix = '${q.id.isEmpty ? label : q.id}: ';
      void reject(String message) => errors.add('$prefix$message');
      if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,159}$').hasMatch(q.id)) {
        reject('Invalid question ID');
      }
      if (!ids.add(q.id)) reject('Duplicate question ID');
      if (!fingerprints.add(questionFingerprint(q))) {
        reject('Duplicate question content');
      }
      if (!{'jlpt', 'jpt', 'jft', 'ssw'}.contains(q.exam)) {
        reject('Unsupported exam');
      }
      if (q.exam == 'jlpt' &&
          !{'N5', 'N4', 'N3', 'N2', 'N1'}.contains(q.level)) {
        reject('JLPT requires a level from N5 to N1');
      }
      if (q.exam == 'ssw' && q.fieldId.isEmpty) {
        reject('SSW requires a field ID');
      }
      if ({'jlpt', 'jpt', 'jft', 'ssw'}.contains(manifest.exam) &&
          q.exam != manifest.exam) {
        reject('Question exam does not match package');
      }
      if ({'N5', 'N4', 'N3', 'N2', 'N1'}.contains(manifest.level) &&
          q.level != manifest.level) {
        reject('Question level does not match package');
      }
      if (q.prompt.trim().isEmpty || q.category.trim().isEmpty) {
        reject('Missing prompt/category');
      }
      if (!supportedQuestionTypes.contains(q.type)) {
        reject('Unsupported question type');
      }
      if (!{
        'original',
        'licensed',
        'public-information-derived',
      }.contains(q.copyrightStatus)) {
        reject('Content redistribution is not allowed');
      }
      if (raw['copyrightStatus'] == null) reject('Missing copyright status');
      if (q.copyrightStatus == 'licensed' && q.sourceReference.trim().isEmpty) {
        reject('Licensed content requires a license/source reference');
      }
      if (!{
            'approved',
            'published',
            if (allowStarterReview) 'starter-reviewed',
          }.contains(q.reviewStatus) ||
          !q.isPublished) {
        reject('Question must be academically approved and published');
      }
      if (q.explanations['en']?.trim().isNotEmpty != true) {
        reject('Missing English explanation');
      }
      if (q.correctAnswers.isEmpty ||
          q.correctAnswers.any((e) => e.trim().isEmpty)) {
        reject('Missing correct answer');
      }
      final optionIds = q.options.map((o) => o.id).toSet();
      if (optionIds.length != q.options.length ||
          q.options.any((o) => o.id.trim().isEmpty || o.text.trim().isEmpty)) {
        reject('Invalid/duplicate options');
      }
      if (q.type != 'fill') {
        if (q.options.length < 2 || q.options.length > 12) {
          reject('Requires 2–12 options');
        }
        if (!optionIds.containsAll(q.correctAnswers)) {
          reject('Answer references a missing option');
        }
        if (q.correctAnswers.toSet().length != q.correctAnswers.length) {
          reject('Duplicate correct answer');
        }
        if (!{'multiple', 'ordering', 'matching'}.contains(q.type) &&
            q.correctAnswers.length != 1) {
          reject('Single-answer question must have exactly one answer');
        }
        if ({'ordering', 'matching'}.contains(q.type) &&
            q.correctAnswers.length != q.options.length) {
          reject('Ordering/matching must include each option exactly once');
        }
      }
      if (q.type == 'reading' && q.passage.trim().isEmpty) {
        reject('Reading requires a passage');
      }
      if ({'audio', 'audioImage'}.contains(q.type) &&
          (q.audioAsset?.isEmpty ?? true)) {
        reject('Listening requires recorded audio');
      }
      if ({'image', 'audioImage'}.contains(q.type) &&
          (q.imageAsset?.isEmpty ?? true)) {
        reject('Image question requires an image');
      }
      for (final asset in [q.audioAsset, q.imageAsset].whereType<String>()) {
        if (!_safeMedia(asset)) reject('Unsafe media path');
      }
      if (q.estimatedTime < 1 ||
          q.estimatedTime > 7200 ||
          q.difficulty < 1 ||
          q.difficulty > 5) {
        reject('Invalid difficulty or expected duration');
      }
      if (q.prompt.length > 10000 || q.passage.length > 100000) {
        reject('Question text is too large');
      }
      questions.add(q);
    } catch (_) {
      errors.add('$label: invalid field types');
    }
  }
  if (errors.isNotEmpty) throw ContentValidationException(errors);
  return ValidatedPack(manifest, questions);
}

bool _safeMedia(String path) =>
    !path.contains('..') &&
    !path.contains('\\') &&
    (path.startsWith('assets/media/') ||
        path.startsWith('assets/images/') ||
        path.startsWith('media/') ||
        (path.startsWith('packages/') && path.contains('/media/')) ||
        (Uri.tryParse(path)?.scheme == 'https' &&
            Uri.tryParse(path)?.host.isNotEmpty == true));

String questionFingerprint(StudyQuestion q) => sha256
    .convert(
      utf8.encode(
        jsonEncode([
          q.exam,
          q.level,
          q.fieldId,
          q.category,
          q.type,
          q.prompt.trim(),
          q.passage.trim(),
          q.options.map((o) => o.text.trim()).toList(),
        ]),
      ),
    )
    .toString();

class _BoundedOutput extends OutputMemoryStream {
  void _check(int more) {
    if (length + more > maximumExpandedBytes) {
      throw ContentValidationException(['Expanded package exceeds 96 MB']);
    }
  }

  @override
  void writeByte(int value) {
    _check(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _check(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _check(stream.length);
    super.writeStream(stream);
  }
}
