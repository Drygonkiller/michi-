import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

bool isMichiHostedMedia(String path) {
  final uri = Uri.tryParse(path);
  return uri != null &&
      uri.scheme == 'https' &&
      const {
        'michi-jpt-media-20261013.web.app',
        'michi-jpt-media-20261013.firebaseapp.com',
      }.contains(uri.host) &&
      uri.userInfo.isEmpty &&
      uri.path.startsWith('/jpt/') &&
      !path.contains('..') &&
      !path.contains('\\');
}

/// The free JPT Hosting site serves only original, public study media. Keep
/// downloads bounded just like the existing Storage-backed media cache.
Future<Uint8List> fetchMichiHostedMedia(
  String path, {
  http.Client? client,
  int maximumBytes = 32 * 1024 * 1024,
}) async {
  if (!isMichiHostedMedia(path) || maximumBytes < 1) {
    throw ArgumentError('Unsupported study media address');
  }
  final connection = client ?? http.Client();
  try {
    final response = await connection
        .send(http.Request('GET', Uri.parse(path))..followRedirects = false)
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200 ||
        (response.contentLength ?? 0) > maximumBytes) {
      throw StateError('The media file is missing or too large.');
    }
    final output = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 20),
    )) {
      if (output.length + chunk.length > maximumBytes) {
        throw StateError('The media file exceeds the download limit.');
      }
      output.add(chunk);
    }
    if (output.isEmpty) throw StateError('The media file is empty.');
    return output.takeBytes();
  } finally {
    if (client == null) connection.close();
  }
}
