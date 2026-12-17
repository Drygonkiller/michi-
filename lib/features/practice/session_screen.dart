import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_controller.dart';
import '../../core/models.dart';
import '../../core/study_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/localized_text.dart';
import '../../shared/widgets.dart';
import '../../shared/preparation_banner.dart';
import 'question_renderer.dart';
import 'option_order.dart';
import 'audio_policy.dart';
import 'study_course_picker.dart';

final _startingStudy = Expando<bool>('Michi study creation');

void _openSession(BuildContext context, {bool replace = false}) {
  if (!context.mounted) return;
  final router = GoRouter.of(context);
  if (replace) {
    router.pushReplacement('/session');
  } else if (router.routeInformationProvider.value.uri.path != '/session') {
    router.push('/session');
  }
}

Future<void> startStudy(
  BuildContext context,
  AppController app, {
  String mode = 'study',
  int count = 10,
  String? category,
  String? exam,
  String? level,
  String? fieldId,
  List<String>? ids,
  int? minutes,
  List<Map<String, dynamic>>? sections,
  bool resumeWithoutPrompt = false,
  bool replaceRoute = false,
  String selectionKey = '',
}) async {
  if (_startingStudy[app] == true) return;
  _startingStudy[app] = true;
  try {
    if (!context.mounted ||
        (!replaceRoute &&
            GoRouter.of(context).routeInformationProvider.value.uri.path ==
                '/session')) {
      return;
    }
    if (!await app.requireOnlineAccess()) return;
    if (!context.mounted) return;
    final targetExam = exam ?? app.exam;
    final targetLevel = targetExam == 'jlpt'
        ? (level ?? app.level)
        : targetExam == 'jpt'
        ? (level ?? '')
        : '';
    final targetField = targetExam == 'ssw' ? (fieldId ?? app.fieldId) : '';
    final old = await app.repo.loadSessionForTrack(
      exam: targetExam,
      level: targetLevel,
      fieldId: targetField,
      selectionKey: selectionKey,
    );
    if (!context.mounted) return;
    if (old != null) {
      final resume =
          resumeWithoutPrompt ||
          await confirm(
            context,
            'Resume your study?',
            'Your unfinished practice for this course is saved. Resume it, or choose another course any time.',
            action: 'Resume',
          );
      if (resume && context.mounted) {
        await app.repo.activateStudySession(old);
        if (context.mounted) _openSession(context, replace: replaceRoute);
      }
      return;
    }
    List<StudyQuestion> questions = [];
    if (ids != null && ids.isNotEmpty) {
      for (final id in ids) {
        final q = await app.repo.question(id);
        if (q != null) questions.add(q);
      }
    } else {
      questions = await app.repo.questions(
        exam: targetExam,
        level: targetExam == 'jlpt' ? (level ?? app.level) : null,
        fieldId: targetExam == 'ssw' ? (fieldId ?? app.fieldId) : null,
        category: category,
        limit: 200,
        mistakesOnly: mode == 'mistakes',
        bookmarksOnly: mode == 'bookmarks',
        dueOnly: mode == 'due',
      );
      questions.shuffle(Random());
      if (mode == 'daily') {
        final weak = await app.repo.questions(
          exam: targetExam,
          level: targetExam == 'jlpt' ? (level ?? app.level) : null,
          mistakesOnly: true,
          fieldId: targetExam == 'ssw' ? (fieldId ?? app.fieldId) : null,
          limit: 10,
        );
        final due = await app.repo.questions(
          exam: targetExam,
          level: targetExam == 'jlpt' ? (level ?? app.level) : null,
          dueOnly: true,
          fieldId: targetExam == 'ssw' ? (fieldId ?? app.fieldId) : null,
          limit: 10,
        );
        final unique = <String, StudyQuestion>{};
        for (final q in [...due, ...weak, ...questions]) {
          unique[q.id] = q;
        }
        questions = unique.values.toList();
      }
    }
    questions = questions.take(count).toList();
    if (!context.mounted) return;
    if (questions.isEmpty) {
      showMessage(
        context,
        mode == 'mistakes'
            ? 'No mistakes to review yet. Complete a practice session first.'
            : mode == 'due'
            ? 'No reviews due. Try a new practice session.'
            : 'No questions in this selection. Choose another category or download more content.',
      );
      return;
    }
    if (category == 'Listening' &&
        questions.every((q) => q.audioAsset == null)) {
      showMessage(
        context,
        'This starter pack has transcript exercises. Recorded listening packs can be added through the content manager.',
      );
    }
    final title = switch (mode) {
      'daily' => 'Daily challenge',
      'mistakes' => 'Mistake review',
      'bookmarks' => 'Bookmark review',
      'due' => 'Spaced review',
      'timed' => 'Timed practice',
      'mock' => 'Mock examination',
      _ => category ?? 'Quick practice',
    };
    final started = DateTime.now();
    await app.repo.activateStudySession({
      'id': started.microsecondsSinceEpoch.toString(),
      'title': title,
      'exam': targetExam,
      'level': targetLevel,
      'fieldId': targetField,
      'selectionKey': selectionKey,
      'mode': mode,
      'questionIds': questions.map((q) => q.id).toList(),
      'answers': <String, dynamic>{},
      'optionOrder': randomizeOptionOrder(questions),
      'checked': <String>[],
      'audioPlayed': <String>[],
      'index': 0,
      'startedAt': started.toIso8601String(),
      'sections': sections ?? [],
      'sectionIndex': 0,
      'deadline': sections != null && sections.isNotEmpty
          ? started
                .add(Duration(minutes: sections.first['minutes'] as int))
                .toIso8601String()
          : minutes == null
          ? null
          : started.add(Duration(minutes: minutes)).toIso8601String(),
    });
    if (context.mounted) _openSession(context, replace: replaceRoute);
  } catch (e) {
    if (context.mounted) {
      showMessage(
        context,
        app.tf('Could not start this session: {error}', {'error': e}),
      );
    }
  } finally {
    _startingStudy[app] = null;
  }
}

