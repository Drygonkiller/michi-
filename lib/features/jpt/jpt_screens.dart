import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'jpt_audio_controller.dart';
import 'jpt_models.dart';
import 'jpt_repository.dart';
import 'jpt_sequence.dart';

typedef JptAudioFactory = JptAudioController Function();
typedef JptImageBuilder = Widget Function(BuildContext context, String url);
typedef JptAnswerRecorder = Future<void> Function(JptAnswerEvent event);
typedef JptCompletionRecorder = Future<void> Function(JptQuizResult result);

class JptAnswerEvent {
  const JptAnswerEvent({
    required this.sessionId,
    required this.question,
    required this.selectedIndex,
    required this.elapsed,
    required this.answeredAt,
    this.marksPerQuestion,
  });

  final String sessionId;
  final JptQuestion question;

  /// The canonical index in the Firestore document, before display shuffling.
  final int selectedIndex;
  final Duration elapsed;
  final DateTime answeredAt;
  final int? marksPerQuestion;
  bool get correct => selectedIndex == question.correctIndex;
  int get marks => JptConfig.marksForAnswer(
    question,
    selectedIndex,
    configuredMarks: marksPerQuestion,
  );
}

class JptQuizResult {
  const JptQuizResult({
    required this.sessionId,
    required this.level,
    required this.questions,
    required this.answers,
    required this.startedAt,
    required this.finishedAt,
    this.marksPerQuestion,
  });

  final String sessionId, level;
  final List<JptQuestion> questions;
  final Map<String, int> answers;
  final DateTime startedAt, finishedAt;
  final int? marksPerQuestion;
  List<String> get questionIds => questions.map((q) => q.id).toList();
  JptQuizScore get score => JptQuizScore.fromAnswers(
    level: level,
    questions: questions,
    answers: answers,
    configuredMarks: marksPerQuestion,
  );
}

class JptLevelsScreen extends StatefulWidget {
  const JptLevelsScreen({
    super.key,
    required this.repository,
    this.languageCode = 'en',
    this.explanationLanguageCode,
    this.onAnswer,
    this.onComplete,
    this.audioFactory,
    this.imageBuilder,
    this.random,
    this.onChangeCourse,
  });

  final JptRepository repository;
  final String languageCode;
  final String? explanationLanguageCode;
  final JptAnswerRecorder? onAnswer;
  final JptCompletionRecorder? onComplete;
  final JptAudioFactory? audioFactory;
  final JptImageBuilder? imageBuilder;
  final Random? random;
  final Future<void> Function(BuildContext context, bool fromQuiz)?
  onChangeCourse;

  @override
  State<JptLevelsScreen> createState() => _JptLevelsState();
}

class _JptLevelsState extends State<JptLevelsScreen> {
  late Future<List<JptLevel>> _levels;
  bool _opening = false;

  String w(String key) => _words(widget.languageCode, key);

  @override
  void initState() {
    super.initState();
    _levels = widget.repository.loadLevels();
  }

