import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'package:michi/core/models.dart';
import 'package:michi/features/content/content_validator.dart';

/// Produces a versioned gzip package and external manifest after validation.
Future<void> main(List<String> args) async {
  if (args.length < 2 || args.contains('--help')) {
    stdout.writeln(
      'Usage: dart run tools/content_pack.dart INPUT.json OUTPUT_DIR '
      '--id PACKAGE_ID --title TITLE --version INTEGER '
      '[--exam mixed] [--level all] [--category Mixed]',
    );
    exitCode = args.contains('--help') ? 0 : 64;
    return;
  }
  String argument(String name, [String? fallback]) {
    final i = args.indexOf(name);
    if (i < 0) {
      if (fallback != null) return fallback;
      throw FormatException('Missing $name');
    }
    if (i + 1 >= args.length || args[i + 1].startsWith('--')) {
      throw FormatException('$name requires a value');
    }
    return args[i + 1];
  }

  try {
    final input = jsonDecode(await File(args[0]).readAsString());
    final raw = input is List ? input : input['questions'];
    if (raw is! List) {
      throw const FormatException('Expected questions[] or a question array');
    }
    final id = argument('--id'), title = argument('--title');
    final version = int.parse(argument('--version'));
    final base = '$id-v$version';
    final manifest = PackageManifest(
      id: id,
      title: title,
      exam: argument('--exam', 'mixed'),
      level: argument('--level', 'all'),
      category: argument('--category', 'Mixed'),
      version: version,
      filePath: 'content/$base.json.gz',
      fileSize: 0,
      checksum: '',
      questionCount: raw.length,
    );
    validateContentPack({'questions': raw}, manifest);
    final payload = utf8.encode(jsonEncode({'questions': raw}));
    if (payload.length > maximumExpandedBytes) {
      throw const FormatException('Expanded package exceeds 96 MB');
    }
    final bytes = gzip.encode(payload);
    if (bytes.length > maximumCompressedBytes) {
      throw const FormatException('Compressed package exceeds 32 MB');
    }
    final finalManifest = {
      ...manifest.toJson(),
      'fileSize': bytes.length,
      'checksum': sha256.convert(bytes).toString(),
      'minimumAppVersion': '1.0.0',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    };
    final dir = Directory(args[1]);
    await dir.create(recursive: true);
    final content = File('${dir.path}${Platform.pathSeparator}$base.json.gz');
    final metadata = File(
      '${dir.path}${Platform.pathSeparator}$base.manifest.json',
    );
    if (content.existsSync() || metadata.existsSync()) {
      throw const FormatException(
        'A package version already exists. Choose a new version; do not overwrite a release.',
      );
    }
    await content.writeAsBytes(bytes, flush: true);
    await metadata.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(finalManifest)}\n',
      flush: true,
    );
    stdout.writeln(
      'Created ${content.path} (${bytes.length} bytes, ${raw.length} questions)',
    );
    stdout.writeln('Manifest: ${metadata.path}');
    stdout.writeln(
      'Next: run validate_content.dart against the gzip and external manifest, verify media, then upload through the authenticated admin workflow.',
    );
  } catch (e) {
    stderr.writeln('Package rejected: $e');
    exitCode = 1;
  }
}
