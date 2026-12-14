import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/study_repository.dart';

Map<String, dynamic> quiz(
  String id, {
  String exam = 'jlpt',
  String level = 'N5',
  String fieldId = '',
  String selectionKey = '',
}) => {
  'id': id,
  'exam': exam,
  'level': level,
  'fieldId': fieldId,
  'selectionKey': selectionKey,
  'questionIds': ['$id-question-1', '$id-question-2'],
  'answers': {
    '$id-question-1': ['b'],
  },
  'optionOrder': {
    '$id-question-1': ['d', 'b', 'a', 'c'],
  },
  'checked': ['$id-question-1'],
  'audioPlayed': ['$id-question-1'],
  'index': 1,
  'startedAt': '2026-12-12T10:00:00Z',
  'deadline': '2026-12-12T11:00:00Z',
};

class _FailingRepository extends StudyRepository {
  _FailingRepository()
    : super(
        database: StudyDatabase.forTesting(NativeDatabase.memory()),
        seedStarter: false,
      );

  bool failNextSave = false;

  @override
  Future<void> saveSession(Map<String, dynamic> json) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('Device storage full');
    }
    return super.saveSession(json);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  StudyRepository memoryRepository() {
    final repo = StudyRepository(
      database: StudyDatabase.forTesting(NativeDatabase.memory()),
      seedStarter: false,
    );
    addTearDown(repo.close);
    return repo;
  }

  test(
    'track identity normalizes levels and separates SSW industries and sets',
    () {
      expect(
        StudyRepository.sessionTrackKey(exam: ' JLPT ', level: 'n3'),
        StudyRepository.sessionTrackKey(exam: 'jlpt', level: 'N3'),
      );
      expect(
        StudyRepository.sessionTrackKey(exam: 'jft', level: 'N3'),
        StudyRepository.sessionTrackKey(exam: 'jft'),
      );
      final identities = {
        StudyRepository.sessionTrackKey(exam: 'jlpt', level: 'N5'),
        StudyRepository.sessionTrackKey(exam: 'jlpt', level: 'N3'),
        StudyRepository.sessionTrackKey(exam: 'jpt', level: 'N3'),
        StudyRepository.sessionTrackKey(exam: 'ssw', fieldId: 'care'),
        StudyRepository.sessionTrackKey(exam: 'ssw', fieldId: 'food'),
        StudyRepository.sessionTrackKey(
          exam: 'jlpt',
          level: 'N5',
          selectionKey: 'set-1',
        ),
        StudyRepository.sessionTrackKey(
          exam: 'jlpt',
          level: 'N5',
          selectionKey: 'set-2',
        ),
      };
      expect(identities, hasLength(7));
    },
  );

  test(
    'N5 to N3 to JPT to SSW preserves every unfinished track exactly',
    () async {
      final repo = memoryRepository();
      final n5 = quiz('n5');
      final n3 = quiz('n3', level: 'N3');
      final jpt = quiz('jpt', exam: 'jpt', level: 'N4');
      final care = quiz('care', exam: 'ssw', level: '', fieldId: 'care');
      for (final next in [n5, n3, jpt, care]) {
        expect(await repo.activateStudySession(next), next);
      }
      expect(await repo.loadSession(), care);
      expect(await repo.loadSessionForTrack(exam: 'jlpt', level: 'N5'), n5);
      expect(await repo.loadSessionForTrack(exam: 'jlpt', level: 'N3'), n3);
      expect(await repo.loadSessionForTrack(exam: 'jpt', level: 'N4'), jpt);
      expect(await repo.activateStudySession(quiz('unused-new-n5')), n5);
      expect(await repo.loadSession(), n5);
      expect(
        await repo.loadSessionForTrack(exam: 'ssw', fieldId: 'care'),
        care,
      );
      expect((await repo.stats()).total, 0);
      expect(await repo.pendingSync(), isEmpty);
    },
  );

  test(
    'same course question sets keep independent answers and resume positions',
    () async {
      final repo = memoryRepository();
      final first = quiz('set-one', selectionKey: 'set-1');
      final second = quiz('set-two', selectionKey: 'set-2');
      await repo.activateStudySession(first);
      await repo.activateStudySession(second);
      expect(await repo.loadSession(), second);
      expect(
        await repo.loadSessionForTrack(
          exam: 'jlpt',
          level: 'N5',
          selectionKey: 'set-1',
        ),
        first,
      );
      expect(
        await repo.activateStudySession(
          quiz('replacement', selectionKey: 'set-1'),
        ),
        first,
      );
      expect(
        await repo.loadSessionForTrack(
          exam: 'jlpt',
          level: 'N5',
          selectionKey: 'set-2',
        ),
        second,
      );
    },
  );

  test(
    'late saves and completion from the old quiz cannot replace the new one',
    () async {
      final repo = memoryRepository();
      final n5 = quiz('n5');
      final n3 = quiz('n3', level: 'N3');
      await repo.activateStudySession(n5);
      await repo.activateStudySession(n3);
      expect(await repo.saveSessionIfActive({...n5, 'index': 0}), false);
      expect(await repo.clearSessionIfActive('n5'), false);
      expect(await repo.loadSession(), n3);
      expect(await repo.loadSessionForTrack(exam: 'jlpt', level: 'N5'), n5);
      expect(await repo.saveSessionIfActive({...n3, 'index': 0}), true);
      expect((await repo.loadSession())?['index'], 0);
      expect(await repo.clearSessionIfActive('n3'), true);
      expect(await repo.loadSession(), isNull);
      expect(await repo.loadSessionForTrack(exam: 'jlpt', level: 'N5'), n5);
    },
  );

  test(
    'failed target activation rolls back parking and retains the active quiz',
    () async {
      final repo = _FailingRepository();
      addTearDown(repo.close);
      final n5 = quiz('n5');
      await repo.activateStudySession(n5);
      repo.failNextSave = true;
      await expectLater(
        repo.activateStudySession(quiz('n3', level: 'N3')),
        throwsStateError,
      );
      expect(await repo.loadSession(), n5);
      expect(await repo.loadSessionForTrack(exam: 'jlpt', level: 'N3'), isNull);
      final paused = await repo.database
          .customSelect(
            "SELECT id FROM local_state WHERE id GLOB 'paused-session:*'",
          )
          .get();
      expect(paused, isEmpty);
    },
  );

  test(
    'separate JPT navigation can park legacy study without deleting it',
    () async {
      final repo = memoryRepository();
      final n5 = quiz('n5');
      await repo.activateStudySession(n5);
      expect(await repo.pauseActiveSession(expectedSessionId: 'other'), false);
      expect(await repo.loadSession(), n5);
      expect(await repo.pauseActiveSession(expectedSessionId: 'n5'), true);
      expect(await repo.loadSession(), isNull);
      expect(await repo.loadSessionForTrack(exam: 'jlpt', level: 'N5'), n5);
      expect(await repo.activateStudySession(quiz('new-n5')), n5);
    },
  );

  test(
    'paused study also protects downloaded content until it is completed',
    () async {
      final repo = memoryRepository();
      await repo.activateStudySession(quiz('n5'));
      await repo.pauseActiveSession();
      expect(await repo.loadSession(), isNull);
      await expectLater(repo.deletePack('any-pack'), throwsStateError);
      await repo.activateStudySession(quiz('resume-n5'));
      await repo.clearSessionIfActive('n5');
      await repo.deletePack('any-pack');
    },
  );

  test(
    'legacy SSW sessions infer their industry from stored question metadata',
    () async {
      final repo = StudyRepository(
        database: StudyDatabase.forTesting(NativeDatabase.memory()),
        starterLoader: () => File('assets/content/starter.json').readAsString(),
      );
      addTearDown(repo.close);
      final question = (await repo.questions(exam: 'ssw', limit: 1)).single;
      final legacy = quiz('ssw-old', exam: 'ssw', level: '')
        ..remove('fieldId')
        ..['questionIds'] = [question.id];
      await repo.saveSession(legacy);
      expect(
        await repo.loadSessionForTrack(exam: 'ssw', fieldId: question.fieldId),
        legacy,
      );
      await repo.activateStudySession(quiz('n3', level: 'N3'));
      expect(
        await repo.loadSessionForTrack(exam: 'ssw', fieldId: question.fieldId),
        legacy,
      );
    },
  );

  test(
    'active and paused answers survive closing and reopening the database',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'michi-track-sessions-',
      );
      final file = File('${directory.path}/study.sqlite');
      final n5 = quiz('n5');
      final n3 = quiz('n3', level: 'N3');
      StudyRepository open() => StudyRepository(
        database: StudyDatabase.forTesting(NativeDatabase(file)),
        seedStarter: false,
      );
      final first = open();
      await first.activateStudySession(n5);
      await first.activateStudySession(n3);
      await first.close();
      final reopened = open();
      try {
        expect(await reopened.loadSession(), n3);
        expect(
          await reopened.loadSessionForTrack(exam: 'jlpt', level: 'N5'),
          n5,
        );
        expect(await reopened.activateStudySession(quiz('new-n5')), n5);
        expect(
          await reopened.loadSessionForTrack(exam: 'jlpt', level: 'N3'),
          n3,
        );
      } finally {
        await reopened.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
