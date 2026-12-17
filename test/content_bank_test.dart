import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/content_bank.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/models.dart';
import 'package:michi/core/study_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StudyDatabase database;
  late StudyRepository repository;
  late BundledQuestionBank bank;

  setUp(() {
    database = StudyDatabase.forTesting(NativeDatabase.memory());
    repository = StudyRepository(database: database, seedStarter: false);
    bank = BundledQuestionBank(repository);
  });
  tearDown(() => database.close());

  test(
    'all courses load the declared sections and bundle their recordings',
    () async {
      var total = 0;
      for (final course in BankCourse.values) {
        for (final section in BankSection.values) {
          final status = await bank.status(course, section);
          expect(status.available, isTrue, reason: section.assetPath(course));
          expect(
            status.count,
            section.expectedCount,
            reason: section.assetPath(course),
          );
          expect(status.downloaded, isFalse);
          total += status.count;
        }
      }
      expect(total, 10000);

      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final recordings = manifest.listAssets().where((path) {
        return path.startsWith('content/') && path.endsWith('.mp3');
      });
      expect(recordings.length, 2000);
      for (final path in recordings) {
        expect(await File(path).length(), greaterThan(0), reason: path);
      }
    },
  );

  test(
    'a section download preserves practice, scores and saved data',
    () async {
      const course = BankCourse.n5;
      const section = BankSection.listening;
      await repository.saveSession({
        'questionIds': ['legacy-question'],
      });
      await Future.wait([
        bank.download(course, section),
        bank.questions(course, section),
      ]);
      expect(await repository.loadSession(), {
        'questionIds': ['legacy-question'],
      });

      final reopenedBank = BundledQuestionBank(
        StudyRepository(
          database: database,
          preserveExistingLibrary: true,
          starterLoader: () =>
              throw StateError('Existing library was overwritten'),
        ),
      );
      expect((await reopenedBank.status(course, section)).downloaded, isTrue);
      expect(
        (await reopenedBank.status(course, BankSection.vocabulary)).downloaded,
        isFalse,
      );
      final questions = await reopenedBank.questions(course, section);
      expect(questions.length, 250);
      final question = questions.first;
      final storedQuestion = await repository.question(question.id);
      expect(storedQuestion?.toJson(), question.toJson());
      final listeningReview = await repository.questions(
        exam: 'jlpt',
        level: 'N5',
        category: 'Listening',
        limit: 500,
      );
      expect(listeningReview.map((item) => item.id), contains(question.id));
      expect(question.options, hasLength(4));
      expect(
        question.options.every(
          (option) =>
              !option.text.contains('\n') &&
              !RegExp(r'[A-Za-z]').hasMatch(option.text),
        ),
        isTrue,
      );
      final raw = jsonDecode(
        await rootBundle.loadString(section.assetPath(course)),
      ) as List;
      final originalIndex = (raw.first as Map)['correctIndex'] as int;
      expect(
        scoreAnswer(question, [question.options[originalIndex].id]),
        isTrue,
      );
      final wrong = question.options[(originalIndex + 1) % 4].id;
      expect(scoreAnswer(question, [wrong]), isFalse);
      await repository.recordAttempt(question, [wrong]);
      await repository.toggleBookmark(question.id);
      await repository.saveNote(question.id, 'Practice this again tomorrow.');

      expect(
        (await repository.questions(mistakesOnly: true)).single.id,
        question.id,
      );
      expect(
        (await repository.questions(bookmarksOnly: true)).single.id,
        question.id,
      );
      expect(
        await repository.note(question.id),
        'Practice this again tomorrow.',
      );
      expect((await repository.stats()).xp, 4);
    },
  );
}
