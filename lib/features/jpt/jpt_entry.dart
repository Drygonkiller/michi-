import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_controller.dart';
import '../../core/models.dart';
import '../../core/study_repository.dart';
import '../practice/session_screen.dart';
import '../practice/study_course_picker.dart';
import 'jpt_audio_controller.dart';
import 'jpt_models.dart';
import 'jpt_repository.dart';
import 'jpt_screens.dart';

/// Apply the existing app-wide internet gate to an already-playing recording.
class NetworkBoundJptAudioController extends JptAudioController {
  NetworkBoundJptAudioController(this.app, {super.backend}) {
    app.addListener(_connectionChanged);
  }
  final AppController app;

  void _connectionChanged() {
    if (!app.onlineReady) unawaited(stop());
  }

  @override
  void dispose() {
    app.removeListener(_connectionChanged);
    super.dispose();
  }
}

/// The JPT feature writes to the same attempts, reviews, history and sync
/// outbox as every existing study mode. Stable IDs make retries idempotent.
class JptProgressRecorder {
  const JptProgressRecorder(this.study, this.media);
  final StudyRepository study;
  final JptRepository media;

  Future<StudyQuestion> snapshot(JptQuestion question) async {
    Future<String?> address(String? path) async {
      if (path == null) return null;
      try {
        return await media.resolveMediaUrl(path);
      } catch (_) {
        // A broken media address must not prevent saving an answered item.
        return null;
      }
    }

    final image = await address(question.imagePath);
    final audio = await address(question.audioPath);
    return StudyQuestion(
      id: question.id,
      exam: 'jpt',
      level: question.level,
      category: switch (question.studyCategory) {
        'reading' => 'Reading',
        'grammar' => 'Grammar',
        'listening' => 'Listening',
        _ => 'Vocabulary',
      },
      type: image != null && audio != null
          ? 'audioImage'
          : image != null
          ? 'image'
          : audio != null
          ? 'audio'
          : 'single',
      prompt: question.promptText?.trim().isNotEmpty == true
          ? question.promptText!
          : 'Listen and choose the correct answer.',
      options: [
        for (var i = 0; i < question.options.length; i++)
          QuestionOption(id: '$i', text: question.options[i]),
      ],
      correctAnswers: ['${question.correctIndex}'],
      explanations: {
        ...question.explanation,
        if (question.explanation['en']?.trim().isNotEmpty != true)
          'en': 'The marked option is the correct answer.',
      },
      imageAsset: image,
      audioAsset: audio,
      tags: [
        'JPT',
        question.category ?? question.questionType,
        question.sourceType,
      ],
      sourceType: question.sourceType,
      copyrightStatus: question.rightsStatus,
      sourceReference: '${question.sourceTest} Q${question.sourceQuestionNo}',
    );
  }

  Future<void> recordAnswer(JptAnswerEvent event) async {
    final question = await snapshot(event.question);
    await study.cacheJptQuestions([question]);
    await study.recordAttempt(
      question,
      ['${event.selectedIndex}'],
      attemptId: '${event.sessionId}_${question.id}',
      studiedAt: event.answeredAt,
      seconds: event.elapsed.inSeconds,
    );
  }

  Future<void> recordCompletion(JptQuizResult result) async {
    final questions = [
      for (final question in result.questions) await snapshot(question),
    ];
    await study.cacheJptQuestions(questions);
    final score = result.score;
    await study.saveHistory(
      HistoryEntry(
        id: result.sessionId,
        title:
            'JPT ${result.level} · ${score.marksScored}/${score.totalPossible} marks',
        exam: 'jpt',
        level: result.level,
        startedAt: result.startedAt,
        durationSeconds: result.finishedAt
            .difference(result.startedAt)
            .inSeconds
            .clamp(0, 7200 * questions.length),
        total: questions.length,
        correct: score.correct,
        skipped: questions.length - result.answers.length,
        answers: result.answers.map((id, index) => MapEntry(id, ['$index'])),
        questionIds: questions.map((question) => question.id).toList(),
      ),
    );
  }
}

class JptEntryScreen extends ConsumerStatefulWidget {
  const JptEntryScreen({super.key});

  @override
  ConsumerState<JptEntryScreen> createState() => _JptEntryState();
}

class _JptEntryState extends ConsumerState<JptEntryScreen> {
  JptRepository? _repository;
  JptProgressRecorder? _progress;

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    if (!app.onlineReady || !app.gateway.configured) {
      // The application's existing OnlineGate supplies reconnect/retry UI.
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final repository = _repository ??= FirebaseJptRepository();
    final progress = _progress ??= JptProgressRecorder(app.repo, repository);
    return JptLevelsScreen(
      repository: repository,
      languageCode: app.language,
      explanationLanguageCode: app.explanationLanguage,
      audioFactory: () => NetworkBoundJptAudioController(app),
      onChangeCourse: (context, fromQuiz) async {
        final course = await chooseStudyCourse(
          context,
          app,
          current: const StudyCourse(exam: 'jpt'),
          description: 'Choose any course. Your answered questions remain in your progress.',
        );
        if (course == null || !context.mounted) return;
        if (course.exam == 'jpt') {
          if (fromQuiz) Navigator.of(context).pop();
          return;
        }
        await applyStudyCourse(app, course);
        if (!context.mounted) return;
        await startStudy(
          context,
          app,
          exam: course.exam,
          level: course.level,
          fieldId: course.fieldId,
          resumeWithoutPrompt: true,
          replaceRoute: true,
        );
      },
      onAnswer: (answer) async {
        if (!app.onlineReady) {
          throw StateError('An internet connection is required.');
        }
        await progress.recordAnswer(answer);
        await app.refresh();
        unawaited(app.sync());
      },
      onComplete: (result) async {
        if (!app.onlineReady) {
          throw StateError('An internet connection is required.');
        }
        await progress.recordCompletion(result);
        await app.refresh();
        unawaited(app.sync());
      },
    );
  }
}