class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key});
  @override
  ConsumerState<SessionScreen> createState() => _SessionState();
}

class _SessionState extends ConsumerState<SessionScreen> {
  late final StudyRepository repo;
  Map<String, dynamic>? session;
  List<StudyQuestion> questions = [];
  Map<String, List<String>> answers = {};
  Map<String, List<String>> optionOrder = {};
  Set<String> checked = {};
  ExamAudioLedger audioLedger = ExamAudioLedger();
  int index = 0, remaining = 0;
  bool loading = true, submitting = false, bookmarked = false;
  bool transitioning = false;
  bool changingCourse = false;
  bool autoActionFailed = false;
  bool autosaveWarningShown = false;
  int sectionIndex = 0;
  List<Map<String, dynamic>> get sections =>
      (session?['sections'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
  int get sectionStart =>
      sections.isEmpty ? 0 : sections[sectionIndex]['startIndex'] as int;
  int get sectionEnd => sections.isEmpty
      ? questions.length
      : sections[sectionIndex]['endIndex'] as int;
  String? error;
  Timer? timer;
  Future<void> pendingSave = Future.value();
  bool get timed => ['timed', 'mock'].contains(session?['mode']);
  StudyQuestion get current => questions[index];
  @override
  void initState() {
    super.initState();
    repo = ref.read(appProvider).repo;
    load();
  }

  Future<void> load() async {
    try {
      session = await repo.loadSession();
      if (!mounted) return;
      if (session == null) {
        if (mounted) setState(() => loading = false);
        return;
      }
      for (final id in (session!['questionIds'] as List).cast<String>()) {
        final q = await repo.question(id);
        if (!mounted) return;
        if (q != null) questions.add(q);
      }
      if (questions.length != (session!['questionIds'] as List).length) {
        throw StateError(
          'A required content pack was removed. Start a new session after redownloading it.',
        );
      }
      answers = (session!['answers'] as Map).map(
        (key, value) =>
            MapEntry(key.toString(), (value as List).cast<String>()),
      );
      if (session!['optionOrder'] == null) {
        session!['optionOrder'] = randomizeOptionOrder(questions);
        await repo.saveSessionIfActive(session!);
        if (!mounted) return;
      }
      optionOrder = (session!['optionOrder'] as Map).map(
        (key, value) =>
            MapEntry(key.toString(), (value as List).cast<String>()),
      );
      checked = (session!['checked'] as List? ?? []).cast<String>().toSet();
      audioLedger = ExamAudioLedger.fromSession(session!);
      sectionIndex = (session!['sectionIndex'] as int? ?? 0).clamp(
        0,
        max(0, sections.length - 1),
      );
      index = (session!['index'] as int? ?? 0).clamp(
        sectionStart,
        sectionEnd - 1,
      );
      await bookmarkStatus();
      if (!mounted) return;
      setState(() => loading = false);
      if (session!['deadline'] != null) {
        tick();
        timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
      }
      if (mounted) setState(() => loading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is StateError ? e.message.toString() : e.toString();
          loading = false;
        });
      }
    }
  }

