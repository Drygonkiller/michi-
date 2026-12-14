import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/core/firebase/account_profile_queue.dart';
import 'package:michi/core/internet_access.dart';
import 'package:michi/core/study_repository.dart';
import 'package:michi/features/home/home_screen.dart';
import 'package:michi/features/practice/question_renderer.dart';
import 'package:michi/main.dart';
import 'package:michi/shared/online_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/guest_test_support.dart' show pumpFuture, pumpUntil;

Future<void> _microtasks() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.value();
  }
}

class _LibraryGateway extends FirebaseGateway {
  _LibraryGateway(super.repo);
  final requests = <Completer<OnlineLibraryReceipt>>[];
  Completer<void>? initializing;
  bool initialized = true;
  int initializationFailures = 0, initializationAttempts = 0;
  User? signedInUser;
  final profileWrites = <Map<String, dynamic>>[];
  final profileResponses = <Completer<void>>[];
  final _profileQueue = AccountProfileQueue();

  @override
  bool get configured => initialized;
  @override
  User? get user => signedInUser;
  @override
  Stream<User?> get authChanges => const Stream.empty();
  @override
  Future<void> initialize() async {
    initializationAttempts++;
    final pending = initializing;
    if (pending != null) await pending.future;
    if (initializationFailures > 0) {
      initializationFailures--;
      initialized = false;
      return;
    }
    initialized = true;
  }

  @override
  Future<OnlineLibraryReceipt> loadOnlineLibrary() {
    final response = Completer<OnlineLibraryReceipt>();
    requests.add(response);
    return response.future;
  }

  @override
  Future<String> queueProfile(Map<String, dynamic> settings) async {
    final uid = signedInUser!.uid;
    await _profileQueue.stage(
      uid,
      settings,
      isCurrentAccount: () => signedInUser?.uid == uid,
    );
    profileWrites.add(Map<String, dynamic>.from(settings));
    return uid;
  }

  @override
  Future<void> flushQueuedProfile(String expectedUid) {
    if (signedInUser?.uid != expectedUid) {
      return Future<void>.error(StateError('Account changed'));
    }
    final response = Completer<void>();
    profileResponses.add(response);
    return response.future;
  }

  void succeed(int index, {int revision = 2}) {
    requests[index].complete(
      OnlineLibraryReceipt(
        revision: revision,
        questionCount: 360,
        catalog: {'lessons': <dynamic>[], 'sources': <dynamic>[]},
      ),
    );
  }
}

class _AccountUser extends Fake implements User {
  _AccountUser(this.uid);
  @override
  final String uid;
}

class _OnlineFixture {
  _OnlineFixture(this.repo, this.app, this.gateway, this.access, this.changes);
  final StudyRepository repo;
  final AppController app;
  final _LibraryGateway gateway;
  final InternetAccess access;
  final StreamController<bool> changes;
  bool disposed = false;

  static Future<_OnlineFixture> create({
    bool reachable = true,
    bool cacheStarterForSessionTest = false,
  }) async {
    SharedPreferences.setMockInitialValues({'onboarded': true});
    final prefs = await SharedPreferences.getInstance();
    final repo = StudyRepository(
      database: StudyDatabase.forTesting(NativeDatabase.memory()),
      seedStarter: cacheStarterForSessionTest,
    );
    await repo.initialize();
    final gateway = _LibraryGateway(repo);
    final changes = StreamController<bool>.broadcast(sync: true);
    final access = InternetAccess(
      hasInterface: () async => true,
      probe: () async => reachable,
      interfaceChanges: changes.stream,
      interval: const Duration(days: 1),
    );
    final app = AppController(
      repo,
      gateway,
      prefs,
      requireInternet: true,
      internetAccess: access,
    );
    await app.load();
    return _OnlineFixture(repo, app, gateway, access, changes);
  }

  void disposeController() {
    if (disposed) return;
    disposed = true;
    app.dispose();
  }

