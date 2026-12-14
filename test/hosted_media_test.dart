import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:michi/core/hosted_media.dart';

const mediaUrl =
    'https://michi-jpt-media-20261013.web.app/jpt/N5/audio/test.mp3';

void main() {
  test('only the dedicated HTTPS JPT Hosting subtree is accepted', () {
    expect(isMichiHostedMedia(mediaUrl), isTrue);
    for (final path in [
      'http://michi-jpt-media-20261013.web.app/jpt/test.mp3',
      'https://other.example/jpt/test.mp3',
      'https://michi-jpt-media-20261013.web.app/private_source/test.mp3',
      'https://user:password@michi-jpt-media-20261013.web.app/jpt/test.mp3',
      'https://michi-jpt-media-20261013.web.app/jpt/../private_source/test.mp3',
    ]) {
      expect(isMichiHostedMedia(path), isFalse, reason: path);
    }
  });

  test('original media downloads retain their bytes', () async {
    final original = Uint8List.fromList([1, 2, 3, 4]);
    final client = MockClient((request) async {
      expect(request.url.toString(), mediaUrl);
      expect(request.followRedirects, isFalse);
      return http.Response.bytes(original, 200);
    });
    addTearDown(client.close);
    expect(await fetchMichiHostedMedia(mediaUrl, client: client), original);
  });

  test(
    '404, redirects and empty responses produce recoverable errors',
    () async {
      for (final status in [404, 302, 200]) {
        final client = MockClient((_) async => http.Response('', status));
        try {
          await expectLater(
            fetchMichiHostedMedia(mediaUrl, client: client),
            throwsStateError,
          );
        } finally {
          client.close();
        }
      }
    },
  );

  test('oversized bodies are rejected before caching', () async {
    final client = MockClient((_) async => http.Response.bytes([1, 2, 3], 200));
    addTearDown(client.close);
    await expectLater(
      fetchMichiHostedMedia(mediaUrl, client: client, maximumBytes: 2),
      throwsStateError,
    );
  });

  test('a stream cannot bypass the limit by omitting content-length', () async {
    final client = MockClient.streaming(
      (_, _) async => http.StreamedResponse(
        Stream<List<int>>.fromIterable([
          [1, 2],
          [3, 4],
        ]),
        200,
      ),
    );
    addTearDown(client.close);
    await expectLater(
      fetchMichiHostedMedia(mediaUrl, client: client, maximumBytes: 3),
      throwsStateError,
    );
  });
}