  void tick() {
    if (!mounted ||
        submitting ||
        transitioning ||
        !ref.read(appProvider).onlineReady) {
      return;
    }
    final deadline = DateTime.parse(session!['deadline'] as String);
    remaining = max(0, deadline.difference(DateTime.now()).inSeconds);
    setState(() {});
    if (remaining == 0 && !loading && !autoActionFailed) {
      unawaited(
        sections.isEmpty ? submit(auto: true) : advanceSection(auto: true),
      );
    }
  }

  Future<void> bookmarkStatus() async {
    if (!mounted || questions.isEmpty) return;
    final questionId = current.id;
    final value = await repo.isBookmarked(questionId);
    if (mounted && current.id == questionId) bookmarked = value;
  }

  Future<void> save() {
    session!['answers'] = answers.map(
      (k, v) => MapEntry(k, List<String>.from(v)),
    );
    session!['checked'] = checked.toList();
    session!['audioPlayed'] = audioLedger.playedIds;
    session!['index'] = index;
    session!['sectionIndex'] = sectionIndex;
    final snapshot = Map<String, dynamic>.from(session!);
    pendingSave = pendingSave.catchError((_) {}).then((_) async {
      if (!await repo.saveSessionIfActive(snapshot)) {
        throw StateError('This practice is saved under another course.');
      }
    });
    return pendingSave;
  }

  Future<bool> reserveAudio(String questionId) async {
    if (!ref.read(appProvider).onlineReady ||
        !timed ||
        submitting ||
        transitioning ||
        remaining == 0 ||
        current.id != questionId ||
        !audioLedger.reservePlayback(questionId)) {
      return false;
    }
    try {
      await save();
      if (mounted) setState(() {});
      return mounted &&
          current.id == questionId &&
          !submitting &&
          !transitioning &&
          remaining > 0;
    } catch (_) {
      audioLedger.releaseUnstartedReservation(questionId);
      if (mounted) {
        showMessage(
          context,
          'Could not save playback permission. Free some device storage and try again.',
        );
      }
      return false;
    }
  }

  Future<void> saveQuietly() async {
    try {
      await save();
      autosaveWarningShown = false;
    } catch (_) {
      if (mounted && !autosaveWarningShown) {
        autosaveWarningShown = true;
        showMessage(
          context,
          'Your latest answers are kept in this session, but could not be saved to device storage. Free some storage and try again before leaving.',
        );
      }
    }
  }

  Future<void> go(int next) async {
    if (!ref.read(appProvider).onlineReady || submitting || transitioning) {
      return;
    }
    setState(() => index = next.clamp(sectionStart, sectionEnd - 1));
    await bookmarkStatus();
    if (!mounted) return;
    await saveQuietly();
    if (mounted) setState(() {});
  }

  Future<void> check() async {
    if (!ref.read(appProvider).onlineReady) return;
    if ((answers[current.id] ?? []).isEmpty) return;
    setState(() => checked.add(current.id));
    await saveQuietly();
  }

  Future<void> advanceSection({bool auto = false}) async {
    if (!ref.read(appProvider).onlineReady || submitting || transitioning) {
      return;
    }
    final fromSection = sectionIndex;
    if (sectionIndex >= sections.length - 1) {
      await submit(auto: auto);
      return;
    }
    if (!auto) {
      final yes = await confirm(
        context,
        'Finish this section?',
        'You cannot return to this section after continuing. Unanswered questions remain skipped.',
        action: 'Continue',
      );
      if (!yes) return;
    }
    if (!mounted ||
        !ref.read(appProvider).onlineReady ||
        submitting ||
        transitioning ||
        sectionIndex != fromSection) {
      return;
    }
    setState(() => transitioning = true);
    final base = auto
        ? DateTime.parse(session!['deadline'] as String)
        : DateTime.now();
    final previousIndex = index;
    final previousDeadline = session!['deadline'];
    sectionIndex++;
    index = sections[sectionIndex]['startIndex'] as int;
    session!['deadline'] = base
        .add(Duration(minutes: sections[sectionIndex]['minutes'] as int))
        .toIso8601String();
    try {
      await save();
      await bookmarkStatus();
      if (mounted) {
        setState(() {
          transitioning = false;
          autoActionFailed = false;
        });
        tick();
      }
    } catch (_) {
      sectionIndex = fromSection;
      index = previousIndex;
      session!['deadline'] = previousDeadline;
      if (mounted) {
        setState(() {
          transitioning = false;
          autoActionFailed = true;
        });
        showMessage(
          context,
          'Could not save the next section. Your answers are kept here. Free some device storage and try again.',
        );
      }
    }
  }

