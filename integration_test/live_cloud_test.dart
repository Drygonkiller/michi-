import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/native.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/core/models.dart';
import 'package:michi/core/study_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Explicitly opt in with MICHI_LIVE_CLOUD_TEST=true and provide a unique,
/// temporary MICHI_TEST_PASSWORD through a protected Dart defines file.
/// FIREBASE_APP_CHECK_DEBUG=true is required for the registered QA device.
///
/// Creates only a new disposable account in the dedicated Michi project. It
/// uses a temporary native SQLite file and mocked preferences, leaves the
/// learner's real local database alone, and never sends verification mail.
/// Root-owner tooling removes this test account and its documents afterwards.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('real Firebase account securely roundtrips isolated study data', (
    tester,
  ) async {
    const enabled = bool.fromEnvironment('MICHI_LIVE_CLOUD_TEST');
    const password = String.fromEnvironment('MICHI_TEST_PASSWORD');
    const projectId = 'michi-japan-prep-20261013';
    expect(
      enabled,
      isTrue,
      reason: 'Live cloud testing requires explicit opt-in.',
    );
    expect(
      password.length,
      greaterThanOrEqualTo(16),
      reason:
          'Supply a temporary test password through protected Dart defines.',
    );
    expect(
      const bool.fromEnvironment('FIREBASE_APP_CHECK_DEBUG'),
      isTrue,
      reason: 'Use the registered App Check debug device for this QA run.',
    );
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({'analytics': false});
      final directory = await Directory.systemTemp.createTemp(
        'michi-cloud-qa-',
      );
      final repo = StudyRepository(
        database: StudyDatabase.forTesting(
          NativeDatabase(File('${directory.path}/study.sqlite')),
        ),
      );
      final gateway = FirebaseGateway(repo);
      String? testUid;
      try {
        await repo.initialize();
        await gateway.initialize();
        expect(
          gateway.configured,
          isTrue,
          reason: gateway.initializationError ?? 'Firebase must initialize.',
        );
        expect(Firebase.app().options.projectId, projectId);
        expect(
          gateway.user,
          isNull,
          reason:
              'Do not run this fixture while a learner account is signed in.',
        );

        final appCheckToken = await FirebaseAppCheck.instance.getToken(true);
        expect(
          appCheckToken?.isNotEmpty,
          isTrue,
          reason: 'A valid App Check token is required for cloud verification.',
        );
        // Published catalog reads explicitly bypass Firestore's local cache.
        final catalogSnapshot = await gateway.firestore
            .collection('official_sources')
            .where('isPublished', isEqualTo: true)
            .get(const GetOptions(source: Source.server));
        expect(catalogSnapshot.metadata.isFromCache, isFalse);
        expect(catalogSnapshot.docs, isNotEmpty);
        expect(
          catalogSnapshot.docs.every(
            (doc) => doc.data()['isPublished'] == true,
          ),
          isTrue,
        );
        expect(await gateway.sources(), isNotEmpty);
        expect(await gateway.sswFields(), isNotEmpty);
        expect(await gateway.examConfigs(), isNotEmpty);

        final nonce = DateTime.now()
            .toUtc()
            .microsecondsSinceEpoch
            .toRadixString(36);
        final email = 'michi-qa-$nonce@example.invalid';
        final credential = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(email: email, password: password);
        testUid = credential.user!.uid;
        binding.reportData = {
          'liveCloud': {
            'projectId': projectId,
            'testUid': testUid,
            'phase': 'account-created',
          },
        };
        // Exercise the app's sign-in and sync path rather than using only the
        // Firebase Auth SDK's automatically signed-in create-user session.
        await FirebaseAuth.instance.signOut();
        await gateway.signIn(email, password);
        expect(gateway.user?.uid, testUid);
        expect(gateway.user?.isAnonymous, isFalse);
        expect(await gateway.isAdmin(), isFalse);

        final question = (await repo.questions(
          exam: 'jlpt',
          level: 'N5',
        )).firstWhere((q) => q.type == 'single');
        final note = 'Isolated live cloud verification $nonce';
        final history = HistoryEntry(
          id: 'live-cloud-$nonce',
          title: 'Live cloud verification',
          exam: question.exam,
          level: question.level,
          startedAt: DateTime.now().toUtc(),
          durationSeconds: 12,
          total: 1,
          correct: 1,
          questionIds: [question.id],
          answers: {question.id: question.correctAnswers},
          optionOrder: {
            question.id: question.options.reversed
                .map((option) => option.id)
                .toList(),
          },
        );
        await repo.saveNote(question.id, note);
        await repo.toggleBookmark(question.id);
        await repo.saveHistory(history);
        expect((await repo.pendingSync()).length, 4);
        await gateway.sync();
        expect(await repo.pendingSync(), isEmpty);

        final userPath = 'users/$testUid';
        final serverNote = await gateway.firestore
            .doc('$userPath/notes/${question.id}')
            .get(const GetOptions(source: Source.server));
        final serverBookmark = await gateway.firestore
            .doc('$userPath/bookmarks/${question.id}')
            .get(const GetOptions(source: Source.server));
        final serverHistory = await gateway.firestore
            .doc('$userPath/exam_history/${history.id}')
            .get(const GetOptions(source: Source.server));
        final attemptId = '${history.id}_${question.id}';
        final serverProgress = await gateway.firestore
            .doc('$userPath/progress/$attemptId')
            .get(const GetOptions(source: Source.server));
        for (final snapshot in [
          serverNote,
          serverBookmark,
          serverHistory,
          serverProgress,
        ]) {
          expect(snapshot.exists, isTrue);
          expect(snapshot.metadata.isFromCache, isFalse);
          expect(snapshot.data()?['syncedAt'], isA<Timestamp>());
        }
        expect((serverNote.data()!['payload'] as Map)['text'], note);
        expect((serverBookmark.data()!['payload'] as Map)['deleted'], isFalse);
        expect((serverHistory.data()!['payload'] as Map)['id'], history.id);
        expect((serverProgress.data()!['payload'] as Map)['correct'], isTrue);

        // A normal account cannot inspect other users or make itself admin.
        await _expectDenied(
          () => gateway.firestore
              .doc('users/michi-denied-$nonce/notes/${question.id}')
              .get(const GetOptions(source: Source.server)),
        );
        await _expectDenied(
          () => gateway.firestore.doc('admins/$testUid').set({
            'enabled': true,
            'updatedAt': FieldValue.serverTimestamp(),
          }),
        );
        await _expectDenied(
          () => gateway.firestore
              .doc('content_drafts/live-cloud-denied-$nonce')
              .set({
                'isPublished': false,
                'copyrightStatus': 'original',
                'updatedAt': FieldValue.serverTimestamp(),
              }),
        );
        // Attempt records are immutable even to their owner.
        await _expectDenied(
          () => gateway.firestore.doc('$userPath/progress/$attemptId').update({
            'payload': {
              ...Map<String, dynamic>.from(
                serverProgress.data()!['payload'] as Map,
              ),
              'correct': false,
            },
            'syncedAt': FieldValue.serverTimestamp(),
          }),
        );

        await gateway.signOut();
        expect(gateway.user, isNull);
        expect(await repo.note(question.id), isEmpty);
        expect(await repo.isBookmarked(question.id), isFalse);
        expect(await repo.history(), isEmpty);
        expect((await repo.stats()).total, 0);
        expect(await repo.pendingSync(), isEmpty);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('local_account_uid'), isNull);

        // Sign-in must rebuild the cleared repository from real server data.
        await gateway.signIn(email, password);
        expect(gateway.user?.uid, testUid);
        expect(await repo.note(question.id), note);
        expect(await repo.isBookmarked(question.id), isTrue);
        expect((await repo.history()).single.toJson(), history.toJson());
        expect((await repo.stats()).total, 1);
        expect((await repo.stats()).correct, 1);
        expect(await repo.pendingSync(), isEmpty);
        await gateway.sync();
        final attempts = await gateway.firestore
            .collection('$userPath/progress')
            .get(const GetOptions(source: Source.server));
        expect(attempts.docs.length, 1);
        expect(attempts.metadata.isFromCache, isFalse);
        binding.reportData = {
          'liveCloud': {
            'projectId': projectId,
            'testUid': testUid,
            'phase': 'passed',
            'appCheck': true,
            'serverCatalog': true,
            'emailPasswordSignIn': true,
            'noteBookmarkHistoryProgressUploaded': true,
            'logoutClearedIsolatedLocalData': true,
            'serverRestore': true,
            'crossUserReadDenied': true,
            'adminWritesDenied': true,
            'progressMutationDenied': true,
            'retryDidNotDuplicateAttempt': true,
          },
        };
      } finally {
        // Do not sign out any account other than the one this run created.
        if (testUid != null && gateway.user?.uid == testUid) {
          await gateway.signOut();
        }
        await repo.close();
        await directory.delete(recursive: true);
      }
    });
  }, timeout: const Timeout(Duration(minutes: 5)));
}

Future<void> _expectDenied(Future<Object?> Function() operation) async {
  try {
    await operation();
  } on FirebaseException catch (error) {
    expect(error.code, 'permission-denied');
    return;
  }
  fail('The live Firestore rules unexpectedly allowed a restricted action.');
}
