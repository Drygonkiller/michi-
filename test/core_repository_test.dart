import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/database/spaced_review.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/models.dart';
import 'package:michi/core/study_repository.dart';
import 'package:michi/features/content/content_validator.dart';

StudyQuestion sample(int i, {String type = 'single', String? prompt}) =>
    StudyQuestion(
      id: 'test-$i',
      exam: 'jlpt',
      level: 'N5',
      category: 'vocabulary',
      type: type,
      prompt: prompt ?? '質問 $i: 「学校」の意味は何ですか。',
      furigana: 'がっこう',
      translations: {'en': 'Question $i: What does school mean?'},
      explanations: const {'en': '学校 means school; it is a place of learning.'},
      options: const [
        QuestionOption(id: 'a', text: 'School'),
        QuestionOption(id: 'b', text: 'Hospital'),
      ],
      correctAnswers: type == 'fill'
          ? ['school', '学校']
          : type == 'multiple' || type == 'ordering' || type == 'matching'
          ? ['a', 'b']
          : ['a'],
    );

Map<String, dynamic> packJson(
  List<StudyQuestion> questions, {
  String id = 'test-pack',
  int version = 1,
}) => {
  'manifest': PackageManifest(
    id: id,
    title: 'Test original practice pack',
    exam: 'jlpt',
    level: 'N5',
    category: 'vocabulary',
    version: version,
    filePath: 'content/$id.json.gz',
    fileSize: 0,
    checksum: '',
    questionCount: questions.length,
  ).toJson(),
  'questions': questions.map((q) => q.toJson()).toList(),
};