  Future<void> submit({bool auto = false}) async {
    if (!ref.read(appProvider).onlineReady) return;
    if (submitting || transitioning || session == null || questions.isEmpty) {
      return;
    }
    final skipped = questions
        .where((q) => (answers[q.id] ?? []).isEmpty)
        .length;
    if (!auto) {
      final yes = await confirm(
        context,
        'Finish this session?',
        skipped > 0
            ? ref.read(appProvider).tf(
                '{count} questions are unanswered. Submit and review your results?',
                {'count': skipped},
              )
            : 'Your answers are ready. Submit and review your results?',
        action: 'Submit',
      );
      if (!yes) return;
    }
    if (!mounted ||
        !ref.read(appProvider).onlineReady ||
        submitting ||
        transitioning) {
      return;
    }
    setState(() => submitting = true);
    try {
      final app = ref.read(appProvider);
      final started = DateTime.parse(session!['startedAt'] as String);
      final duration = max(1, DateTime.now().difference(started).inSeconds);
      int correct = 0;
      final entry = HistoryEntry(
        id: session!['id'] as String,
        title: session!['title'] as String,
        exam: session!['exam'] as String,
        level: session!['level'] as String,
        startedAt: started,
        durationSeconds: duration,
        total: questions.length,
        correct: questions
            .where((q) => scoreAnswer(q, answers[q.id] ?? []))
            .length,
        skipped: skipped,
        answers: answers,
        optionOrder: optionOrder,
        questionIds: questions.map((q) => q.id).toList(),
      );
      await save();
      // Repository submission is idempotent by history ID; retries cannot award activity twice.
      await app.repo.saveHistory(entry);
      correct = entry.correct;
      await app.repo.clearSessionIfActive(session!['id'] as String);
      timer?.cancel();
      await app.refresh();
      unawaited(app.sync());
      if (app.gateway.configured) {
        unawaited(
          app.gateway.event(timed ? 'mock_completed' : 'lesson_completed', {
            'question_count': questions.length,
            'correct_count': correct,
          }),
        );
      }
      if (mounted) context.replace('/results/${entry.id}');
    } catch (e) {
      if (mounted) {
        setState(() {
          submitting = false;
          autoActionFailed = true;
        });
        showMessage(
          context,
          ref.read(appProvider).tf(
            'Your answers remain in this session. Could not save results: {error}',
            {'error': e},
          ),
        );
      }
    }
  }

  Future<void> leave() async {
    if (!mounted ||
        !ref.read(appProvider).onlineReady ||
        submitting ||
        transitioning) {
      return;
    }
    if (await confirm(
      context,
      'Pause your session?',
      'Your answers and timer are saved. A timed session keeps counting while you are away.',
      action: 'Save & leave',
    )) {
      if (!mounted || submitting || transitioning) return;
      try {
        await save();
        if (mounted) context.go('/practice');
      } catch (_) {
        if (mounted) {
          showMessage(
            context,
            'Could not save your session. Please free some device storage and try again before leaving.',
          );
        }
      }
    }
  }