  Future<void> _open(JptLevel level) async {
    if (_opening) return;
    if (level.isComingSoon || level.questionCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${level.level}: ${w('Coming soon')}')),
      );
      return;
    }
    setState(() => _opening = true);
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => JptQuizScreen(
            repository: widget.repository,
            level: level.level,
            marksPerQuestion: level.marksPerQuestion,
            languageCode: widget.languageCode,
            explanationLanguageCode: widget.explanationLanguageCode,
            onAnswer: widget.onAnswer,
            onComplete: widget.onComplete,
            audioFactory: widget.audioFactory,
            imageBuilder: widget.imageBuilder,
            random: widget.random,
            onChangeCourse: widget.onChangeCourse,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(w('JPT levels')),
      actions: [
        if (widget.onChangeCourse != null)
          IconButton(
            tooltip: w('Change course'),
            onPressed: _opening
                ? null
                : () => widget.onChangeCourse!(context, false),
            icon: const Icon(Icons.swap_horiz_rounded),
          ),
      ],
    ),
    body: FutureBuilder<List<JptLevel>>(
      future: _levels,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _LoadError(
            languageCode: widget.languageCode,
            onRetry: () => setState(() {
              _levels = widget.repository.loadLevels();
            }),
          );
        }
        final levels = [...?snapshot.data]
          ..removeWhere((level) => !level.isActive)
          ..sort(
            (a, b) => JptConfig.levels
                .indexOf(a.level)
                .compareTo(JptConfig.levels.indexOf(b.level)),
          );
        if (levels.isEmpty) {
          return _LoadError(
            languageCode: widget.languageCode,
            empty: true,
            onRetry: () => setState(() {
              _levels = widget.repository.loadLevels();
            }),
          );
        }
        return PageBody(
          children: [
            const SizedBox(height: 12),
            Text(
              w('A clear next step.'),
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 10),
            Text(
              w('Choose your level. Learn from every answer.'),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            for (final level in levels) ...[
              SurfaceCard(
                key: ValueKey('jpt-level-${level.level}'),
                onTap: _opening ? null : () => _open(level),
                child: Row(
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: MichiColors.lime,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        level.level,
                        style: const TextStyle(
                          color: MichiColors.ink,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'JPT ${level.level}',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text('${level.questionCount} ${w('questions')}'),
                          if (level.isComingSoon || level.questionCount == 0)
                            Text(
                              w('Coming soon'),
                              key: ValueKey('jpt-coming-soon-${level.level}'),
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            )
                          else
                            Text(
                              '${level.marksPerQuestion} ${w('marks per question')}',
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      level.isComingSoon || level.questionCount == 0
                          ? Icons.hourglass_empty_rounded
                          : Icons.arrow_forward_rounded,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              w('Original practice questions. Independent exam preparation.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  try {
                    final opened = await launchUrl(
                      Uri.parse(
                        'https://michi-jpt-media-20261013.web.app/ATTRIBUTION.txt',
                      ),
                      mode: LaunchMode.externalApplication,
                    );
                    if (!opened) throw StateError('No browser available');
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(w('Could not open audio credits.')),
                        ),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.info_outline, size: 17),
                label: Text(w('Audio credits')),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class JptQuizScreen extends StatefulWidget {
  const JptQuizScreen({
    super.key,
    required this.repository,
    required this.level,
    this.languageCode = 'en',
    this.explanationLanguageCode,
    this.marksPerQuestion,
    this.onAnswer,
    this.onComplete,
    this.audioFactory,
    this.imageBuilder,
    this.random,
    this.onChangeCourse,
  });

  final JptRepository repository;
  final String level, languageCode;
  final String? explanationLanguageCode;
  final int? marksPerQuestion;
  final JptAnswerRecorder? onAnswer;
  final JptCompletionRecorder? onComplete;
  final JptAudioFactory? audioFactory;
  final JptImageBuilder? imageBuilder;
  final Random? random;
  final Future<void> Function(BuildContext context, bool fromQuiz)?
  onChangeCourse;

  @override
  State<JptQuizScreen> createState() => _JptQuizState();
}

class _JptQuizState extends State<JptQuizScreen> with WidgetsBindingObserver {
  late final JptAudioController _audio;
  late final Random _random;
  List<JptQuestion> _questions = [];
  final Map<String, int> _answers = {};
  final Map<String, List<int>> _optionOrders = {};
  int _index = 0, _loadGeneration = 0;
  bool _loading = true, _loadFailed = false;
  bool _savingAnswer = false, _savingCompletion = false;
  bool _answerSaveFailed = false, _completionSaveFailed = false;
  bool _changingCourse = false;
  JptAnswerEvent? _pendingAnswer;
  JptQuizResult? _result;
  late DateTime _startedAt, _questionStarted;
  late String _sessionId;
  final ScrollController _scroll = ScrollController();

  String w(String key) => _words(widget.languageCode, key);
  JptQuestion get _question => _questions[_index];
  bool get _answered => _answers.containsKey(_question.id);
  JptQuizScore get _score => JptQuizScore.fromAnswers(
    level: widget.level,
    questions: _questions,
    answers: _answers,
    configuredMarks: widget.marksPerQuestion,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _audio = widget.audioFactory?.call() ?? JptAudioController();
    _random = widget.random ?? Random();
    unawaited(_load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_audio.stop());
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    await _audio.stop();
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
      _result = null;
      _answers.clear();
      _optionOrders.clear();
      _pendingAnswer = null;
      _answerSaveFailed = false;
      _completionSaveFailed = false;
    });
    try {
      final questions = await widget.repository.loadQuestions(widget.level);
      final sequence = buildJptSequence(
        questions,
        level: widget.level,
        random: _random,
      );
      if (!mounted || generation != _loadGeneration) return;
      for (final question in sequence) {
        _optionOrders[question.id] = [0, 1, 2, 3]..shuffle(_random);
      }
      _startedAt = DateTime.now();
      _questionStarted = _startedAt;
      _sessionId =
          'jpt-${_startedAt.microsecondsSinceEpoch}-${_random.nextInt(1 << 30)}';
      setState(() {
        _questions = sequence;
        _index = 0;
        _loading = false;
      });
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    }
  }

  Future<void> _answer(int canonicalIndex) async {
    if (_answered || _savingAnswer || _savingCompletion || _changingCourse) {
      return;
    }
    final now = DateTime.now();
    final event = JptAnswerEvent(
      sessionId: _sessionId,
      question: _question,
      selectedIndex: canonicalIndex,
      elapsed: now.difference(_questionStarted),
      answeredAt: now,
      marksPerQuestion: JptConfig.marksForLevel(
        widget.level,
        configuredMarks: widget.marksPerQuestion,
      ),
    );
    // Lock synchronously, before any I/O, and stop playback immediately.
    setState(() {
      _answers[_question.id] = canonicalIndex;
      _pendingAnswer = event;
      _savingAnswer = true;
      _answerSaveFailed = false;
    });
    await _audio.stop();
    await _saveAnswer(event);
  }

  Future<void> _saveAnswer(JptAnswerEvent event) async {
    if (!mounted) return;
    setState(() {
      _savingAnswer = true;
      _answerSaveFailed = false;
    });
    try {
      await widget.onAnswer?.call(event);
      if (mounted) {
        setState(() {
          _savingAnswer = false;
          _pendingAnswer = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _savingAnswer = false;
          _answerSaveFailed = true;
        });
      }
    }
  }

  Future<void> _next() async {
    if (!_answered ||
        _savingAnswer ||
        _answerSaveFailed ||
        _savingCompletion ||
        _changingCourse) {
      return;
    }
    await _audio.stop();
    if (!mounted) return;
    if (_index + 1 < _questions.length) {
      setState(() {
        _index++;
        _questionStarted = DateTime.now();
        _completionSaveFailed = false;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
      return;
    }
    final result = JptQuizResult(
      sessionId: _sessionId,
      level: widget.level,
      questions: List.unmodifiable(_questions),
      answers: Map.unmodifiable(_answers),
      startedAt: _startedAt,
      finishedAt: DateTime.now(),
      marksPerQuestion: JptConfig.marksForLevel(
        widget.level,
        configuredMarks: widget.marksPerQuestion,
      ),
    );
    setState(() {
      _savingCompletion = true;
      _completionSaveFailed = false;
    });
    try {
      await widget.onComplete?.call(result);
      if (mounted) {
        setState(() {
          _savingCompletion = false;
          _result = result;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _savingCompletion = false;
          _completionSaveFailed = true;
        });
      }
    }
  }

  @override
  void dispose() {
    ++_loadGeneration;
    WidgetsBinding.instance.removeObserver(this);
    _audio.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _changeCourse() async {
    if (_changingCourse ||
        _savingAnswer ||
        _savingCompletion ||
        _answerSaveFailed ||
        _completionSaveFailed) {
      return;
    }
    setState(() => _changingCourse = true);
    try {
      await _audio.stop();
      if (mounted) await widget.onChangeCourse?.call(context, true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(w('Could not change course. Please retry.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _changingCourse = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_result != null) {
      return JptResultScreen(
        result: _result!,
        languageCode: widget.languageCode,
        onPlayAgain: () => unawaited(_load()),
        onBackToLevels: () => Navigator.of(context).pop(),
      );
    }
    return PopScope(
      canPop: !_savingAnswer && !_savingCompletion && !_changingCourse,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) unawaited(_audio.stop());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('JPT ${widget.level}'),
          actions: [
            if (widget.onChangeCourse != null)
              IconButton(
                key: const ValueKey('jpt-change-course'),
                tooltip: w('Change course'),
                onPressed:
                    _changingCourse ||
                        _savingAnswer ||
                        _savingCompletion ||
                        _answerSaveFailed ||
                        _completionSaveFailed
                    ? null
                    : _changeCourse,
                icon: const Icon(Icons.swap_horiz_rounded),
              ),
          ],
        ),
        bottomNavigationBar:
            !_loading && !_loadFailed && _questions.isNotEmpty && _answered
            ? SafeArea(
                minimum: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_answerSaveFailed || _completionSaveFailed) ...[
                      Text(
                        w('Progress could not be saved. Please retry.'),
                        key: const ValueKey('jpt-save-error'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      TextButton(
                        key: const ValueKey('jpt-save-retry'),
                        onPressed: _savingAnswer || _savingCompletion
                            ? null
                            : () {
                                if (_pendingAnswer != null) {
                                  unawaited(_saveAnswer(_pendingAnswer!));
                                } else {
                                  unawaited(_next());
                                }
                              },
                        child: Text(w('Retry')),
                      ),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const ValueKey('jpt-next'),
                        onPressed:
                            _savingAnswer ||
                                _savingCompletion ||
                                _answerSaveFailed
                            ? null
                            : () => unawaited(_next()),
                        child: _savingAnswer || _savingCompletion
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                w(
                                  _index + 1 == _questions.length
                                      ? 'Finish'
                                      : 'Next',
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              )
            : null,
        body: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_loadFailed || _questions.isEmpty) {
      return _LoadError(
        languageCode: widget.languageCode,
        empty: !_loadFailed,
        onRetry: () => unawaited(_load()),
      );
    }
    final question = _question;
    final selected = _answers[question.id];
    final explanation = question.explanationFor(
      widget.explanationLanguageCode ?? widget.languageCode,
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          key: ValueKey('jpt-question-${question.id}'),
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${w('Question')} ${_index + 1}/${_questions.length}',
                    key: const ValueKey('jpt-progress-label'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  '${_score.marksScored} ${w('marks')}',
                  key: const ValueKey('jpt-score'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (_index + (_answered ? 1 : 0)) / _questions.length,
                minHeight: 7,
                backgroundColor: MichiColors.green.withValues(alpha: .12),
                color: MichiColors.green,
              ),
            ),
            const SizedBox(height: 22),
            if (question.hasImage) ...[
              _QuestionImage(
                key: ValueKey('jpt-image-${question.id}'),
                path: question.imagePath!,
                repository: widget.repository,
                languageCode: widget.languageCode,
                imageBuilder: widget.imageBuilder,
              ),
              const SizedBox(height: 14),
            ],
            if (question.hasAudio) ...[
              _QuestionAudio(
                key: ValueKey('jpt-audio-${question.id}'),
                path: question.audioPath!,
                repository: widget.repository,
                controller: _audio,
                languageCode: widget.languageCode,
                answered: _answered,
              ),
              const SizedBox(height: 18),
            ],
            if (question.promptText?.trim().isNotEmpty == true) ...[
              Text(
                question.promptText!,
                key: const ValueKey('jpt-prompt'),
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(height: 1.6),
              ),
              const SizedBox(height: 20),
            ],
            SurfaceCard(
              key: const ValueKey('jpt-options'),
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  for (var displayIndex = 0; displayIndex < 4; displayIndex++)
                    _option(context, question, displayIndex, selected),
                ],
              ),
            ),
            if (_answered) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  Icon(
                    selected == question.correctIndex
                        ? Icons.check_circle
                        : Icons.cancel,
                    color: selected == question.correctIndex
                        ? MichiColors.green
                        : Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      selected == question.correctIndex
                          ? '${w('Correct')} · +${JptConfig.marksForLevel(widget.level, configuredMarks: widget.marksPerQuestion)} ${w('marks')}'
                          : '${w('Keep learning')} · +0 ${w('marks')}',
                      key: const ValueKey('jpt-answer-feedback'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              if (explanation.isNotEmpty) ...[
                const SizedBox(height: 12),
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        w('Explanation'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(explanation, key: const ValueKey('jpt-explanation')),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _option(
    BuildContext context,
    JptQuestion question,
    int displayIndex,
    int? selected,
  ) {
    final canonicalIndex = _optionOrders[question.id]![displayIndex];
    final correct = selected != null && canonicalIndex == question.correctIndex;
    final wrong = selected == canonicalIndex && !correct;
    final color = correct
        ? MichiColors.green
        : wrong
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.outlineVariant;
    return Padding(
      padding: EdgeInsets.only(bottom: displayIndex == 3 ? 0 : 10),
      child: Semantics(
        label: correct
            ? w('Correct answer')
            : wrong
            ? w('Incorrect answer')
            : null,
        selected: selected == canonicalIndex,
        child: OutlinedButton(
          key: ValueKey('jpt-option-$displayIndex'),
          onPressed: selected != null
              ? null
              : () => unawaited(_answer(canonicalIndex)),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 58),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            side: BorderSide(color: color, width: correct || wrong ? 2 : 1),
            backgroundColor: correct || wrong
                ? color.withValues(alpha: .10)
                : null,
            disabledForegroundColor: Theme.of(context).colorScheme.onSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: Row(
            children: [
              Text(
                String.fromCharCode(65 + displayIndex),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Text(
                  question.options[canonicalIndex],
                  style: const TextStyle(fontSize: 16, height: 1.45),
                ),
              ),
              if (correct || wrong) ...[
                const SizedBox(width: 10),
                Icon(
                  correct ? Icons.check_circle : Icons.cancel,
                  key: ValueKey(
                    correct ? 'jpt-correct-option' : 'jpt-wrong-option',
                  ),
                  color: color,
                  size: 22,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class JptResultScreen extends StatelessWidget {
  const JptResultScreen({
    super.key,
    required this.result,
    required this.onPlayAgain,
    required this.onBackToLevels,
    this.languageCode = 'en',
  });

  final JptQuizResult result;
  final VoidCallback onPlayAgain, onBackToLevels;
  final String languageCode;

  @override
  Widget build(BuildContext context) {
    final score = result.score;
    String w(String key) => _words(languageCode, key);
    return Scaffold(
      appBar: AppBar(title: Text('JPT ${result.level} · ${w('Results')}')),
      body: PageBody(
        children: [
          const SizedBox(height: 24),
          const Icon(Icons.school_outlined, size: 54, color: MichiColors.green),
          const SizedBox(height: 20),
          Text(
            w('A step forward.'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 24),
          SurfaceCard(
            child: Column(
              children: [
                Text(
                  '${score.marksScored} / ${score.totalPossible}',
                  key: const ValueKey('jpt-result-marks'),
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                Text(w('marks')),
                const SizedBox(height: 18),
                Text(
                  '${score.correct} / ${score.total} ${w('correct')}',
                  key: const ValueKey('jpt-result-correct'),
                ),
                const SizedBox(height: 8),
                Text(
                  '${score.percentage.toStringAsFixed(0)}%',
                  key: const ValueKey('jpt-result-percentage'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text('JPT ${result.level}'),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            key: const ValueKey('jpt-play-again'),
            onPressed: onPlayAgain,
            child: Text(w('Play again')),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            key: const ValueKey('jpt-back-levels'),
            onPressed: onBackToLevels,
            child: Text(w('Back to levels')),
          ),
        ],
      ),
    );
  }
}

class _QuestionImage extends StatefulWidget {
  const _QuestionImage({
    super.key,
    required this.path,
    required this.repository,
    required this.languageCode,
    this.imageBuilder,
  });
  final String path, languageCode;
  final JptRepository repository;
  final JptImageBuilder? imageBuilder;
  @override
  State<_QuestionImage> createState() => _QuestionImageState();
}

class _QuestionImageState extends State<_QuestionImage> {
  late Future<String> _url;
  @override
  void initState() {
    super.initState();
    _url = widget.repository.resolveMediaUrl(widget.path);
  }

  Widget _failure() => _MediaFailure(
    message: _words(
      widget.languageCode,
      'Image unavailable. You can still answer.',
    ),
    retryLabel: _words(widget.languageCode, 'Retry'),
    onRetry: () => setState(() {
      _url = widget.repository.resolveMediaUrl(widget.path);
    }),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    label: _words(widget.languageCode, 'Question image'),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        constraints: const BoxConstraints(minHeight: 130, maxHeight: 220),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: FutureBuilder<String>(
          future: _url,
          builder: (context, snapshot) {
            if (snapshot.hasError) return _failure();
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return widget.imageBuilder?.call(context, snapshot.data!) ??
                Image.network(
                  snapshot.data!,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stack) => _failure(),
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : const Center(child: CircularProgressIndicator()),
                );
          },
        ),
      ),
    ),
  );
}

class _QuestionAudio extends StatefulWidget {
  const _QuestionAudio({
    super.key,
    required this.path,
    required this.repository,
    required this.controller,
    required this.languageCode,
    required this.answered,
  });
  final String path, languageCode;
  final JptRepository repository;
  final JptAudioController controller;
  final bool answered;
  @override
  State<_QuestionAudio> createState() => _QuestionAudioState();
}

class _QuestionAudioState extends State<_QuestionAudio> {
  late Future<String> _url;
  @override
  void initState() {
    super.initState();
    _url = widget.repository.resolveMediaUrl(widget.path);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _url,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _MediaFailure(
          message: _words(
            widget.languageCode,
            'Audio unavailable. You can still answer.',
          ),
          retryLabel: _words(widget.languageCode, 'Retry'),
          onRetry: () => setState(() {
            _url = widget.repository.resolveMediaUrl(widget.path);
          }),
        );
      }
      return AnimatedBuilder(
        animation: widget.controller,
        builder: (context, child) {
          final phase = widget.controller.phase;
          final loading = !snapshot.hasData || phase == JptAudioPhase.loading;
          final playing = phase == JptAudioPhase.playing;
          final label = phase == JptAudioPhase.error
              ? 'Retry audio'
              : loading
              ? 'Loading audio'
              : playing
              ? 'Pause audio'
              : phase == JptAudioPhase.paused
              ? 'Resume audio'
              : 'Play audio';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('jpt-audio-toggle'),
                onPressed: loading || widget.answered
                    ? null
                    : () => unawaited(widget.controller.toggle(snapshot.data)),
                icon: loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                label: Text(_words(widget.languageCode, label)),
              ),
              if (phase == JptAudioPhase.error) ...[
                const SizedBox(height: 6),
                Text(
                  _words(
                    widget.languageCode,
                    'Audio unavailable. You can still answer.',
                  ),
                  key: const ValueKey('jpt-audio-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          );
        },
      );
    },
  );
}

class _MediaFailure extends StatelessWidget {
  const _MediaFailure({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });
  final String message, retryLabel;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(14),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.broken_image_outlined),
        const SizedBox(height: 6),
        Text(message, textAlign: TextAlign.center),
        TextButton(onPressed: onRetry, child: Text(retryLabel)),
      ],
    ),
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({
    required this.languageCode,
    required this.onRetry,
    this.empty = false,
  });
  final String languageCode;
  final VoidCallback onRetry;
  final bool empty;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            empty ? Icons.auto_stories_outlined : Icons.wifi_off_rounded,
            size: 44,
            color: MichiColors.orange,
          ),
          const SizedBox(height: 18),
          Text(
            _words(
              languageCode,
              empty ? 'Questions are coming soon.' : 'Could not load JPT. Check your internet connection and retry.',
            ),
            key: const ValueKey('jpt-load-error'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: onRetry,
            child: Text(_words(languageCode, 'Retry')),
          ),
        ],
      ),
    ),
  );
}

String _words(String languageCode, String key) =>
    _jptTranslations[languageCode]?[key] ?? key;

const _jptTranslations = <String, Map<String, String>>{
  'ne': {
    'Change course': 'पढाइ परिवर्तन गर्नुहोस्',
    'Could not change course. Please retry.':
        'पढाइ परिवर्तन हुन सकेन। फेरि प्रयास गर्नुहोस्।',
    'JPT levels': 'JPT स्तरहरू',
    'A clear next step.': 'सिकाइको अर्को कदम।',
    'Choose your level. Learn from every answer.':
        'आफ्नो स्तर छान्नुहोस्। हरेक उत्तरबाट सिक्नुहोस्।',
    'questions': 'प्रश्नहरू',
    'Coming soon': 'चाँडै आउँदैछ',
    'marks per question': 'अङ्क प्रति प्रश्न',
    'Original practice questions. Independent exam preparation.':
        'मौलिक अभ्यास प्रश्नहरू। स्वतन्त्र परीक्षा तयारी।',
    'Audio credits': 'अडियो श्रेय',
    'Could not open audio credits.': 'अडियो श्रेय खोल्न सकिएन।',
    'Question': 'प्रश्न',
    'marks': 'अङ्क',
    'Correct': 'सही',
    'correct': 'सही',
    'Keep learning': 'सिक्दै जानुहोस्',
    'Correct answer': 'सही उत्तर',
    'Incorrect answer': 'गलत उत्तर',
    'Explanation': 'व्याख्या',
    'Next': 'अर्को',
    'Finish': 'समाप्त गर्नुहोस्',
    'Results': 'नतिजा',
    'A step forward.': 'अगाडिको एक कदम।',
    'Play again': 'फेरि अभ्यास गर्नुहोस्',
    'Back to levels': 'स्तरहरूमा फर्कनुहोस्',
    'Retry': 'फेरि प्रयास गर्नुहोस्',
    'Progress could not be saved. Please retry.':
        'प्रगति सुरक्षित हुन सकेन। फेरि प्रयास गर्नुहोस्।',
    'Question image': 'प्रश्नको चित्र',
    'Image unavailable. You can still answer.':
        'चित्र उपलब्ध छैन। तपाईं उत्तर दिन सक्नुहुन्छ।',
    'Audio unavailable. You can still answer.':
        'अडियो उपलब्ध छैन। तपाईं उत्तर दिन सक्नुहुन्छ।',
    'Play audio': 'अडियो बजाउनुहोस्',
    'Pause audio': 'अडियो रोक्नुहोस्',
    'Resume audio': 'अडियो जारी राख्नुहोस्',
    'Loading audio': 'अडियो लोड हुँदैछ',
    'Retry audio': 'अडियो फेरि प्रयास गर्नुहोस्',
    'Questions are coming soon.': 'प्रश्नहरू चाँडै आउँदैछन्।',
    'Could not load JPT. Check your internet connection and retry.':
        'JPT लोड हुन सकेन। इन्टरनेट जडान जाँच गरी फेरि प्रयास गर्नुहोस्।',
  },
  'ja': {
    'Change course': 'コースを変更',
    'Could not change course. Please retry.': 'コースを変更できませんでした。再試行してください。',
    'JPT levels': 'JPT レベル',
    'A clear next step.': '次の一歩を。',
    'Choose your level. Learn from every answer.': 'レベルを選び、解答から学びましょう。',
    'questions': '問',
    'Coming soon': '準備中',
    'marks per question': '点／問',
    'Original practice questions. Independent exam preparation.':
        '独自の練習問題による試験対策です。',
    'Audio credits': '音声のクレジット',
    'Could not open audio credits.': '音声のクレジットを開けませんでした。',
    'Question': '問題',
    'marks': '点',
    'Correct': '正解',
    'correct': '正解',
    'Keep learning': '続けて学びましょう',
    'Correct answer': '正しい答え',
    'Incorrect answer': '不正解',
    'Explanation': '解説',
    'Next': '次へ',
    'Finish': '終了',
    'Results': '結果',
    'A step forward.': '一歩前進。',
    'Play again': 'もう一度練習',
    'Back to levels': 'レベルに戻る',
    'Retry': '再試行',
    'Progress could not be saved. Please retry.': '学習記録を保存できませんでした。再試行してください。',
    'Question image': '問題の画像',
    'Image unavailable. You can still answer.': '画像を読み込めません。解答は続けられます。',
    'Audio unavailable. You can still answer.': '音声を読み込めません。解答は続けられます。',
    'Play audio': '音声を再生',
    'Pause audio': '音声を一時停止',
    'Resume audio': '音声を再開',
    'Loading audio': '音声を読み込み中',
    'Retry audio': '音声を再試行',
    'Questions are coming soon.': '問題を準備中です。',
    'Could not load JPT. Check your internet connection and retry.':
        'JPTを読み込めません。インターネット接続を確認して再試行してください。',
  },
};
