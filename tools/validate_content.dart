import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import 'package:michi/core/models.dart';
import 'package:michi/features/content/content_validator.dart';

/// Run with `dart run tools/validate_content.dart <pack.json|pack.json.gz>`.
/// Gzip needs `--manifest manifest.json`; `--allow-starter` is bundled QA only.
Future<void> main(List<String> args) async {
  if (args.isEmpty || args.contains('--help')) {
    stdout.writeln(
      'Usage: dart run tools/validate_content.dart PACK '
      '[--manifest FILE] [--media-root DIRECTORY] [--report FILE] '
      '[--allow-starter]',
    );
    stdout.writeln(
      'Exit 0: no blocking errors; 1: rejected; 64: usage error. '
      'Warnings require editorial review before release.',
    );
    exitCode = args.isEmpty ? 64 : 0;
    return;
  }
  final pack = File(args.first);
  const valueFlags = {'--manifest', '--media-root', '--report'};
  for (var i = 1; i < args.length; i++) {
    if (args[i] == '--allow-starter') continue;
    if (!valueFlags.contains(args[i]) ||
        i + 1 >= args.length ||
        args[i + 1].startsWith('--')) {
      stderr.writeln('Unknown option or missing argument: ${args[i]}');
      exitCode = 64;
      return;
    }
    i++;
  }
  String? argument(String key) {
    final index = args.indexOf(key);
    if (index == -1) return null;
    if (index + 1 >= args.length || args[index + 1].startsWith('--')) {
      throw FormatException('$key requires a value');
    }
    return args[index + 1];
  }

  final errors = <String>[];
  final warnings = <String>[];
  final mediaRoot = Directory(
    argument('--media-root') ?? Directory.current.path,
  );
  final allowStarter = args.contains('--allow-starter');
  Map<String, dynamic> json = {};
  PackageManifest? manifest;
  var count = 0;
  var duplicates = 0;
  var missingExplanations = 0;
  var invalidAnswers = 0;
  try {
    final bytes = await pack.readAsBytes();
    final manifestPath = argument('--manifest');
    if (manifestPath != null) {
      manifest = PackageManifest.fromJson(
        Map<String, dynamic>.from(
          jsonDecode(await File(manifestPath).readAsString()) as Map,
        ),
      );
    }
    final compressed =
        bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b;
    if (compressed) {
      if (manifest == null) {
        throw const FormatException('Gzip requires an external --manifest');
      }
      if (bytes.length > maximumCompressedBytes) {
        throw const FormatException('Compressed pack exceeds 32 MB');
      }
      if (manifest.fileSize != bytes.length) {
        errors.add('Manifest file size mismatch');
      }
      if (manifest.checksum.toLowerCase() != sha256.convert(bytes).toString()) {
        errors.add('Manifest SHA-256 mismatch');
      }
      final output = _BoundedOutput();
      final valid = const GZipDecoder().decodeStream(
        InputMemoryStream(bytes),
        output,
        verify: true,
      );
      if (!valid) {
        throw const FormatException('Truncated or invalid gzip stream');
      }
      json = _jsonObject(jsonDecode(utf8.decode(output.getBytes())));
    } else {
      if (bytes.length > maximumExpandedBytes) {
        throw const FormatException('Expanded pack exceeds 96 MB');
      }
      json = _jsonObject(jsonDecode(utf8.decode(bytes)));
    }
    if (manifest == null && json['manifest'] is Map) {
      manifest = PackageManifest.fromJson(
        Map<String, dynamic>.from(json['manifest'] as Map),
      );
    }
    if (manifest == null) {
      throw const FormatException('Pack requires a manifest or --manifest');
    }
    final raw = json['questions'];
    if (raw is! List) throw const FormatException('Pack requires questions[]');
    count = raw.length;
    try {
      validateContentPack(json, manifest, allowStarterReview: allowStarter);
    } on ContentValidationException catch (e) {
      errors.addAll(e.errors);
    }
    final normalizedHashes = <String, String>{};
    final promptBuckets = <String, List<StudyQuestion>>{};
    for (final item in raw) {
      if (item is! Map) continue;
      try {
        final question = StudyQuestion.fromJson(
          Map<String, dynamic>.from(item),
        );
        if (question.reviewStatus == 'starter-reviewed') {
          warnings.add(
            '${question.id}: independent academic/native-speaker review is pending',
          );
        }
        for (final language in ['ja', 'en', 'ne', 'hi']) {
          if (question.explanations[language]?.trim().isNotEmpty != true) {
            warnings.add('${question.id}: missing $language explanation');
          }
        }
        for (final asset in [
          question.audioAsset,
          question.imageAsset,
        ].whereType<String>()) {
          final uri = Uri.tryParse(asset);
          if (uri?.scheme == 'https') {
            warnings.add(
              '${question.id}: verify licensed remote media availability before publication: $asset',
            );
          } else if (!File('${mediaRoot.path}${Platform.pathSeparator}$asset')
              .existsSync()) {
            errors.add('${question.id}: missing local media $asset');
          }
        }
        for (final text in question.options.map((e) => e.text)) {
          if (question.options
                  .where((e) => _normalize(e.text) == _normalize(text))
                  .length >
              1) {
            errors.add(
              '${question.id}: duplicate normalized option text: $text',
            );
            break;
          }
        }
        final identity =
            '${question.exam}/${question.level}/${question.fieldId}/${question.type}';
        final contentHash = sha256
            .convert(
              utf8.encode(
                jsonEncode([
                  identity,
                  _normalize(question.prompt),
                  _normalize(question.passage),
                  question.options.map((e) => _normalize(e.text)).toList()
                    ..sort(),
                ]),
              ),
            )
            .toString();
        final original = normalizedHashes[contentHash];
        if (original != null) {
          errors.add('${question.id}: normalized duplicate of $original');
          duplicates++;
        } else {
          normalizedHashes[contentHash] = question.id;
        }
        // Buckets bound comparison work in large packs. Candidate similarity is
        // an editorial warning; short generic instruction stems are excluded.
        final stem = _normalize(question.prompt);
        if (stem.runes.length >= 35 &&
            !{'ordering', 'matching', 'fill'}.contains(question.type)) {
          final key =
              '$identity/${stem.runes.take(12).map(String.fromCharCode).join()}';
          final candidates = promptBuckets.putIfAbsent(key, () => []);
          for (final other in candidates.take(30)) {
            if (question.passage.isNotEmpty &&
                question.passage == other.passage) {
              continue;
            }
            if (_similarity(stem, _normalize(other.prompt)) > .88) {
              warnings.add(
                '${question.id}: possible near duplicate of ${other.id}',
              );
              break;
            }
          }
          candidates.add(question);
        }
      } catch (_) {
        // The shared validator already identifies malformed field types.
      }
    }
    final seenMissing = <String>{};
    final seenAnswers = <String>{};
    for (final error in errors) {
      if (error.toLowerCase().contains('explanation')) {
        seenMissing.add(error.split(':').first);
      }
      if (RegExp('answer|option', caseSensitive: false).hasMatch(error)) {
        seenAnswers.add(error.split(':').first);
      }
      if (error.toLowerCase().contains('duplicate question')) duplicates++;
    }
    missingExplanations = seenMissing.length;
    invalidAnswers = seenAnswers.length;
  } catch (e) {
    errors.add(e.toString());
  }
  final uniqueErrors = errors.toSet().toList();
  final invalidIds = uniqueErrors.map((e) => e.split(':').first).toSet();
  final invalidCount = invalidIds
      .where((id) => !id.contains(' '))
      .length
      .clamp(0, count);
  final result = {
    'package': manifest?.title ?? pack.path,
    'questionCount': count,
    'valid': uniqueErrors.isEmpty ? count : count - invalidCount,
    'rejectedQuestions': invalidCount,
    'blockingErrors': uniqueErrors.length,
    'warningCount': warnings.length,
    'duplicateCount': duplicates,
    'missingExplanationCount': missingExplanations,
    'invalidAnswerCount': invalidAnswers,
    'publishable': uniqueErrors.isEmpty && !allowStarter && warnings.isEmpty,
    'starterQAOnly': allowStarter,
    'errors': uniqueErrors,
    'warnings': warnings,
  };
  final report = const JsonEncoder.withIndent('  ').convert(result);
  final reportPath = argument('--report');
  if (reportPath != null) await File(reportPath).writeAsString('$report\n');
  stdout.writeln('Package: ${result['package']}');
  stdout.writeln(
    'Questions: $count | Valid: ${result['valid']} | Blocking errors: ${uniqueErrors.length} | Warnings: ${warnings.length}',
  );
  for (final error in uniqueErrors.take(20)) {
    stdout.writeln('ERROR: $error');
  }
  if (warnings.isNotEmpty) {
    stdout.writeln(
      'Review warnings are saved in the JSON report. Starter QA is not publishing approval.',
    );
  }
  exitCode = uniqueErrors.isEmpty ? 0 : 1;
}

Map<String, dynamic> _jsonObject(dynamic value) {
  if (value is List) return {'questions': value};
  if (value is Map) return Map<String, dynamic>.from(value);
  throw const FormatException('Expected JSON object or question array');
}

String _normalize(String value) => value.toLowerCase().trim().replaceAll(
  RegExp(r'[\s\u3000、。？！!?.,「」『』（）()]+'),
  '',
);

double _similarity(String a, String b) {
  Set<String> grams(String input) {
    final r = input.runes.toList();
    return {
      for (var i = 0; i + 2 < r.length; i++)
        String.fromCharCodes(r.sublist(i, i + 3)),
    };
  }

  final x = grams(a), y = grams(b);
  final union = x.union(y).length;
  return union == 0 ? 0 : x.intersection(y).length / union;
}

class _BoundedOutput extends OutputMemoryStream {
  void _check(int count) {
    if (length + count > maximumExpandedBytes) {
      throw const FormatException('Expanded pack exceeds 96 MB');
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
