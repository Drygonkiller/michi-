import 'dart:io';
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

Future<String?> loadCachedAudio(
  AudioPlayer player,
  Uint8List bytes,
  String mime,
) async {
  final folder = await getTemporaryDirectory();
  final extension = switch (mime) {
    'audio/wav' => 'wav',
    'audio/ogg' => 'ogg',
    'audio/mp4' => 'm4a',
    _ => 'mp3',
  };
  final directory = await folder.createTemp('michi_audio_');
  final file = File('${directory.path}/recording.$extension');
  try {
    await file.writeAsBytes(bytes, flush: true);
    await player.setFilePath(file.path);
    return file.path;
  } catch (_) {
    if (await file.exists()) await file.delete();
    await directory.delete();
    rethrow;
  }
}

Future<void> removeCachedAudio(String? path) async {
  if (path == null) return;
  final file = File(path);
  if (await file.exists()) await file.delete();
  final directory = file.parent;
  if (directory.uri.pathSegments
          .where((e) => e.isNotEmpty)
          .last
          .startsWith('michi_audio_') &&
      await directory.exists()) {
    await directory.delete();
  }
}
