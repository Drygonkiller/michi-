import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/firebase/account_operation_queue.dart';
import 'package:michi/core/firebase/account_preferences.dart';
import 'package:michi/core/firebase/firebase_configuration.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/core/firebase/package_media_cache.dart';
import 'package:michi/core/models.dart';
import 'package:michi/core/study_repository.dart';

StudyQuestion mediaQuestion({String? image, String? audio}) => StudyQuestion(
  id: 'test-media',
  exam: 'jlpt',
  category: 'vocabulary',
  type: 'single',
  prompt: 'Original test question',
  correctAnswers: const ['a'],
  imageAsset: image,
  audioAsset: audio,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const empty = FirebaseClientConfiguration();
  const complete = FirebaseClientConfiguration(
    apiKey: 'test-client-key',
    appId: 'test-app',
    projectId: 'demo-michi',
    messagingSenderId: 'test-sender',
  );
  test('native registrations are attempted without Dart defines on phones', () {
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      expect(
        empty.source(isWeb: false, platform: platform),
        FirebaseConfigurationSource.nativeResources,
      );
      expect(
        empty.configurationError(isWeb: false, platform: platform),
        isNull,
      );
    }
  });
  test('web requires explicit app registration and App Check site key', () {
    expect(
      empty.source(isWeb: true, platform: TargetPlatform.android),
      FirebaseConfigurationSource.unavailable,
    );
    expect(
      complete.configurationError(
        isWeb: true,
        platform: TargetPlatform.windows,
      ),
      contains('RECAPTCHA_SITE_KEY'),
    );
    const web = FirebaseClientConfiguration(
      apiKey: 'key',
      appId: 'app',
      projectId: 'project',
      messagingSenderId: 'sender',
      recaptchaSiteKey: 'registered-site',
    );
    expect(
      web.configurationError(isWeb: true, platform: TargetPlatform.windows),
      isNull,
    );
  });
  test('partial defines are rejected instead of silently selecting another project', () {
    for (final config in [
      const FirebaseClientConfiguration(apiKey: 'one-field'),
      const FirebaseClientConfiguration(storageBucket: 'bucket-only'),
      const FirebaseClientConfiguration(apiKey: ' ', appId: 'app'),
    ]) {
      expect(
        config.source(isWeb: false, platform: TargetPlatform.android),
        FirebaseConfigurationSource.unavailable,
      );
      expect(
        config.configurationError(
          isWeb: false,
          platform: TargetPlatform.android,
        ),
        contains('incomplete'),
      );
    }
    expect(
      complete.source(isWeb: false, platform: TargetPlatform.android),
      FirebaseConfigurationSource.dartDefines,
    );
  });
  test(
    'absent native Firebase plugin preserves guest mode with a setup message',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final repo = StudyRepository(
        database: StudyDatabase.forTesting(NativeDatabase.memory()),
      );
      try {
        final gateway = FirebaseGateway(repo);
        await gateway.initialize();
        expect(gateway.configured, isFalse);
        expect(gateway.user, isNull);
        expect(gateway.initializationError, contains('Native Firebase setup'));
        expect(gateway.initializationError, contains('Guest study'));
      } finally {
        debugDefaultTargetPlatformOverride = null;
        await repo.close();
      }
    },
  );
  test('debug App Check requires an explicit native debug build', () {
    for (final requested in [false, true]) {
      for (final debugBuild in [false, true]) {
        for (final isWeb in [false, true]) {
          expect(
            FirebaseClientConfiguration.useNativeDebugAppCheck(
              requested: requested,
              debugBuild: debugBuild,
              isWeb: isWeb,
            ),
            requested && debugBuild && !isWeb,
          );
        }
      }
    }
  });
  test('logout waits for an active local merge and clears before another account syncs', () async {
    final queue = AccountOperationQueue();
    final merging = Completer<void>();
    final privateRecords = <String>[];
    final first = queue.run(() async {
      await merging.future;
      privateRecords.add('first-account-private-note');
    });
    final logout = queue.run(() async {
      privateRecords.clear();
    });
    final next = queue.run(() async {
      privateRecords.add('second-account-note');
    });
    await Future<void>.delayed(Duration.zero);
    expect(privateRecords, isEmpty);
    merging.complete();
    await Future.wait([first, logout, next]);
    expect(privateRecords, ['second-account-note']);
  });
  test('failed cloud operations do not prevent later logout cleanup', () async {
    final queue = AccountOperationQueue();
    final failed = queue.run<void>(() async {
      throw StateError('offline');
    });
    final failure = expectLater(failed, throwsStateError);
    var cleared = false;
    final cleanup = queue.run(() async {
      cleared = true;
    });
    await failure;
    await cleanup;
    expect(cleared, isTrue);
  });
  test(
    'a timed-out cloud write cannot merge private data after logout',
    () async {
      final queue = AccountOperationQueue();
      final pendingCloud = Completer<void>();
      final privateRecords = <String>['existing-account-note'];
      final upload = queue.run(() async {
        await pendingCloud.future.timeout(const Duration(milliseconds: 5));
        privateRecords.add('late-account-merge');
      });
      final failure = expectLater(upload, throwsA(isA<TimeoutException>()));
      final logout = queue.run(() async {
        privateRecords.clear();
      });
      await failure;
      await logout;
      pendingCloud.complete();
      await Future<void>.delayed(Duration.zero);
      expect(privateRecords, isEmpty);
    },
  );
  test('remote preferences discard corrupt types and protected fields', () {
    expect(
      AccountPreferences.sanitize({
        'goal': '20',
        'analytics': 'false',
        'theme': {'wrong': true},
        'language': 'ja',
        'translations': true,
        'admin': true,
      }),
      {'language': 'ja', 'translations': true},
    );
    expect(
      () => AccountPreferences.sanitize({'goal': -1}, strict: true),
      throwsStateError,
    );
    expect(
      AccountPreferences.sanitize({
        'goal': 20,
        'analytics': false,
      }, strict: true),
      {'goal': 20, 'analytics': false},
    );
  });
  test(
    'media caching skips bundled assets and downloads each remote path once',
    () async {
      final cache = <String, Uint8List>{
        'media/pack/existing.mp3': Uint8List(4),
      };
      final downloaded = <String>[];
      final progress = <double>[];
      final result = await cachePackageMedia(
        [
          mediaQuestion(
            image: 'media/pack/photo.png',
            audio: 'media/pack/existing.mp3',
          ),
          mediaQuestion(
            image: 'media/pack/photo.png',
            audio: 'assets/media/bundled.wav',
          ),
        ],
        readCached: (path) async => cache[path],
        saveCached: (path, bytes) async {
          cache[path] = bytes;
        },
        download: (path, maxBytes) async {
          downloaded.add(path);
          return Uint8List(3);
        },
        onProgress: progress.add,
      );
      expect(downloaded, ['media/pack/photo.png']);
      expect(result.assets, 2);
      expect(result.bytes, 7);
      expect(progress, [0, .5, 1]);
    },
  );
  test('invalid media paths fail before any network or cache write', () async {
    var downloads = 0;
    for (final path in [
      'https://example.com/image.png',
      'media/../secret',
      '/media/photo.png',
    ]) {
      await expectLater(
        cachePackageMedia(
          [mediaQuestion(image: path)],
          readCached: (_) async => null,
          saveCached: (_, _) async {
            fail('Unexpected cache write');
          },
          download: (_, _) async {
            downloads++;
            return Uint8List(1);
          },
        ),
        throwsStateError,
      );
    }
    expect(downloads, 0);
  });
  test('media cache enforces both per-item and whole-package bounds', () async {
    final writes = <String>[];
    Future<PackageMediaCacheResult> cache(int itemLimit, int totalLimit) =>
        cachePackageMedia(
          [mediaQuestion(image: 'media/pack/a.png', audio: 'media/pack/b.wav')],
          readCached: (_) async => null,
          saveCached: (path, _) async {
            writes.add(path);
          },
          download: (_, _) async => Uint8List(3),
          maximumItemBytes: itemLimit,
          maximumTotalBytes: totalLimit,
        );
    await expectLater(cache(2, 10), throwsStateError);
    expect(writes, isEmpty);
    await expectLater(cache(3, 5), throwsStateError);
    expect(writes, ['media/pack/a.png']);
  });
  test(
    'failed media download never reports completed offline caching',
    () async {
      final progress = <double>[];
      await expectLater(
        cachePackageMedia(
          [mediaQuestion(image: 'media/pack/photo.png')],
          readCached: (_) async => null,
          saveCached: (_, _) async {
            fail('Failed download must not be cached');
          },
          download: (_, _) async {
            throw StateError('network unavailable');
          },
          onProgress: progress.add,
        ),
        throwsStateError,
      );
      expect(progress, [0]);
    },
  );
}
