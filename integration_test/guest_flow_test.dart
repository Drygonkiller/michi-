import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/study_repository.dart';

import '../test/support/guest_test_support.dart';

/// Run on a connected Android/iOS device with:
/// `flutter test integration_test/guest_flow_test.dart -d DEVICE_ID`
/// An isolated on-device file tests native SQLite persistence without changing
/// the learner's real database. Firebase remains unconfigured in this fixture.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native guest can onboard, study and reopen persistent results and choices',
    (tester) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('michi-device-qa-'),
      ))!;
      final file = File('${directory.path}/study.sqlite');
      final fixture = (await tester.runAsync(
        () => GuestFixture.create(
          database: StudyDatabase.forTesting(NativeDatabase(file)),
        ),
      ))!;
      await tester.pumpWidget(fixture.widget);
      await tester.pumpAndSettle();
      await completeOnboarding(tester);
      if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
      await tester.pumpAndSettle();
      final platform = Platform.isAndroid ? 'android' : 'ios';
      await binding.takeScreenshot('$platform-home');
      await completeFiveQuestionPractice(
        tester,
        fixture,
        onFirstQuestion: () async {
          await tester.pumpAndSettle();
          await binding.takeScreenshot('$platform-question');
        },
      );
      expect(fixture.app.gateway.configured, isFalse);
      expect(fixture.app.stats?.total, 5);
      final completed = (await pumpFuture(
        tester,
        fixture.repo.history(),
      )).single;
      expect(completed.optionOrder.keys.toSet(), completed.questionIds.toSet());
      for (final id in completed.questionIds) {
        final q = (await pumpFuture(tester, fixture.repo.question(id)))!;
        expect(
          completed.optionOrder[id]!.toSet(),
          q.options.map((o) => o.id).toSet(),
        );
      }
      final questionId = completed.questionIds.first;
      await pumpFuture(
        tester,
        fixture.repo.saveNote(questionId, 'Device QA note'),
      );
      await pumpFuture(tester, fixture.repo.toggleBookmark(questionId));
      final resume = {
        'id': 'device-resume-qa',
        'questionIds': completed.questionIds,
        'optionOrder': completed.optionOrder,
        'answers': completed.answers,
        'checked': completed.questionIds,
        'index': 3,
      };
      await pumpFuture(tester, fixture.repo.saveSession(resume));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await pumpFuture(tester, fixture.repo.close());
      final reopened = StudyRepository(
        database: StudyDatabase.forTesting(NativeDatabase(file)),
      );
      await pumpFuture(tester, reopened.initialize());
      expect(
        (await pumpFuture(tester, reopened.history())).single.toJson(),
        completed.toJson(),
      );
      expect(await pumpFuture(tester, reopened.loadSession()), resume);
      expect(
        await pumpFuture(tester, reopened.note(questionId)),
        'Device QA note',
      );
      expect(
        await pumpFuture(tester, reopened.isBookmarked(questionId)),
        isTrue,
      );
      expect((await pumpFuture(tester, reopened.stats())).total, 5);
      expect(
        (await pumpFuture(tester, reopened.questions(limit: 500))).length,
        100,
      );
      await pumpFuture(tester, reopened.close());
      await tester.runAsync(() => directory.delete(recursive: true));
    },
  );
}