  Future<void> close() async {
    disposeController();
    await changes.close();
    await repo.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  test(
    'a Wi-Fi interface without a verified response never grants access',
    () async {
      var probes = 0;
      final access = InternetAccess(
        hasInterface: () async => false,
        probe: () async {
          probes++;
          return true;
        },
        interfaceChanges: const Stream.empty(),
        interval: const Duration(days: 1),
      );
      addTearDown(access.dispose);
      expect(access.status, InternetStatus.checking);
      await access.start();
      expect(access.status, InternetStatus.offline);
      expect(probes, 0);

      final captive = InternetAccess(
        hasInterface: () async => true,
        probe: () async => false,
        interfaceChanges: const Stream.empty(),
        interval: const Duration(days: 1),
      );
      addTearDown(captive.dispose);
      await captive.start();
      expect(captive.online, false);
    },
  );

  test(
    'health verification rejects captive pages, redirects and another project',
    () {
      const body =
          '{"projectId":"michi-japan-prep-20261013",'
          '"service":"michi-connectivity","available":true}';
      expect(InternetAccess.validHealthResponse(200, body), true);
      for (final code in [204, 301, 302, 403, 500]) {
        expect(InternetAccess.validHealthResponse(code, body), false);
      }
      for (final invalid in [
        '<html>Sign in to Wi-Fi</html>',
        '{}',
        '[]',
        body.replaceFirst('michi-japan-prep-20261013', 'another-project'),
        body.replaceFirst('michi-connectivity', 'another-service'),
        body.replaceFirst('true', 'false'),
        '${' ' * 1025}$body',
      ]) {
        expect(InternetAccess.validHealthResponse(200, invalid), false);
      }
    },
  );

  test(
    'disconnect immediately rejects an already running successful probe',
    () async {
      final changes = StreamController<bool>.broadcast(sync: true);
      final response = Completer<bool>();
      final access = InternetAccess(
        hasInterface: () async => true,
        probe: () => response.future,
        interfaceChanges: changes.stream,
        interval: const Duration(days: 1),
      );
      addTearDown(changes.close);
      addTearDown(access.dispose);
      final starting = access.start();
      await _microtasks();
      changes.add(false);
      expect(access.status, InternetStatus.offline);
      response.complete(true);
      await starting;
      expect(access.online, false);
    },
  );

  test('new reconnect wins over an older failing probe', () async {
    final changes = StreamController<bool>.broadcast(sync: true);
    final responses = <Completer<bool>>[];
    final access = InternetAccess(
      hasInterface: () async => true,
      probe: () {
        final response = Completer<bool>();
        responses.add(response);
        return response.future;
      },
      interfaceChanges: changes.stream,
      interval: const Duration(days: 1),
    );
    addTearDown(changes.close);
    addTearDown(access.dispose);
    final starting = access.start();
    await _microtasks();
    changes.add(false);
    changes.add(true);
    expect(access.status, InternetStatus.checking);
    await _microtasks();
    expect(responses, hasLength(2));
    responses[1].complete(true);
    await _microtasks();
    expect(access.online, true);
    responses[0].complete(false);
    await starting;
    expect(access.online, true);
  });

  test(
    'overlapping actions share a healthy probe without rejecting either',
    () async {
      final responses = <Completer<bool>>[];
      final access = InternetAccess(
        hasInterface: () async => true,
        probe: () {
          final response = Completer<bool>();
          responses.add(response);
          return response.future;
        },
        interfaceChanges: const Stream.empty(),
        interval: const Duration(days: 1),
      );
      addTearDown(access.dispose);
      final starting = access.start();
      await _microtasks();
      final firstAction = access.check();
      final secondAction = access.check();
      expect(responses, hasLength(1));
      responses.single.complete(true);
      await starting;
      expect(await firstAction, true);
      expect(await secondAction, true);
      expect(access.online, true);

      // Completing a probe must release it so the next action verifies afresh.
      final freshAction = access.check();
      await _microtasks();
      expect(responses, hasLength(2));
      responses.last.complete(false);
      expect(await freshAction, false);
      expect(access.online, false);
    },
  );

  test(
    'pausing invalidates an in-flight check and requires a fresh resume',
    () async {
      final responses = <Completer<bool>>[];
      final access = InternetAccess(
        hasInterface: () async => true,
        probe: () {
          final response = Completer<bool>();
          responses.add(response);
          return response.future;
        },
        interfaceChanges: const Stream.empty(),
        interval: const Duration(days: 1),
      );
      addTearDown(access.dispose);
      final starting = access.start();
      await _microtasks();
      access.pause();
      responses[0].complete(true);
      await starting;
      expect(access.status, InternetStatus.checking);
      expect(await access.check(), false);
      expect(responses, hasLength(1));
      final resuming = access.start();
      await _microtasks();
      responses[1].complete(true);
      await resuming;
      expect(access.online, true);
    },
  );

  test(
    'failed probes close access and disposed probes cannot notify',
    () async {
      final access = InternetAccess(
        hasInterface: () async => true,
        probe: () => Future<bool>.error(StateError('No internet')),
        interfaceChanges: const Stream.empty(),
        interval: const Duration(days: 1),
      );
      await access.start();
      expect(access.status, InternetStatus.offline);
      access.dispose();

      final response = Completer<bool>();
      final pending = InternetAccess(
        hasInterface: () async => true,
        probe: () => response.future,
        interfaceChanges: const Stream.empty(),
        interval: const Duration(days: 1),
      );
      var notifications = 0;
      pending.addListener(() => notifications++);
      final starting = pending.start();
      await _microtasks();
      pending.dispose();
      response.complete(true);
      await starting;
      expect(notifications, 0);
      expect(pending.online, false);
    },
  );

  testWidgets(
    'production controller waits for server library and fails closed on fetch failure',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        expect(fixture.app.requireInternet, true);
        expect(fixture.app.onlineReady, false);
        expect(fixture.app.catalog, isEmpty);
        final connecting = fixture.app.connectCloud();
        await pumpUntil(tester, () => fixture.gateway.requests.isNotEmpty);
        expect(fixture.access.online, true);
        expect(fixture.app.onlineReady, false);
        fixture.gateway.requests.first.completeError(
          StateError('Server unavailable'),
        );
        await pumpFuture(tester, connecting);
        expect(fixture.app.onlineReady, false);
        expect(fixture.app.onlineLibraryFailed, true);
        expect(await pumpFuture(tester, fixture.repo.questions()), isEmpty);

        final retrying = fixture.app.retryOnlineAccess();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 2);
        expect(fixture.app.onlineReady, false);
        fixture.gateway.succeed(1);
        await pumpFuture(tester, retrying);
        expect(fixture.app.onlineReady, true);
        expect(fixture.app.onlineQuestionCount, 360);
        expect(fixture.app.onlineLibraryFailed, false);
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'disconnect during library fetch cannot reveal stale content after reconnect',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        final connecting = fixture.app.connectCloud();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        fixture.changes.add(false);
        expect(fixture.app.onlineReady, false);
        fixture.changes.add(true);
        await tester.pump();
        fixture.gateway.succeed(0, revision: 2);
        await pumpUntil(tester, () => fixture.gateway.requests.length == 2);
        expect(fixture.app.onlineReady, false);
        expect(fixture.app.onlineLibraryRevision, 0);
        fixture.gateway.succeed(1, revision: 3);
        await pumpFuture(tester, connecting);
        await pumpUntil(tester, () => fixture.app.onlineReady);
        expect(fixture.app.onlineLibraryRevision, 3);
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'a transient SDK initialization failure recovers automatically and still waits for the library',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        fixture.gateway.initialized = false;
        fixture.gateway.initializationFailures = 1;
        await pumpFuture(tester, fixture.app.connectCloud());
        expect(fixture.gateway.initializationAttempts, 1);
        expect(fixture.access.online, true);
        expect(fixture.app.onlineReady, false);
        expect(fixture.gateway.requests, isEmpty);

        await tester.pump(const Duration(seconds: 1));
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        expect(fixture.gateway.initializationAttempts, 2);
        expect(fixture.app.onlineReady, false);
        fixture.gateway.succeed(0);
        await pumpUntil(
          tester,
          () =>
              fixture.app.onlineReady &&
              !fixture.app.onlineLibraryLoading &&
              !fixture.app.cloudBusy,
        );
        await tester.pump(const Duration(minutes: 1));
        expect(fixture.gateway.initializationAttempts, 2);
        expect(fixture.gateway.requests, hasLength(1));
        expect(tester.takeException(), isNull);
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'SDK initialization retries are bounded and a manual retry restarts the budget',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        fixture.gateway.initialized = false;
        fixture.gateway.initializationFailures = 20;
        await pumpFuture(tester, fixture.app.connectCloud());
        for (var retry = 0; retry < 3; retry++) {
          await tester.pump(Duration(seconds: [1, 3, 8][retry]));
          await pumpUntil(
            tester,
            () =>
                fixture.gateway.initializationAttempts == retry + 2 &&
                !fixture.app.cloudBusy,
          );
        }
        await tester.pump(const Duration(minutes: 1));
        expect(fixture.gateway.initializationAttempts, 4);
        expect(fixture.gateway.requests, isEmpty);
        expect(fixture.app.onlineReady, false);

        await pumpFuture(tester, fixture.app.retryOnlineAccess());
        expect(fixture.gateway.initializationAttempts, 5);
        fixture.gateway.initializationFailures = 0;
        await tester.pump(const Duration(seconds: 1));
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        expect(fixture.gateway.initializationAttempts, 6);
        fixture.gateway.succeed(0);
        await pumpUntil(
          tester,
          () =>
              fixture.app.onlineReady &&
              !fixture.app.onlineLibraryLoading &&
              !fixture.app.cloudBusy,
        );
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'a fresh verified reconnect restores the SDK initialization retry budget',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        fixture.gateway.initialized = false;
        fixture.gateway.initializationFailures = 20;
        await pumpFuture(tester, fixture.app.connectCloud());
        for (var retry = 0; retry < 3; retry++) {
          await tester.pump(Duration(seconds: [1, 3, 8][retry]));
          await pumpUntil(
            tester,
            () =>
                fixture.gateway.initializationAttempts == retry + 2 &&
                !fixture.app.cloudBusy,
          );
        }
        fixture.changes.add(false);
        expect(fixture.app.onlineReady, false);
        fixture.gateway.initializationFailures = 0;
        fixture.changes.add(true);
        await pumpUntil(tester, () => fixture.access.online);
        await tester.pump(const Duration(seconds: 1));
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        expect(fixture.gateway.initializationAttempts, 5);
        expect(fixture.app.onlineReady, false);
        fixture.gateway.succeed(0);
        await pumpUntil(
          tester,
          () =>
              fixture.app.onlineReady &&
              !fixture.app.onlineLibraryLoading &&
              !fixture.app.cloudBusy,
        );
      } finally {
        fixture.disposeController();
      }
    },
  );

  for (final interruption in ['pause', 'dispose']) {
    testWidgets('$interruption cancels a scheduled SDK initialization retry', (
      tester,
    ) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        fixture.gateway.initialized = false;
        fixture.gateway.initializationFailures = 20;
        await pumpFuture(tester, fixture.app.connectCloud());
        if (interruption == 'pause') {
          fixture.app.pauseOnlineAccess();
        } else {
          fixture.disposeController();
        }
        await tester.pump(const Duration(minutes: 1));
        expect(fixture.gateway.initializationAttempts, 1);
        expect(fixture.gateway.requests, isEmpty);
        expect(fixture.app.onlineReady, false);
        expect(tester.takeException(), isNull);
        if (interruption == 'pause') {
          fixture.gateway.initializationFailures = 0;
          final resuming = fixture.app.resumeOnlineAccess();
          await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
          fixture.gateway.succeed(0);
          await pumpFuture(tester, resuming);
          expect(fixture.app.onlineReady, true);
        }
      } finally {
        fixture.disposeController();
      }
    });
  }

  testWidgets(
    'a pending SDK initialization cannot overlap another initialization request',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        fixture.gateway.initialized = false;
        fixture.gateway.initializing = Completer<void>();
        final connecting = fixture.app.connectCloud();
        await tester.pump();
        await pumpFuture(tester, fixture.app.connectCloud());
        await tester.pump(const Duration(seconds: 20));
        expect(fixture.gateway.initializationAttempts, 1);
        expect(fixture.gateway.requests, isEmpty);
        fixture.gateway.initializing!.complete();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        fixture.gateway.succeed(0);
        await pumpFuture(tester, connecting);
        expect(fixture.app.onlineReady, true);
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'a transient library failure recovers automatically without changing a saved session',
    (tester) async {
      final fixture = (await tester.runAsync(
        () => _OnlineFixture.create(cacheStarterForSessionTest: true),
      ))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        final question = (await pumpFuture(
          tester,
          fixture.repo.questions(limit: 1),
        )).single;
        final session = <String, dynamic>{
          'id': 'automatic-recovery-saved-session',
          'questionIds': [question.id],
          'answers': {question.id: question.correctAnswers},
          'optionOrder': {
            question.id: question.options.map((o) => o.id).toList(),
          },
          'index': 0,
        };
        await pumpFuture(tester, fixture.repo.saveSession(session));
        final connecting = fixture.app.connectCloud();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        fixture.gateway.requests.first.completeError(
          StateError('Temporary timeout'),
        );
        await pumpFuture(tester, connecting);
        expect(fixture.access.online, true);
        expect(fixture.app.onlineReady, false);
        expect(fixture.app.onlineLibraryFailed, true);

        await tester.pump(const Duration(seconds: 1));
        await pumpUntil(tester, () => fixture.gateway.requests.length == 2);
        expect(fixture.app.onlineReady, false);
        fixture.gateway.succeed(1);
        await pumpUntil(tester, () => fixture.app.onlineReady);
        expect(await pumpFuture(tester, fixture.repo.loadSession()), session);
        await tester.pump(const Duration(seconds: 30));
        expect(fixture.gateway.requests, hasLength(2));
        expect(fixture.app.onlineLibraryFailed, false);
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'automatic library retries stop after backoff budget and manual retry restarts it',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        final connecting = fixture.app.connectCloud();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        fixture.gateway.requests.first.completeError(StateError('Unavailable'));
        await pumpFuture(tester, connecting);
        for (var retry = 0; retry < 3; retry++) {
          await tester.pump(Duration(seconds: [1, 3, 8][retry]));
          await pumpUntil(
            tester,
            () => fixture.gateway.requests.length == retry + 2,
          );
          expect(fixture.app.onlineReady, false);
          fixture.gateway.requests.last.completeError(
            StateError('Unavailable'),
          );
          await pumpUntil(tester, () => !fixture.app.onlineLibraryLoading);
        }
        await tester.pump(const Duration(minutes: 1));
        expect(fixture.gateway.requests, hasLength(4));
        expect(fixture.app.onlineReady, false);
        expect(fixture.app.onlineLibraryFailed, true);

        final retrying = fixture.app.retryOnlineAccess();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 5);
        fixture.gateway.requests.last.completeError(
          StateError('Still unavailable'),
        );
        await pumpFuture(tester, retrying);
        // A failed manual request uses backoff too; it must not immediately
        // start another request just because its caller was awaiting it.
        expect(fixture.gateway.requests, hasLength(5));
        await tester.pump(const Duration(seconds: 1));
        await pumpUntil(tester, () => fixture.gateway.requests.length == 6);
        fixture.gateway.succeed(5);
        await pumpUntil(tester, () => fixture.app.onlineReady);
      } finally {
        fixture.disposeController();
      }
    },
  );

  for (final interruption in ['disconnect', 'pause', 'dispose']) {
    testWidgets('$interruption cancels a scheduled automatic library retry', (
      tester,
    ) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        final connecting = fixture.app.connectCloud();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        fixture.gateway.requests.first.completeError(
          StateError('Temporary failure'),
        );
        await pumpFuture(tester, connecting);
        switch (interruption) {
          case 'disconnect':
            fixture.changes.add(false);
          case 'pause':
            fixture.app.pauseOnlineAccess();
          case 'dispose':
            fixture.disposeController();
        }
        await tester.pump(const Duration(minutes: 1));
        expect(fixture.gateway.requests, hasLength(1));
        expect(fixture.app.onlineReady, false);
        expect(tester.takeException(), isNull);
      } finally {
        fixture.disposeController();
      }
    });
  }

  testWidgets(
    'manual retries wait for a pending fetch and cannot apply its stale receipt',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        final connecting = fixture.app.connectCloud();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        final retrying = fixture.app.retryOnlineAccess();
        await tester.pump(const Duration(milliseconds: 100));
        expect(fixture.gateway.requests, hasLength(1));
        fixture.gateway.succeed(0, revision: 2);
        await pumpUntil(tester, () => fixture.gateway.requests.length == 2);
        expect(fixture.app.onlineReady, false);
        expect(fixture.app.onlineLibraryRevision, 0);
        fixture.gateway.succeed(1, revision: 3);
        await pumpFuture(tester, retrying);
        await pumpFuture(tester, connecting);
        expect(fixture.app.onlineReady, true);
        expect(fixture.app.onlineLibraryRevision, 3);
        await tester.pump(const Duration(seconds: 30));
        expect(fixture.gateway.requests, hasLength(2));
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'preferences finish locally while cloud save is blocked and handle its failure',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        fixture.gateway.signedInUser = _AccountUser('first-learner');
        await fixture.app.prefs.setString('local_account_uid', 'first-learner');
        await pumpFuture(tester, fixture.app.set('language', 'ne'));
        expect(fixture.app.prefs.getString('language'), 'ne');
        expect(fixture.gateway.profileWrites, [
          {'language': 'ne'},
        ]);
        expect(fixture.gateway.profileResponses.single.isCompleted, false);
        expect(
          jsonDecode(
            fixture.app.prefs.getString('pending_profile_first-learner')!,
          ),
          {'language': 'ne'},
        );
        fixture.gateway.profileResponses.single.completeError(
          StateError('Cloud unavailable'),
        );
        await tester.pump();
        expect(fixture.app.language, 'ne');
        expect(
          fixture.app.cloudError,
          'Preferences saved locally. Cloud sync will retry later.',
        );
        expect(tester.takeException(), isNull);
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'a background preference failure cannot notify a different account or disposed app',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        fixture.gateway.signedInUser = _AccountUser('first-learner');
        await fixture.app.prefs.setString('local_account_uid', 'first-learner');
        await pumpFuture(tester, fixture.app.set('goal', 30));
        fixture.gateway.signedInUser = _AccountUser('second-learner');
        await fixture.app.prefs.setString(
          'local_account_uid',
          'second-learner',
        );
        fixture.gateway.profileResponses.first.completeError(
          StateError('Old account failed'),
        );
        await tester.pump();
        expect(fixture.app.cloudError, isNull);

        await pumpFuture(tester, fixture.app.set('goal', 45));
        var notifications = 0;
        fixture.app.addListener(() => notifications++);
        fixture.disposeController();
        fixture.gateway.profileResponses.last.completeError(
          StateError('Disposed save failed'),
        );
        await tester.pump();
        expect(notifications, 0);
        expect(fixture.app.cloudError, isNull);
        expect(tester.takeException(), isNull);
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'pausing closes an already loaded app and resume verifies server again',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        final connecting = fixture.app.connectCloud();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        fixture.gateway.succeed(0);
        await pumpFuture(tester, connecting);
        expect(fixture.app.onlineReady, true);
        fixture.app.pauseOnlineAccess();
        expect(fixture.app.onlineReady, false);
        final resuming = fixture.app.resumeOnlineAccess();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 2);
        expect(fixture.app.onlineReady, false);
        fixture.gateway.succeed(1);
        await pumpFuture(tester, resuming);
        expect(fixture.app.onlineReady, true);
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'global gate blocks a saved route and deep link then restores the same route',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpFuture(tester, fixture.close());
      });
      try {
        var answers = 0;
        final navigator = GlobalKey<NavigatorState>();
        Widget savedQuestion() => Scaffold(
          body: Center(
            child: FilledButton(
              key: const Key('saved-answer'),
              onPressed: () => answers++,
              child: const Text('Answer saved question'),
            ),
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigator,
            builder: (context, child) => AnimatedBuilder(
              animation: fixture.app,
              builder: (context, _) =>
                  OnlineGate(app: fixture.app, child: child!),
            ),
            routes: {
              '/': (_) => const Scaffold(body: Text('Home route')),
              '/saved-session': (_) => savedQuestion(),
            },
          ),
        );
        final connecting = fixture.app.connectCloud();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        fixture.gateway.succeed(0);
        await pumpFuture(tester, connecting);
        navigator.currentState!.pushNamed('/saved-session');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('saved-answer')));
        expect(answers, 1);
        fixture.changes.add(false);
        await tester.pump();
        expect(find.text('Internet connection required'), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('saved-answer')).last,
          warnIfMissed: false,
        );
        expect(answers, 1);

        // A route opened by an external link must be covered by the same gate.
        navigator.currentState!.pushNamed('/saved-session');
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('saved-answer')).last,
          warnIfMissed: false,
        );
        expect(answers, 1);
        fixture.changes.add(true);
        await pumpUntil(tester, () => fixture.gateway.requests.length == 2);
        expect(find.text('Connecting to Michi…'), findsOneWidget);
        fixture.gateway.succeed(1);
        await pumpUntil(
          tester,
          () => fixture.app.onlineReady && !fixture.app.checkingInternet,
        );
        await tester.pumpAndSettle();
        expect(find.text('Internet connection required'), findsNothing);
        expect(find.byKey(const Key('saved-answer')), findsOneWidget);
        await tester.tap(find.byKey(const Key('saved-answer')));
        expect(answers, 2);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'disposing while library fetch is pending cannot notify or reopen access',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        final connecting = fixture.app.connectCloud();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        fixture.disposeController();
        fixture.gateway.succeed(0);
        await pumpFuture(tester, connecting);
        expect(fixture.app.onlineReady, false);
        expect(fixture.gateway.requests, hasLength(1));
        expect(tester.takeException(), isNull);
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'pause during cloud initialization stays closed until a fresh resume',
    (tester) async {
      final fixture = (await tester.runAsync(_OnlineFixture.create))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        fixture.gateway.initializing = Completer<void>();
        final connecting = fixture.app.connectCloud();
        fixture.app.pauseOnlineAccess();
        fixture.gateway.initializing!.complete();
        await pumpFuture(tester, connecting);
        expect(fixture.app.onlineReady, false);
        expect(fixture.gateway.requests, isEmpty);
        final resuming = fixture.app.resumeOnlineAccess();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        fixture.gateway.succeed(0);
        await pumpFuture(tester, resuming);
        expect(fixture.app.onlineReady, true);
        expect(tester.takeException(), isNull);
      } finally {
        fixture.disposeController();
      }
    },
  );

  testWidgets(
    'expired cached timed session waits for reconnect and submits exactly once',
    (tester) async {
      final fixture = (await tester.runAsync(() async {
        for (final family in {
          'MichiSans': 'DMSans',
          'NotoSansJP': 'NotoSansJP',
          'NotoSansDevanagari': 'NotoSansDevanagari',
        }.entries) {
          final loader = FontLoader(family.key)
            ..addFont(rootBundle.load('assets/fonts/${family.value}.ttf'));
          await loader.load();
        }
        // Model a previously fetched cache; the controller still enforces the
        // production internet policy, including when a saved route is opened.
        return _OnlineFixture.create(cacheStarterForSessionTest: true);
      }))!;
      addTearDown(() => pumpFuture(tester, fixture.close()));
      try {
        final q = (await pumpFuture(
          tester,
          fixture.repo.questions(exam: 'jlpt', level: 'N5', limit: 1),
        )).single;
        final started = DateTime.now().subtract(const Duration(minutes: 3));
        await pumpFuture(
          tester,
          fixture.repo.saveSession({
            'id': 'internet-required-timed-session',
            'title': 'Timed practice',
            'exam': 'jlpt',
            'level': 'N5',
            'mode': 'timed',
            'questionIds': [q.id],
            'answers': <String, dynamic>{},
            'checked': <String>[],
            'index': 0,
            'startedAt': started.toIso8601String(),
            'deadline': started
                .add(const Duration(minutes: 1))
                .toIso8601String(),
          }),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appProvider.overrideWith((ref) {
                // Riverpod owns this controller once the full app is mounted.
                ref.onDispose(() => fixture.disposed = true);
                return fixture.app;
              }),
            ],
            child: const MichiApp(),
          ),
        );
        final connecting = fixture.app.connectCloud();
        await pumpUntil(tester, () => fixture.gateway.requests.length == 1);
        fixture.gateway.succeed(0);
        await pumpFuture(tester, connecting);
        await tester.pumpAndSettle();
        final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
        fixture.changes.add(false);
        router.push('/session');
        await pumpUntil(
          tester,
          () => find.byType(QuestionRenderer).evaluate().isNotEmpty,
        );
        await tester.pump(const Duration(seconds: 3));
        expect(fixture.app.onlineReady, false);
        expect(await pumpFuture(tester, fixture.repo.history()), isEmpty);
        expect(
          (await pumpFuture(tester, fixture.repo.loadSession()))?['id'],
          'internet-required-timed-session',
        );
        fixture.changes.add(true);
        await pumpUntil(tester, () => fixture.gateway.requests.length == 2);
        fixture.gateway.succeed(1);
        await pumpUntil(
          tester,
          () => fixture.app.onlineReady && !fixture.app.checkingInternet,
        );
        await tester.pump(const Duration(seconds: 2));
        await pumpUntil(
          tester,
          () => find.text('Your results').evaluate().isNotEmpty,
        );
        final history = await pumpFuture(tester, fixture.repo.history());
        expect(history, hasLength(1));
        expect(history.single.id, 'internet-required-timed-session');
        expect(await pumpFuture(tester, fixture.repo.loadSession()), isNull);
        await tester.pump(const Duration(seconds: 3));
        expect(await pumpFuture(tester, fixture.repo.history()), hasLength(1));
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        fixture.disposeController();
      }
    },
  );
}
