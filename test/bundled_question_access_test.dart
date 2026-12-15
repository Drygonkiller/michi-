import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/core/internet_access.dart';
import 'package:michi/core/models.dart';
import 'package:michi/core/study_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LocalRepository extends Fake implements StudyRepository {
  @override
  Future<StudyStats> stats() async => const StudyStats(total: 2, xp: 14);

  @override
  Future<Uint8List?> readMedia(String path) async => null;
}

class _Account extends Fake implements User {
  @override
  String get uid => 'signed-in-learner';
}

class _AccountGateway extends FirebaseGateway {
  _AccountGateway(super.repo) : super(remoteQuestionContentEnabled: false);

  final firstSync = Completer<void>();
  int syncCount = 0;

  @override
  bool configured = false;

  @override
  User? get user => configured ? _Account() : null;

  @override
  Stream<User?> get authChanges => const Stream.empty();

  @override
  Future<void> initialize() async {
    configured = true;
  }

  @override
  Future<List<Map<String, dynamic>>> sswFields() async {
    fail('Bundled study should never fetch legacy content metadata');
  }

  @override
  Future<void> sync() async {
    syncCount++;
    if (!firstSync.isCompleted) firstSync.complete();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'bundled mode keeps local study open and syncs after reconnect',
    () async {
      SharedPreferences.setMockInitialValues({
        'onlineCatalog': '{"sswFields":[{"id":"obsolete"}]}',
      });
      final repo = _LocalRepository();
      final gateway = _AccountGateway(repo);
      final changes = StreamController<bool>.broadcast(sync: true);
      addTearDown(changes.close);
      var reachable = false;
      final app = AppController(
        repo,
        gateway,
        await SharedPreferences.getInstance(),
        useBundledQuestions: true,
        internetAccess: InternetAccess(
          hasInterface: () async => reachable,
          probe: () async => reachable,
          interfaceChanges: changes.stream,
          interval: const Duration(days: 1),
        ),
      );
      addTearDown(app.dispose);

      await app.load();
      await app.connectCloud();
      expect(gateway.configured, isTrue);
      expect(app.onlineReady, isTrue);
      expect(await app.requireOnlineAccess(), isTrue);
      expect(app.networkAvailable, isFalse);
      expect(app.stats!.xp, 14);
      expect(
        app.items('sswFields').map((field) => field['id']),
        isNot(contains('obsolete')),
      );
      await app.sync();
      expect(gateway.syncCount, 0);

      reachable = true;
      changes.add(true);
      await gateway.firstSync.future.timeout(const Duration(seconds: 1));
      expect(app.networkAvailable, isTrue);
      expect(gateway.syncCount, 1);

      reachable = false;
      changes.add(false);
      expect(app.onlineReady, isTrue);
      expect(app.networkAvailable, isFalse);
      expect(app.stats!.xp, 14);
      expect(gateway.syncCount, 1);
    },
  );

  test(
    'bundled gateway disables the old question library and downloads',
    () async {
      final gateway = FirebaseGateway(
        _LocalRepository(),
        remoteQuestionContentEnabled: false,
      );
      expect(await gateway.manifests(), isEmpty);
      final unavailable = throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'Practice content is supplied by the app.',
        ),
      );
      await expectLater(gateway.loadOnlineLibrary(), unavailable);
      await expectLater(gateway.checkServerConnection(), unavailable);
      await expectLater(
        gateway.downloadPackage(
          const PackageManifest(
            id: 'legacy',
            title: 'Legacy package',
            exam: 'jlpt',
            version: 1,
            filePath: 'packages/legacy/1/bank.json',
            fileSize: 10,
            checksum: '',
            questionCount: 1,
          ),
        ),
        unavailable,
      );
    },
  );
}