  Future<void> changeCourse() async {
    final app = ref.read(appProvider);
    if (!mounted || !app.onlineReady || submitting || transitioning) return;
    // Removing the renderer stops any currently playing question audio before
    // the learner chooses a different course.
    setState(() {
      transitioning = true;
      changingCourse = true;
    });
    try {
      await save();
      if (!mounted) return;
      final course = await chooseStudyCourse(
        context,
        app,
        current: StudyCourse(
          exam: session!['exam'] as String,
          level: (session!['level'] ?? '') as String,
          fieldId: (session!['fieldId'] ?? current.fieldId) as String,
        ),
      );
      if (!mounted || course == null) return;
      final sameCourse = course.matches(
        StudyCourse(
          exam: session!['exam'] as String,
          level: (session!['level'] ?? '') as String,
          fieldId: (session!['fieldId'] ?? current.fieldId) as String,
        ),
      );
      if (sameCourse) return;
      await applyStudyCourse(app, course);
      if (!mounted) return;
      if (course.exam == 'jpt') {
        await repo.pauseActiveSession(
          expectedSessionId: session!['id'] as String,
        );
        if (mounted) context.pushReplacement('/jpt');
      } else {
        await startStudy(
          context,
          app,
          exam: course.exam,
          level: course.level,
          fieldId: course.fieldId,
          resumeWithoutPrompt: true,
          replaceRoute: true,
        );
      }
    } catch (_) {
      if (mounted) {
        showMessage(
          context,
          'Could not change course. Your current answers are kept here. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          transitioning = false;
          changingCourse = false;
        });
      }
    }
  }

  Future<void> report() async {
    if (!ref.read(appProvider).onlineReady) return;
    final app = ref.read(appProvider);
    if (!app.gateway.configured || app.gateway.user == null) {
      showMessage(
        context,
        'Sign in to your connected Firebase project to send a question report.',
      );
      return;
    }
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children:
              [
                    'Incorrect answer',
                    'Typo',
                    'Unclear explanation',
                    'Wrong translation',
                    'Audio problem',
                    'Outdated question',
                    'Duplicate',
                    'Other',
                  ]
                  .map(
                    (r) => ListTile(
                      title: LocalizedText(r),
                      onTap: () => Navigator.pop(context, r),
                    ),
                  )
                  .toList(),
        ),
      ),
    );
    if (reason != null) {
      try {
        await app.gateway.reportQuestion(current.id, reason, '');
        if (mounted) {
          showMessage(
            context,
            'Report sent. Thank you for helping improve this material.',
          );
        }
      } catch (e) {
        if (mounted) {
          showMessage(
            context,
            app.tf('Could not send report: {error}', {'error': e}),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (error != null || questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          'Session unavailable',
          error ?? 'No saved session. Start a practice from the Practice tab.',
          action: 'Back to practice',
          onAction: () => context.go('/practice'),
        ),
      );
    }
    final q = current;
    final revealed = checked.contains(q.id) && !timed;
    final answer = answers[q.id] ?? [];
    final correct = scoreAnswer(q, answer);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !submitting) leave();
      },
      child: Scaffold(
        bottomNavigationBar: const PreparationBanner(),
        appBar: AppBar(
          leading: IconButton(
            tooltip: app.t('Save & leave'),
            onPressed: submitting ? null : leave,
            icon: const Icon(Icons.close),
          ),
          title: LocalizedText(
            '${session!['title']}',
            style: const TextStyle(fontSize: 16),
          ),
          actions: [
            IconButton(
              tooltip: app.t('Change course'),
              onPressed: submitting || transitioning ? null : changeCourse,
              icon: const Icon(Icons.swap_horiz_rounded),
            ),
            if (timed)
              Pill(
                '${(remaining ~/ 60).toString().padLeft(2, '0')}:${(remaining % 60).toString().padLeft(2, '0')}',
                icon: Icons.timer_outlined,
              ),
            IconButton(
              tooltip: app.t('Question navigator'),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                builder: (context) => SafeArea(
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LocalizedText(
                            'Your questions',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: List.generate(
                              questions.length,
                              (i) => SizedBox(
                                width: 48,
                                height: 48,
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    backgroundColor:
                                        (answers[questions[i].id] ?? []).isEmpty
                                        ? null
                                        : MichiColors.lime,
                                    foregroundColor:
                                        (answers[questions[i].id] ?? []).isEmpty
                                        ? null
                                        : MichiColors.ink,
                                  ),
                                  onPressed:
                                      i < sectionStart ||
                                          i >= sectionEnd ||
                                          submitting ||
                                          transitioning
                                      ? null
                                      : () {
                                          Navigator.pop(context);
                                          go(i);
                                        },
                                  child: Text('${i + 1}'),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          const LocalizedText(
                            'Filled numbers have an answer. Empty numbers are unanswered.',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              icon: const Icon(Icons.grid_view_outlined),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: PageBody(
          key: ValueKey(q.id),
          children: [
            LinearProgressIndicator(
              value: (index + 1) / questions.length,
              minHeight: 4,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Text(
                  app.tf('QUESTION {current} OF {total}', {
                    'current': index + 1,
                    'total': questions.length,
                  }),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: MichiColors.muted,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: app.t(
                    bookmarked ? 'Remove bookmark' : 'Bookmark for review',
                  ),
                  onPressed: () async {
                    await app.repo.toggleBookmark(q.id);
                    await bookmarkStatus();
                    if (mounted) setState(() {});
                  },
                  icon: Icon(
                    bookmarked ? Icons.bookmark : Icons.bookmark_border,
                    color: MichiColors.orange,
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                Pill(q.category),
                if (sections.isNotEmpty)
                  Pill('${sections[sectionIndex]['title']}'),
                if (q.level.isNotEmpty) Pill(q.level),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: submitting || transitioning ? null : changeCourse,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const LocalizedText('Change course'),
              ),
            ),
            const SizedBox(height: 20),
            if (!changingCourse)
              QuestionRenderer(
                key: ValueKey(q.id),
                question: q,
                optionOrder: optionOrder[q.id],
                answer: answer,
                onChanged: (v) {
                  setState(() => answers[q.id] = v);
                  unawaited(saveQuietly());
                },
                locked:
                    revealed ||
                    submitting ||
                    transitioning ||
                    (timed && remaining == 0),
                revealed: revealed,
                furigana:
                    app.furigana == 'Always' ||
                    (!timed && app.furigana == 'Learning mode'),
                translationLanguage: app.explanationLanguage,
                showTranslation: app.translations && !timed,
                examMode: timed,
                audioPlayed: audioLedger.hasPlayed(q.id),
                onExamPlaybackStart: () => reserveAudio(q.id),
              ),
            if (revealed) ...[
              const SizedBox(height: 16),
              SurfaceCard(
                color: correct
                    ? MichiColors.green.withValues(alpha: .1)
                    : MichiColors.orange.withValues(alpha: .1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          correct ? Icons.check_circle : Icons.cancel,
                          color: correct
                              ? MichiColors.green
                              : MichiColors.orange,
                        ),
                        const SizedBox(width: 10),
                        LocalizedText(
                          correct ? 'Nicely done!' : 'A chance to learn',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      app.tf('Answer: {answer}', {
                        'answer': q.correctAnswers
                            .map(
                              (id) =>
                                  q.options
                                      .where((o) => o.id == id)
                                      .firstOrNull
                                      ?.text ??
                                  id,
                            )
                            .join(' · '),
                      }),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      q.explanations[app.explanationLanguage] ??
                          q.explanations['en'] ??
                          '',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () async {
                        await app.repo.gradeReview(q.id, 2);
                        if (context.mounted) {
                          showMessage(context, 'Added to your review queue.');
                        }
                      },
                      icon: const Icon(Icons.update),
                      label: const LocalizedText('Add to review'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            if (!timed && !revealed)
              FilledButton(
                onPressed: answer.isEmpty || submitting ? null : check,
                child: const LocalizedText('Check answer'),
              )
            else
              FilledButton.icon(
                onPressed: submitting || transitioning
                    ? null
                    : index == sectionEnd - 1
                    ? () => sections.isEmpty ? submit() : advanceSection()
                    : () => go(index + 1),
                icon: Icon(
                  index == sectionEnd - 1 ? Icons.check : Icons.arrow_forward,
                ),
                label: LocalizedText(
                  submitting
                      ? 'Saving results…'
                      : index == sectionEnd - 1
                      ? sectionIndex < sections.length - 1
                            ? 'Finish section'
                            : 'Finish & see results'
                      : 'Next question',
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton.icon(
                  onPressed: index == sectionStart ? null : () => go(index - 1),
                  icon: const Icon(Icons.arrow_back, size: 16),
                  label: const LocalizedText('Previous'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: submitting ? null : report,
                  child: const LocalizedText('Report question'),
                ),
              ],
            ),
            if (timed)
              TextButton(
                onPressed: submitting || transitioning
                    ? null
                    : () => sections.isEmpty ? submit() : advanceSection(),
                child: LocalizedText(
                  sectionIndex < sections.length - 1
                      ? 'Finish current section'
                      : 'Submit examination',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<ResultsScreen> createState() => _ResultsState();
}

class _ResultsState extends ConsumerState<ResultsScreen> {
  HistoryEntry? result;
  List<StudyQuestion> questions = [];
  bool loading = true;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final app = ref.read(appProvider);
    result = (await app.repo.history())
        .where((e) => e.id == widget.id)
        .firstOrNull;
    if (result != null) {
      for (final id in result!.questionIds) {
        final q = await app.repo.question(id);
        if (q != null) questions.add(q);
      }
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (result == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          'Result unavailable',
          'This history entry is no longer saved on this device.',
        ),
      );
    }
    final r = result!;
    final accuracy = r.total == 0 ? 0.0 : r.correct / r.total;
    final categories = <String, List<int>>{};
    for (final q in questions) {
      final values = categories.putIfAbsent(q.category, () => [0, 0]);
      values[1]++;
      if (scoreAnswer(q, r.answers[q.id] ?? [])) values[0]++;
    }
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedText('Your results'),
        leading: IconButton(
          onPressed: () => context.go('/progress'),
          icon: const Icon(Icons.close),
        ),
      ),
      bottomNavigationBar: const PreparationBanner(),
      body: PageBody(
        children: [
          const SizedBox(height: 14),
          Center(child: ProgressRing(value: accuracy, size: 126)),
          const SizedBox(height: 24),
          LocalizedText(
            'Every answer is\na step forward.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 12),
          LocalizedText(
            r.exam == 'jpt'
                ? 'Practice Estimate — Not an Official JPT Score'
                : 'Estimated Practice Score',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: MichiColors.orange,
            ),
          ),
          const SizedBox(height: 20),
          SurfaceCard(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _ResultStat('${r.correct}', 'Correct'),
                _ResultStat('${r.total - r.correct - r.skipped}', 'Incorrect'),
                _ResultStat('${r.skipped}', 'Skipped'),
                _ResultStat(
                  app.tf('{minutes}m', {'minutes': r.durationSeconds ~/ 60}),
                  'Time',
                ),
              ],
            ),
          ),
          SectionTitle('Your skill snapshot'),
          ...categories.entries.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Expanded(child: LocalizedText(e.key)),
                  Text(
                    '${e.value[0]} / ${e.value[1]}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
          SectionTitle('Understand your answers'),
          ...questions.map((q) {
            final correct = scoreAnswer(q, r.answers[q.id] ?? []);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SurfaceCard(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  leading: Icon(
                    correct
                        ? Icons.check_circle_outline
                        : Icons.cancel_outlined,
                    color: correct ? MichiColors.green : MichiColors.orange,
                  ),
                  title: Text(
                    q.prompt,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15),
                  ),
                  subtitle: LocalizedText(
                    q.category,
                    style: const TextStyle(fontSize: 11),
                  ),
                  childrenPadding: const EdgeInsets.all(20),
                  children: [
                    QuestionRenderer(
                      question: q,
                      optionOrder: r.optionOrder[q.id],
                      answer: r.answers[q.id] ?? [],
                      onChanged: (_) {},
                      locked: true,
                      revealed: true,
                      furigana: app.furigana != 'Never',
                      translationLanguage: app.explanationLanguage,
                      showTranslation: app.translations,
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        app.tf('Correct answer: {answer}', {
                          'answer': q.correctAnswers
                              .map(
                                (id) =>
                                    q.options
                                        .where((o) => o.id == id)
                                        .firstOrNull
                                        ?.text ??
                                    id,
                              )
                              .join(' · '),
                        }),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      q.explanations[app.explanationLanguage] ??
                          q.explanations['en'] ??
                          '',
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () =>
                startStudy(context, app, mode: 'mistakes', count: 20),
            icon: const Icon(Icons.replay),
            label: const LocalizedText('Review your mistakes'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => context.go('/home'),
            child: const LocalizedText('Back to your path'),
          ),
        ],
      ),
    );
  }
}

class _ResultStat extends StatelessWidget {
  const _ResultStat(this.value, this.label);
  final String value, label;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(value, style: Theme.of(context).textTheme.titleLarge),
      LocalizedText(label, style: const TextStyle(fontSize: 11)),
    ],
  );
}