(List<int>, PackageManifest) compressPack(Map<String, dynamic> json) {
  final bytes = const GZipEncoder().encode(utf8.encode(jsonEncode(json)));
  final manifestJson = Map<String, dynamic>.from(json['manifest'] as Map);
  manifestJson['fileSize'] = bytes.length;
  manifestJson['checksum'] = sha256.convert(bytes).toString();
  return (bytes, PackageManifest.fromJson(manifestJson));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
  test(
    'bundled starter validates and imports every configured exam/level',
    () async {
      final json = Map<String, dynamic>.from(
        jsonDecode(await File('assets/content/starter.json').readAsString())
            as Map,
      );
      final pack = validateContentPack(
        json,
        PackageManifest.fromJson(json['manifest']),
        allowStarterReview: true,
      );
      expect(pack.questions.length, 100);
      expect(pack.questions.map((q) => q.exam).toSet(), {
        'jlpt',
        'jpt',
        'jft',
        'ssw',
      });
      expect(
        pack.questions
            .where((q) => q.exam == 'jlpt')
            .map((q) => q.level)
            .toSet(),
        {'N5', 'N4', 'N3', 'N2', 'N1'},
      );
      final repo = StudyRepository(
        database: StudyDatabase.forTesting(NativeDatabase.memory()),
        starterLoader: () async => jsonEncode(json),
      );
      await repo.initialize();
      expect((await repo.questions(limit: 500)).length, 100);
      for (final q in pack.questions) {
        for (final asset in [
          q.audioAsset,
          q.imageAsset,
        ].whereType<String>().where((s) => s.startsWith('assets/'))) {
          expect(
            File(asset).existsSync(),
            isTrue,
            reason: 'Required bundled media must exist: $asset',
          );
        }
      }
      await repo.close();
    },
  );
  group('Question scoring', () {
    test('single requires exactly one correct option', () {
      expect(scoreAnswer(sample(1), ['a']), isTrue);
      expect(scoreAnswer(sample(1), ['b']), isFalse);
      expect(scoreAnswer(sample(1), ['a', 'b']), isFalse);
      expect(scoreAnswer(sample(1), []), isFalse);
    });
    test('multiple is unordered but rejects duplicate selections', () {
      expect(scoreAnswer(sample(1, type: 'multiple'), ['b', 'a']), isTrue);
      expect(scoreAnswer(sample(1, type: 'multiple'), ['a', 'a']), isFalse);
      expect(scoreAnswer(sample(1, type: 'multiple'), ['a']), isFalse);
    });
    test('ordering and matching preserve answer position', () {
      for (final type in ['ordering', 'matching']) {
        expect(scoreAnswer(sample(1, type: type), ['a', 'b']), isTrue);
        expect(scoreAnswer(sample(1, type: type), ['b', 'a']), isFalse);
      }
    });
    test(
      'fill allows authored alternatives and normalizes whitespace/case',
      () {
        expect(scoreAnswer(sample(1, type: 'fill'), [' SCHOOL ']), isTrue);
        expect(scoreAnswer(sample(1, type: 'fill'), ['学校']), isTrue);
        expect(scoreAnswer(sample(1, type: 'fill'), ['school', '学校']), isFalse);
      },
    );
    test('models roundtrip all authored metadata', () {
      final q = sample(1);
      expect(StudyQuestion.fromJson(q.toJson()).toJson(), q.toJson());
    });
  });
  group('SM-2 spaced review', () {
    test('successful recall schedules 1, 6 then multiplied days', () {
      final now = DateTime.utc(2026, 10, 6);
      var schedule = ReviewSchedule(dueAt: now);
      schedule = schedule.grade(4, now);
      expect(schedule.intervalDays, 1);
      schedule = schedule.grade(4, now);
      expect(schedule.intervalDays, 6);
      schedule = schedule.grade(4, now);
      expect(schedule.intervalDays, 15);
      schedule = schedule.grade(1, now);
      expect(schedule.repetitions, 0);
      expect(schedule.intervalDays, 1);
    });
    test('ease never drops below 1.3 and quality is bounded', () {
      var schedule = ReviewSchedule(dueAt: DateTime.utc(2026));
      for (var i = 0; i < 30; i++) {
        schedule = schedule.grade(0, DateTime.utc(2026));
      }
      expect(schedule.ease, 1.3);
      expect(() => schedule.grade(6, DateTime.utc(2026)), throwsArgumentError);
    });
  });
  group('Content validation', () {
    test(
      'checks SHA256, truncated gzip, counts and invalid options before import',
      () {
        final (bytes, manifest) = compressPack(packJson([sample(1)]));
        expect(
          decodeContentPack({'bytes': bytes, 'manifest': manifest.toJson()})
              .questions
              .length,
          1,
        );
        final corrupt = List<int>.of(bytes)..[20] = bytes[20] ^ 1;
        expect(
          () => decodeContentPack({
            'bytes': corrupt,
            'manifest': manifest.toJson(),
          }),
          throwsA(isA<ContentValidationException>()),
        );
        final short = bytes.sublist(0, bytes.length - 4);
        final changedManifest = {
          ...manifest.toJson(),
          'checksum': sha256.convert(short).toString(),
          'fileSize': short.length,
        };
        expect(
          () =>
              decodeContentPack({'bytes': short, 'manifest': changedManifest}),
          throwsA(anything),
        );
        final invalid = packJson([sample(1)]);
        (invalid['questions'] as List).first['correctAnswers'] = ['missing'];
        expect(
          () => validateContentPack(
            invalid,
            PackageManifest.fromJson(invalid['manifest']),
          ),
          throwsA(isA<ContentValidationException>()),
        );
      },
    );
    test('rejects duplicate IDs, restricted content, missing media and unreviewed questions', () {
      for (final change in <String, dynamic>{
        'copyrightStatus': 'restricted',
        'reviewStatus': 'draft',
        'isPublished': false,
        'explanations': {},
        'type': 'audio',
      }.entries) {
        final raw = packJson([sample(1)]);
        (raw['questions'] as List).first[change.key] = change.value;
        expect(
          () => validateContentPack(
            raw,
            PackageManifest.fromJson(raw['manifest']),
          ),
          throwsA(isA<ContentValidationException>()),
        );
      }
      final duplicate = packJson([sample(1), sample(1)]);
      expect(
        () => validateContentPack(
          duplicate,
          PackageManifest.fromJson(duplicate['manifest']),
        ),
        throwsA(isA<ContentValidationException>()),
      );
    });
  });
  group('Local repository', () {
    late StudyRepository repo;
    late DateTime clock;
    final starter = packJson(List.generate(12, (i) => sample(i)));
    setUp(() async {
      clock = DateTime(2026, 10, 6, 12);
      repo = StudyRepository(
        database: StudyDatabase.forTesting(NativeDatabase.memory()),
        starterLoader: () async => jsonEncode(starter),
        clock: () => clock,
      );
      await repo.initialize();
    });
    tearDown(() async {
      await repo.close();
    });
    test(
      'media cache stores binary data and rejects unsafe/empty items',
      () async {
        expect(await repo.readMedia('media/test.wav'), isNull);
        await repo.saveMedia(
          'media/test.wav',
          Uint8List.fromList([1, 2, 3, 4]),
        );
        expect(await repo.readMedia('media/test.wav'), [1, 2, 3, 4]);
        await repo.saveMedia('media/test.wav', Uint8List.fromList([5, 6]));
        expect(await repo.readMedia('media/test.wav'), [5, 6]);
        await expectLater(
          repo.saveMedia('media/../escape', Uint8List.fromList([1])),
          throwsArgumentError,
        );
        await expectLater(
          repo.saveMedia('media/empty', Uint8List(0)),
          throwsArgumentError,
        );
      },
    );
    test('session submission records attempts atomically and retries cannot award twice', () async {
      final questions = (await repo.questions()).take(10).toList();
      final entry = HistoryEntry(
        id: 'session-atomic',
        title: 'Daily practice',
        exam: 'jlpt',
        level: 'N5',
        startedAt: clock,
        durationSeconds: 300,
        total: 10,
        correct: 10,
        skipped: 0,
        questionIds: questions.map((q) => q.id).toList(),
        answers: {
          for (final q in questions) q.id: ['a'],
        },
      );
      await repo.saveHistory(entry);
      expect((await repo.stats()).total, 10);
      expect((await repo.stats()).streak, 1);
      expect((await repo.pendingSync()).length, 11);
      await repo.saveHistory(entry);
      expect((await repo.stats()).total, 10);
      expect((await repo.history()).length, 1);
      expect((await repo.pendingSync()).length, 11);
      final invalid = HistoryEntry(
        id: 'session-invalid',
        title: 'Invalid',
        exam: 'jlpt',
        level: 'N5',
        startedAt: clock,
        durationSeconds: 300,
        total: 10,
        correct: 0,
        questionIds: entry.questionIds,
        answers: entry.answers,
      );
      await expectLater(repo.saveHistory(invalid), throwsArgumentError);
      expect((await repo.stats()).total, 10);
      expect((await repo.pendingSync()).length, 11);
      expect((await repo.history()).length, 1);
    });
    test('indexed language search/filter/pagination produce bounded question lists', () async {
      expect(
        (await repo.questions(
          exam: 'jlpt',
          level: 'N5',
          category: 'Vocabulary',
        )).length,
        12,
      );
      expect((await repo.questions(search: '学校')).length, 12);
      expect((await repo.questions(search: 'school')).length, 12);
      expect((await repo.questions(search: '病院')).length, 0);
      expect((await repo.questions(limit: 3, offset: 3)).length, 3);
      expect((await repo.questions(exam: 'jpt')).isEmpty, isTrue);
    });
    test('attempt, review and durable outbox commit together; repeat merges are idempotent', () async {
      final q = (await repo.questions()).first;
      await repo.recordAttempt(q, ['b'], seconds: 60);
      expect(
        (await repo.questions(mistakesOnly: true)).map((q) => q.id),
        contains(q.id),
      );
      final outbox = await repo.pendingSync();
      expect(outbox.length, 1);
      expect(outbox.first['kind'], 'progress');
      await repo.mergeCloudData(
        'progress',
        outbox.first['entityId'],
        outbox.first['payload'],
      );
      expect((await repo.stats()).total, 1);
      await repo.acknowledgeSync([outbox.first['id']]);
      expect(await repo.pendingSync(), isEmpty);
      clock = clock.add(const Duration(days: 2));
      expect(
        (await repo.questions(dueOnly: true)).map((q) => q.id),
        contains(q.id),
      );
      await repo.recordAttempt(q, ['a']);
      expect((await repo.questions(mistakesOnly: true)).isEmpty, isTrue);
    });
    test('streak requires 10 distinct questions, XP capped daily and accuracy is raw', () async {
      final questions = await repo.questions();
      for (var i = 0; i < 30; i++) {
        await repo.recordAttempt(questions.first, ['a']);
      }
      expect((await repo.stats()).streak, 0);
      expect((await repo.stats()).today, 1);
      expect((await repo.stats()).xp, 200);
      for (final q in questions.skip(1).take(9)) {
        await repo.recordAttempt(q, ['b']);
      }
      expect((await repo.stats()).streak, 1);
      expect((await repo.stats()).accuracy, 30 / 39);
      clock = clock.add(const Duration(days: 1));
      expect((await repo.stats()).streak, 1);
      for (final q in questions.take(10)) {
        await repo.recordAttempt(q, ['a']);
      }
      expect((await repo.stats()).streak, 2);
      clock = clock.add(const Duration(days: 2));
      expect((await repo.stats()).streak, 0);
    });
    test('bookmarks, note tombstones, session and history persist with conflict handling', () async {
      await repo.toggleBookmark('lesson-grammar');
      expect(await repo.isBookmarked('lesson-grammar'), isTrue);
      await repo.saveNote('lesson-grammar', 'My private learning note');
      await repo.mergeCloudData('notes', 'lesson-grammar', {
        'text': 'Older note',
        'updatedAt': '2026-10-01T00:00:00Z',
      });
      expect(await repo.note('lesson-grammar'), 'My private learning note');
      await repo.saveNote('lesson-grammar', '');
      expect(await repo.note('lesson-grammar'), '');
      await repo.saveSession({
        'index': 2,
        'answers': {
          'q1': ['a'],
        },
      });
      expect((await repo.loadSession())?['index'], 2);
      await repo.saveHistory(
        HistoryEntry(
          id: 'history1',
          title: 'Practice',
          exam: 'jlpt',
          level: 'N5',
          startedAt: clock,
          durationSeconds: 120,
          total: 2,
          correct: 1,
          skipped: 1,
        ),
      );
      expect((await repo.history()).single.accuracy, 0.5);
      await repo.clearSession();
      expect(await repo.loadSession(), isNull);
    });
    test('transactional updates retain study data; conflicting package rolls back entirely', () async {
      await repo.toggleBookmark('test-0');
      await repo.saveNote('test-0', 'Retain this');
      await repo.recordAttempt(sample(0), ['a']);
      final (bytes, manifest) = compressPack(
        packJson([sample(0, prompt: '新しい学校の質問')], version: 2),
      );
      await repo.importPack(bytes, manifest);
      expect((await repo.questions()).length, 1);
      expect(await repo.isBookmarked('test-0'), isTrue);
      expect(await repo.note('test-0'), 'Retain this');
      expect((await repo.stats()).total, 1);
      final (badBytes, badManifest) = compressPack(
        packJson([sample(0, prompt: '別のパックの質問'), sample(55)], id: 'other-pack'),
      );
      await expectLater(
        repo.importPack(badBytes, badManifest),
        throwsA(anything),
      );
      expect((await repo.installedPackages()).length, 1);
      expect(await repo.question('test-55'), isNull);
      expect((await repo.question('test-0'))?.prompt, '新しい学校の質問');
      final (oldBytes, oldManifest) = compressPack(starter);
      await expectLater(
        repo.importPack(oldBytes, oldManifest),
        throwsA(isA<ContentValidationException>()),
      );
    });
    test(
      'active sessions block package update, delete and restore until cleared',
      () async {
        final (bytes, manifest) = compressPack(
          packJson([
            sample(0, prompt: 'Reviewed replacement question'),
          ], version: 2),
        );
        await repo.saveSession({
          'id': 'protected-session',
          'questionIds': ['test-0'],
        });
        await expectLater(repo.importPack(bytes, manifest), throwsStateError);
        await expectLater(repo.deletePack('test-pack'), throwsStateError);
        expect((await repo.questions()).length, 12);
        expect((await repo.installedPackages()).single.manifest.version, 1);
        expect((await repo.loadSession())?['id'], 'protected-session');
        await repo.clearSession();
        await repo.importPack(bytes, manifest);
        expect((await repo.installedPackages()).single.manifest.version, 2);
        expect(
          (await repo.questions()).single.prompt,
          'Reviewed replacement question',
        );
        await repo.deletePack('test-pack');
        expect(await repo.questions(), isEmpty);
        await repo.saveSession({
          'id': 'restore-race-session',
          'questionIds': ['test-0'],
        });
        await expectLater(repo.restoreStarter(), throwsStateError);
        expect(await repo.questions(), isEmpty);
        expect((await repo.loadSession())?['id'], 'restore-race-session');
        await repo.clearSession();
        await repo.restoreStarter();
        expect((await repo.questions()).length, 12);
        expect((await repo.installedPackages()).single.manifest.version, 1);
      },
    );
    test('deleting personal data preserves downloaded content', () async {
      await repo.recordAttempt(sample(0), ['a']);
      await repo.toggleBookmark('test-0');
      await repo.saveNote('test-0', 'Private');
      await repo.saveSession({'index': 1});
      await repo.clearUserData();
      expect((await repo.stats()).total, 0);
      expect(await repo.pendingSync(), isEmpty);
      expect(await repo.isBookmarked('test-0'), isFalse);
      expect(await repo.note('test-0'), '');
      expect(await repo.loadSession(), isNull);
      expect((await repo.questions()).length, 12);
    });
  });
  test('file SQLite survives process-style reopening, and deleted starter is not reimported', () async {
    final directory = await Directory.systemTemp.createTemp('michi-db-test-');
    final file = File('${directory.path}/study.sqlite');
    final starter = packJson([sample(1)]);
    StudyRepository open() => StudyRepository(
      database: StudyDatabase.forTesting(NativeDatabase(file)),
      starterLoader: () async => jsonEncode(starter),
    );
    var repo = open();
    await repo.initialize();
    await repo.saveNote('test-1', 'Persistent note');
    await repo.recordAttempt(sample(1), ['a']);
    await repo.saveMedia('media/test.wav', Uint8List.fromList([1, 2, 3]));
    await repo.close();
    repo = open();
    expect(await repo.note('test-1'), 'Persistent note');
    expect((await repo.stats()).total, 1);
    expect(await repo.readMedia('media/test.wav'), [1, 2, 3]);
    await repo.deletePack('test-pack');
    await repo.close();
    repo = open();
    expect(await repo.questions(), isEmpty);
    expect(await repo.note('test-1'), 'Persistent note');
    await repo.restoreStarter();
    expect((await repo.questions()).length, 1);
    await repo.close();
    await directory.delete(recursive: true);
  });
}
