import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/firebase/online_library.dart';
import 'package:michi/core/study_repository.dart';
import 'package:michi/features/content/content_validator.dart';

String digest(String value) => sha256.convert(utf8.encode(value)).toString();

class Fixture {
  Fixture({
    int revision = 2,
    void Function(List<Map<String, dynamic>>, Map<String, dynamic>)? change,
  }) {
    final starter = jsonDecode(
      File('assets/content/starter.json').readAsStringSync(),
    ) as Map;
    final questions = (starter['questions'] as List)
        .map((raw) => Map<String, dynamic>.from(raw as Map))
        .toList();
    final catalog = jsonDecode(
      File('assets/content/catalog.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final key in ['lessons', 'vocabulary', 'kanji']) {
      for (final raw in catalog[key] as List) {
        (raw as Map)['reviewStatus'] = 'starter-reviewed';
        raw['isPublished'] = true;
      }
    }
    change?.call(questions, catalog);
    void page(String suffix, Map<String, dynamic> payload) {
      final text = jsonEncode(payload), id = 'r$revision-$suffix';
      pages[id] = {
        'schemaVersion': 1,
        'revision': revision,
        'isPublished': true,
        'payload': text,
        'checksum': digest(text),
      };
    }

    for (var start = 0; start < questions.length; start += 40) {
      page('questions-${start ~/ 40}', {
        'questions': questions.skip(start).take(40).toList(),
      });
    }
    page('catalog', {'catalog': catalog});
    manifestJson = {
      'schemaVersion': 1,
      'revision': revision,
      'isPublished': true,
      'reviewStatus': 'starter-reviewed',
      'academicReviewRequired': true,
      'questionCount': questions.length,
      'pageIds': pages.keys.toList(),
      'checksums': {
        for (final page in pages.entries) page.key: page.value['checksum'],
      },
      'contentChecksum': digest(
        pages.values.map((page) => page['checksum']).join('\n'),
      ),
    };
  }
  final pages = <String, Map<String, dynamic>>{};
  late final Map<String, dynamic> manifestJson;
  ValidatedOnlineLibrary validate() => validateOnlineLibrary(
    OnlineLibraryManifest.fromJson(manifestJson),
    pages,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  test('server library validates questions and all educational catalog data together', () {
    final library = Fixture().validate();
    expect(library.pack.questions.length, 100);
    expect(library.pack.manifest.id, 'michi-starter');
    expect(library.pack.manifest.version, 2);
    expect(library.catalog['lessons'], isNotEmpty);
    expect(library.catalog['vocabulary'], isNotEmpty);
    expect(library.catalog['kanji'], isNotEmpty);
  });

  test(
    'missing, tampered, duplicate and unpublished server pages fail closed',
    () {
      final missing = Fixture()..pages.remove('r2-catalog');
      expect(missing.validate, throwsA(isA<ContentValidationException>()));
      final tampered = Fixture();
      tampered.pages['r2-questions-0']!['payload'] = '{}';
      expect(tampered.validate, throwsA(isA<ContentValidationException>()));
      final unpublished = Fixture();
      unpublished.pages['r2-catalog']!['isPublished'] = false;
      expect(unpublished.validate, throwsA(isA<ContentValidationException>()));
      final duplicate = Fixture();
      (duplicate.manifestJson['pageIds'] as List).add('r2-catalog');
      expect(duplicate.validate, throwsA(isA<ContentValidationException>()));
    },
  );

  test(
    'pilot state never permits draft, restricted or broken-answer questions',
    () {
      for (final change
          in <void Function(List<Map<String, dynamic>>, Map<String, dynamic>)>[
            (questions, _) => questions.first['reviewStatus'] = 'draft',
            (questions, _) => questions.first['copyrightStatus'] = 'restricted',
            (questions, _) => questions.first['copyrightStatus'] = 'licensed',
            (questions, _) => questions.first['isPublished'] = false,
            (questions, _) =>
                questions.first['correctAnswers'] = ['missing-option'],
            (questions, _) => questions.last['id'] = questions.first['id'],
          ]) {
        expect(
          Fixture(change: change).validate,
          throwsA(isA<ContentValidationException>()),
        );
      }
    },
  );

  test(
    'catalog publication and question references validate before import',
    () {
      final draft = Fixture(
        change: (_, catalog) =>
            (catalog['lessons'] as List).first['reviewStatus'] = 'draft',
      );
      expect(draft.validate, throwsA(isA<ContentValidationException>()));
      final reference = Fixture(
        change: (_, catalog) =>
            (catalog['lessons'] as List).first['questionIds'] = ['absent'],
      );
      expect(reference.validate, throwsA(isA<ContentValidationException>()));
      final source = Fixture(
        change: (_, catalog) => (catalog['sources'] as List).first['url'] =
            'http://example.invalid',
      );
      expect(source.validate, throwsA(isA<ContentValidationException>()));
    },
  );

  test(
    'online repository never silently loads or restores bundled content',
    () async {
      var called = false;
      final repo = StudyRepository(
        database: StudyDatabase.forTesting(NativeDatabase.memory()),
        seedStarter: false,
        starterLoader: () async {
          called = true;
          throw StateError('No bundled fallback');
        },
      );
      addTearDown(repo.close);
      expect(await repo.questions(), isEmpty);
      expect(called, false);
      expect(repo.restoreStarter(), throwsStateError);
      final receipt = await repo.importOnlineLibrary(Fixture().validate());
      expect(receipt.updated, true);
      expect(receipt.questionCount, 100);
      expect((await repo.questions(limit: 500)).length, 100);
      expect(called, false);
    },
  );

  test('compatible online expansion preserves the exact saved session and study data', () async {
    final repo = StudyRepository(
      database: StudyDatabase.forTesting(NativeDatabase.memory()),
      seedStarter: false,
    );
    addTearDown(repo.close);
    final original = Fixture().validate();
    await repo.importOnlineLibrary(original);
    final active = original.pack.questions.take(2).toList();
    final session = {
      'id': 'keep-this-session',
      'mode': 'timed',
      'questionIds': active.map((q) => q.id).toList(),
      'answers': {
        active.first.id: [active.first.options.last.id],
      },
      'optionOrder': {
        for (final q in active)
          q.id: q.options.reversed.map((option) => option.id).toList(),
      },
      'checked': [active.first.id],
      'index': 1,
      'startedAt': '2026-10-15T12:00:00Z',
      'deadline': '2026-10-15T12:20:00Z',
      'audioPlayed': [active.first.id],
    };
    await repo.saveSession(session);
    await repo.saveNote(active.first.id, 'Keep my study note');
    await repo.toggleBookmark(active.last.id);
    final storedBefore =
        (await repo.database
                .customSelect("SELECT json FROM local_state WHERE id='session'")
                .getSingle())
            .read<String>('json');
    final update = Fixture(
      revision: 3,
      change: (questions, _) {
        // New questions and changes outside the saved session are safe.
        questions[2]['prompt'] = '今回の追加練習では何を勉強しますか。';
        final template = questions.first;
        for (var i = 0; i < 200; i++) {
          questions.add({
            ...template,
            'id': 'compatible-extra-$i',
            'prompt': '追加の練習 $i：${template['prompt']}',
          });
        }
      },
    ).validate();
    final installed = await repo.importOnlineLibrary(update);
    expect(installed.updated, true);
    expect(installed.updateDeferred, false);
    expect(installed.revision, 3);
    expect(installed.questionCount, 300);
    expect((await repo.questions(limit: 500)).length, 300);
    expect(await repo.loadSession(), session);
    final storedAfter =
        (await repo.database
                .customSelect("SELECT json FROM local_state WHERE id='session'")
                .getSingle())
            .read<String>('json');
    expect(storedAfter, storedBefore);
    for (final q in active) {
      expect((await repo.question(q.id))!.toJson(), q.toJson());
    }
    expect(await repo.note(active.first.id), 'Keep my study note');
    expect(await repo.isBookmarked(active.last.id), true);
    // The narrow online exception does not allow content deletion.
    await expectLater(repo.deletePack('michi-starter'), throwsStateError);
  });

  test(
    'a changed active question defers the revision and preserves learner notes',
    () async {
      final repo = StudyRepository(
        database: StudyDatabase.forTesting(NativeDatabase.memory()),
        seedStarter: false,
      );
      addTearDown(repo.close);
      await repo.importOnlineLibrary(Fixture().validate());
      await repo.saveNote('jlpt-n5-001', 'Keep my study note');
      await repo.saveSession({
        'questionIds': ['jlpt-n5-001'],
      });
      final update = Fixture(
        revision: 3,
        change: (questions, _) =>
            questions.first['prompt'] = '新しい問題：朝の反対はどれですか。',
      ).validate();
      final deferred = await repo.importOnlineLibrary(update);
      expect(deferred.updateDeferred, true);
      expect(deferred.revision, 2);
      expect((await repo.question('jlpt-n5-001'))!.prompt, '「あさ」の反対はどれですか。');
      await repo.clearSession();
      final installed = await repo.importOnlineLibrary(update);
      expect(installed.revision, 3);
      expect(installed.updated, true);
      expect((await repo.question('jlpt-n5-001'))!.prompt, startsWith('新しい問題'));
      expect(await repo.note('jlpt-n5-001'), 'Keep my study note');
    },
  );

  test(
    'active answer, option order, media, version and removal changes defer',
    () async {
      final repo = StudyRepository(
        database: StudyDatabase.forTesting(NativeDatabase.memory()),
        seedStarter: false,
      );
      addTearDown(repo.close);
      await repo.importOnlineLibrary(Fixture().validate());
      final session = {
        'questionIds': ['jlpt-n5-001'],
        'answers': {
          'jlpt-n5-001': ['b'],
        },
        'optionOrder': {
          'jlpt-n5-001': ['d', 'b', 'c', 'a'],
        },
        'deadline': '2026-10-15T12:20:00Z',
      };
      await repo.saveSession(session);
      final changes =
          <void Function(List<Map<String, dynamic>>, Map<String, dynamic>)>[
            (questions, _) {
              final question = questions.first;
              final correct = (question['correctAnswers'] as List).first;
              question['correctAnswers'] = [
                (question['options'] as List).cast<Map>().firstWhere(
                  (option) => option['id'] != correct,
                )['id'],
              ];
            },
            (questions, _) => questions.first['options'] =
                (questions.first['options'] as List).reversed.toList(),
            (questions, _) =>
                questions.first['imageAsset'] = 'media/new-question-image.png',
            (questions, _) => questions.first['version'] = 2,
            (questions, catalog) {
              questions.removeWhere((q) => q['id'] == 'jlpt-n5-001');
              for (final raw in catalog['lessons'] as List) {
                (raw as Map)['questionIds'] = (raw['questionIds'] as List)
                    .where((id) => id != 'jlpt-n5-001')
                    .toList();
              }
            },
          ];
      for (final change in changes) {
        final receipt = await repo.importOnlineLibrary(
          Fixture(revision: 3, change: change).validate(),
        );
        expect(receipt.updateDeferred, true);
        expect(receipt.updated, false);
        expect(receipt.revision, 2);
        expect((await repo.questions(limit: 500)).length, 100);
        expect(await repo.loadSession(), session);
      }
    },
  );

  test(
    'compatible library updates preserve paused track answers exactly',
    () async {
      final repo = StudyRepository(
        database: StudyDatabase.forTesting(NativeDatabase.memory()),
        seedStarter: false,
      );
      addTearDown(repo.close);
      await repo.importOnlineLibrary(Fixture().validate());
      final paused = <String, dynamic>{
        'id': 'paused-n5',
        'exam': 'jlpt',
        'level': 'N5',
        'questionIds': ['jlpt-n5-001'],
        'answers': {
          'jlpt-n5-001': ['b'],
        },
        'optionOrder': {
          'jlpt-n5-001': ['d', 'b', 'c', 'a'],
        },
        'index': 0,
      };
      await repo.activateStudySession(paused);
      await repo.pauseActiveSession();
      final receipt = await repo.importOnlineLibrary(
        Fixture(revision: 3).validate(),
      );
      expect(receipt.updated, true);
      expect(receipt.updateDeferred, false);
      expect(await repo.loadSession(), isNull);
      expect(await repo.loadSessionForTrack(exam: 'jlpt', level: 'N5'), paused);
    },
  );

  test('changing a paused track question defers the library update', () async {
    final repo = StudyRepository(
      database: StudyDatabase.forTesting(NativeDatabase.memory()),
      seedStarter: false,
    );
    addTearDown(repo.close);
    await repo.importOnlineLibrary(Fixture().validate());
    final paused = <String, dynamic>{
      'id': 'paused-n5',
      'exam': 'jlpt',
      'level': 'N5',
      'questionIds': ['jlpt-n5-001'],
      'answers': {
        'jlpt-n5-001': ['b'],
      },
    };
    await repo.activateStudySession(paused);
    await repo.pauseActiveSession();
    final receipt = await repo.importOnlineLibrary(
      Fixture(
        revision: 3,
        change: (questions, _) =>
            questions.first['prompt'] = '新しい問題：朝の反対はどれですか。',
      ).validate(),
    );
    expect(receipt.updateDeferred, true);
    expect(receipt.revision, 2);
    expect(await repo.loadSessionForTrack(exam: 'jlpt', level: 'N5'), paused);
    expect((await repo.question('jlpt-n5-001'))!.prompt, '「あさ」の反対はどれですか。');
  });

  test('server revision downgrade or checksum rewrite cannot replace installed content', () async {
    final repo = StudyRepository(
      database: StudyDatabase.forTesting(NativeDatabase.memory()),
      seedStarter: false,
    );
    addTearDown(repo.close);
    await repo.importOnlineLibrary(Fixture(revision: 3).validate());
    await expectLater(
      repo.importOnlineLibrary(Fixture().validate()),
      throwsA(isA<ContentValidationException>()),
    );
    final rewrite = Fixture(
      revision: 3,
      change: (questions, _) =>
          questions.first['prompt'] = 'Changed without a revision',
    ).validate();
    await expectLater(
      repo.importOnlineLibrary(rewrite),
      throwsA(isA<ContentValidationException>()),
    );
    expect((await repo.question('jlpt-n5-001'))!.prompt, '「あさ」の反対はどれですか。');
    expect((await repo.questions(limit: 500)).length, 100);
  });
}
