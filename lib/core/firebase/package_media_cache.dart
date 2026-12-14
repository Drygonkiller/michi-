import 'dart:typed_data';

import '../models.dart';

const maximumPackageMediaBytes = 192 * 1024 * 1024;
const maximumPackageMediaItemBytes = 32 * 1024 * 1024;

class PackageMediaCacheResult {
  const PackageMediaCacheResult(this.assets, this.bytes);
  final int assets;
  final int bytes;
}

/// Download each distinct remote asset before a package replaces installed
/// questions. Bundled assets are already in the application. Downloads remain
/// sequential to bound memory and storage requests on mobile connections.
Future<PackageMediaCacheResult> cachePackageMedia(
  Iterable<StudyQuestion> questions, {
  required Future<Uint8List?> Function(String path) readCached,
  required Future<void> Function(String path, Uint8List bytes) saveCached,
  required Future<Uint8List> Function(String path, int maxBytes) download,
  void Function(double progress)? onProgress,
  int maximumItemBytes = maximumPackageMediaItemBytes,
  int maximumTotalBytes = maximumPackageMediaBytes,
}) async {
  final paths = <String>{};
  final canonical = RegExp(r'^media/[a-zA-Z0-9/_\-.]+$');
  for (final question in questions) {
    for (final path in [question.imageAsset, question.audioAsset]) {
      if (path == null || path.isEmpty || path.startsWith('assets/')) continue;
      if (!canonical.hasMatch(path) || path.contains('..')) {
        throw StateError('This package contains an unsupported media path.');
      }
      paths.add(path);
    }
  }
  var total = 0, completed = 0;
  onProgress?.call(paths.isEmpty ? 1 : 0);
  for (final path in paths) {
    final cached = await readCached(path);
    final bytes = cached ?? await download(path, maximumItemBytes);
    if (bytes.isEmpty || bytes.length > maximumItemBytes) {
      throw StateError('A package media item exceeds the supported size.');
    }
    if (bytes.length > maximumTotalBytes - total) {
      throw StateError(
        'Package audio and images exceed the 192 MB offline limit.',
      );
    }
    if (cached == null) await saveCached(path, bytes);
    total += bytes.length;
    completed++;
    onProgress?.call(completed / paths.length);
  }
  return PackageMediaCacheResult(completed, total);
}
