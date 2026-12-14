import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

Future<String?> loadCachedAudio(
  AudioPlayer player,
  Uint8List bytes,
  String mime,
) async {
  await player.setUrl(Uri.dataFromBytes(bytes, mimeType: mime).toString());
  return null;
}

Future<void> removeCachedAudio(String? path) async {}
