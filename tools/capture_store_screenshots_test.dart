// Reproducible, private-data-free store screenshots of the actual Flutter UI.
// Run from the Flutter project with:
// flutter test tools/capture_store_screenshots_test.dart --concurrency=1
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/theme/app_theme.dart';
import 'package:michi/features/downloads/online_library_screen.dart';
import 'package:michi/features/home/home_screen.dart';
import 'package:michi/features/practice/question_renderer.dart';
import 'package:michi/features/practice/session_screen.dart';

import '../test/online_library_test.dart' show Fixture;
import '../test/support/guest_test_support.dart';

void main() {
  testWidgets('capture seven real app screens for the store listing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(405, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
    final fixture = await tester.runAsync(
      () => GuestFixture.create(onboarded: true),
    );
    final demo = fixture!;
    await demo.app.prefs.setString('name', 'Learner');
    await demo.app.prefs.setString('exam', 'jlpt');
    await demo.app.prefs.setString('level', 'N5');
    await demo.app.prefs.setInt('goal', 20);
    final completeLibrary = Fixture(
      change: (questions, catalog) {
        for (final file in ['expanded-jlpt.json', 'expanded-workplace.json']) {
          final pack = jsonDecode(
            File('assets/content/$file').readAsStringSync(),
          ) as Map;
          questions.addAll(
            (pack['questions'] as List).map(
              (q) => Map<String, dynamic>.from(q as Map),
            ),
          );
        }
      },
    ).validate();
    await tester.runAsync(() => demo.repo.importOnlineLibrary(completeLibrary));
    demo.app.catalog = completeLibrary.catalog;
    demo.app.onlineQuestionCount = completeLibrary.pack.questions.length;
    demo.app.onlineLibraryRevision = 2;
    expect(demo.app.onlineQuestionCount, 300);
    final directory = Directory('../Michi-Store-Listing/raw-screenshots')
      ..createSync(recursive: true);
    final boundaryKey = GlobalKey();
    final captures = <Map<String, dynamic>>[];

    Future<void> capture(String file, String screen, String detail) async {
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final boundary =
          boundaryKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 8 / 3);
        expect(image.width, 1080);
        expect(image.height, 1920);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('${directory.path}/$file').writeAsBytesSync(
          data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        image.dispose();
      });
      captures.add({'file': file, 'screen': screen, 'detail': detail});
    }

    void scrollTop() {
      tester.state<ScrollableState>(pageScrollable).position.jumpTo(0);
    }

    await tester.pumpWidget(
      RepaintBoundary(key: boundaryKey, child: demo.widget),
    );
    await tester.pumpAndSettle();
    await pumpFuture(
      tester,
      startStudy(
        tester.element(find.byType(HomeScreen)),
        demo.app,
        count: 5,
        ids: const [
          'jlpt-n5-006',
          'jlpt-n5-002',
          'jlpt-n5-003',
          'jlpt-n5-004',
          'jlpt-n5-011',
        ],
      ),
    );
    await pumpUntil(
      tester,
      () => find.byType(QuestionRenderer).evaluate().isNotEmpty,
    );
    for (var index = 0; index < 5; index++) {
      await answerCurrentQuestion(tester, demo);
      if (index == 0) {
        scrollTop();
        await capture(
          '05-answer-explanation.png',
          'Quick practice · checked answer',
          'Actual original JLPT N5 cat-reading question, answered correctly through its real TextField and Check answer control.',
        );
      }
      await tapText(
        tester,
        index == 4 ? 'Finish & see results' : 'Next question',
      );
      if (index < 4) {
        await pumpUntil(tester, () {
          final rendered = find.byType(QuestionRenderer);
          return rendered.evaluate().isNotEmpty &&
              tester.widget<QuestionRenderer>(rendered).question.id ==
                  [
                    'jlpt-n5-006',
                    'jlpt-n5-002',
                    'jlpt-n5-003',
                    'jlpt-n5-004',
                    'jlpt-n5-011',
                  ][index + 1];
        });
      }
    }
    await tapText(tester, 'Submit');
    await pumpUntil(
      tester,
      () => find.text('Your results').evaluate().isNotEmpty,
    );
    await pumpFuture(tester, demo.app.refresh());
    expect(demo.app.stats!.total, 5);
    expect(demo.app.stats!.correct, 5);
    final router = GoRouter.of(tester.element(find.byType(ResultsScreen)));
    router.go('/home');
    await tester.pumpAndSettle();
    await capture(
      '01-home.png',
      'Home',
      'Neutral Learner profile with five correctly completed sample practice questions. No signed-in account or ad creative.',
    );
    router.go('/learn');
    await tester.pumpAndSettle();
    await capture(
      '02-learn.png',
      'Learn · JLPT N5 lessons',
      'Actual Learn screen with study-track chips and the original lesson catalog.',
    );
    router.go('/practice');
    await tester.pumpAndSettle();
    await capture(
      '04-practice.png',
      'Practice',
      'Actual practice screen with question counts and daily challenge.',
    );
    router.push('/flashcards?category=Kanji');
    await pumpUntil(
      tester,
      () => find.text('Reveal answer').evaluate().isNotEmpty,
    );
    await capture(
      '06-kanji-flashcards.png',
      'Kanji flashcards',
      'Actual flashcard screen using original JLPT N5 kanji practice content. The answer is unrevealed.',
    );
    router.go('/progress');
    await tester.pumpAndSettle();
    await capture(
      '07-progress.png',
      'Progress',
      'Actual stats generated by the five sample answers completed in this isolated capture session. Practice accuracy is not an official exam score.',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    // The first ProviderScope owns and disposes its controller on unmount.
    // Reuse only the still-open isolated repository with a new controller.
    final libraryApp =
        AppController(demo.repo, demo.app.gateway, demo.app.prefs)
          ..catalog = completeLibrary.catalog
          ..onlineQuestionCount = 300
          ..onlineLibraryRevision = 2;
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: ProviderScope(
          overrides: [appProvider.overrideWith((ref) => libraryApp)],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: michiTheme(Brightness.light),
            home: const OnlineLibraryScreen(),
          ),
        ),
      ),
    );
    await pumpUntil(tester, () => find.text('JLPT N1').evaluate().isNotEmpty);
    await capture(
      '03-question-library.png',
      'Question library',
      'Unmodified production OnlineLibraryScreen mounted directly with the actual validated 300-question catalog. No server, consent, or connection result is simulated in the image.',
    );
    expect(captures.length, 7);
    captures.sort(
      (a, b) => (a['file'] as String).compareTo(b['file'] as String),
    );
    File('${directory.parent.path}/screenshot-capture-metadata.json')
        .writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert({
            'schemaVersion': 1,
            'date': '2026-10-15',
            'source': 'Actual Michi Flutter widgets and production theme',
            'method': 'Flutter widget test RenderRepaintBoundary.toImage',
            'logicalSize': {'width': 405, 'height': 720},
            'pixelSize': {'width': 1080, 'height': 1920},
            'fixture': 'In-memory SQLite with the actual 300 original published questions and catalog; neutral Learner identity; ads disabled',
            'studyData': 'Five original questions answered and submitted through the actual app controls in this isolated session',
            'privateData': false,
            'liveAccount': false,
            'liveAds': false,
            'aiGeneratedScreens': false,
            'captures': captures,
          }),
        );
    await closeFixture(tester, demo);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
