import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_controller.dart';
import '../../core/content_bank.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/localized_text.dart';
import '../../shared/widgets.dart';
import '../../shared/preparation_banner.dart';
import '../jpt/jpt_audio_controller.dart';
import '../practice/option_order.dart';
import 'bank_question_text.dart';

final examBankAudioFactoryProvider = Provider<JptAudioController Function()>(
  (ref) => JptAudioController.new,
);

class ExamBankQuizScreen extends ConsumerStatefulWidget {
  const ExamBankQuizScreen({
    super.key,
    required this.course,
    required this.section,
    required this.questions,
  }) : assert(questions.length > 0);

  final BankCourse course;
  final BankSection section;
  final List<StudyQuestion> questions;

  @override
  ConsumerState<ExamBankQuizScreen> createState() => _ExamBankQuizState();
}

class _ExamBankQuizState extends ConsumerState<ExamBankQuizScreen>
    with WidgetsBindingObserver {
  final _random = Random();
  final _answers = <String, List<String>>{};
  final _questionTimer = Stopwatch();
  final _studyTimer = Stopwatch();
  var _foreground = true;
  JptAudioController? _audio;
  late List<StudyQuestion> _questions;
  late Map<String, List<String>> _order;
  late String _sessionId;
  late DateTime _startedAt;
  late Future<bool> _bookmark;
  HistoryEntry? _result;
  var _index = 0;
  var _savingAnswer = false;
  var _answerSaved = false;
  var _savingResult = false;
  var _savingBookmark = false;
  var _editingNote = false;

  StudyQuestion get _question => _questions[_index];
  bool get _hasAnswer => _answers.containsKey(_question.id);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.section == BankSection.listening) {
      _audio = ref.read(examBankAudioFactoryProvider)();
    }
    _start();
  }

  void _start() {
    _studyTimer
      ..reset()
      ..start();
    _startedAt = DateTime.now();
    _sessionId =
        'bank-${_startedAt.microsecondsSinceEpoch}-${_random.nextInt(1 << 30)}';
    _questions = widget.questions.toList()..shuffle(_random);
    _order = randomizeOptionOrder(_questions, random: _random);
    _index = 0;
    _result = null;
    _answers.clear();
    _openQuestion();
  }

  void _openQuestion() {
    _bookmark = ref.read(appProvider).repo.isBookmarked(_question.id);
    _answerSaved = false;
    _questionTimer
      ..reset()
      ..start();
  }

  Future<void> _stopAudio() async => _audio?.stop();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.inactive) {
      _questionTimer.stop();
      _studyTimer.stop();
      unawaited(_stopAudio());
    } else if (_foreground && _result == null && !_editingNote) {
      _studyTimer.start();
      if (!_hasAnswer) _questionTimer.start();
    }
  }

  @override
  void dispose() {
    _questionTimer.stop();
    _studyTimer.stop();
    WidgetsBinding.instance.removeObserver(this);
    _audio?.dispose();
    super.dispose();
  }

  void _select(String optionId) {
    if (_hasAnswer) return;
    _questionTimer.stop();
    ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
    setState(() => _answers[_question.id] = [optionId]);
    unawaited(_stopAudio());
    unawaited(_saveAnswer());
  }

  Future<void> _saveAnswer() async {
    if (_savingAnswer || _answerSaved) return;
    final question = _question;
    final answer = _answers[question.id];
    if (answer == null) return;
    final app = ref.read(appProvider);
    setState(() => _savingAnswer = true);
    try {
      await app.repo.recordAttempt(
        question,
        answer,
        attemptId: '${_sessionId}_${question.id}',
        seconds: _questionTimer.elapsed.inSeconds,
      );
      if (mounted) setState(() => _answerSaved = true);
      await app.refresh();
      unawaited(app.sync());
    } catch (_) {
      if (mounted && !_answerSaved) {
        showMessage(context, '回答を保存できませんでした。もう一度お試しください。');
      }
    } finally {
      if (mounted) setState(() => _savingAnswer = false);
    }
  }

  void _next() {
    if (!_answerSaved ||
        _savingAnswer ||
        _savingResult ||
        _index + 1 >= _questions.length) {
      return;
    }
    unawaited(_stopAudio());
    setState(() {
      _index++;
      _openQuestion();
    });
  }

  Future<void> _finish() async {
    if (!_answerSaved || _savingAnswer || _savingResult) return;
    final app = ref.read(appProvider);
    final answered = _questions.take(_index + 1).toList();
    final entry = HistoryEntry(
      id: _sessionId,
      title: '${widget.course.title} · ${widget.section.title}',
      exam: _question.exam,
      level: _question.level,
      startedAt: _startedAt,
      durationSeconds: _studyTimer.elapsed.inSeconds,
      total: answered.length,
      correct: answered.where((q) => scoreAnswer(q, _answers[q.id]!)).length,
      answers: Map.of(_answers),
      optionOrder: {for (final q in answered) q.id: _order[q.id]!},
      questionIds: answered.map((q) => q.id).toList(),
    );
    setState(() => _savingResult = true);
    unawaited(_stopAudio());
    try {
      await app.repo.saveHistory(entry);
      if (mounted) {
        _studyTimer.stop();
        setState(() => _result = entry);
      }
      await app.refresh();
      unawaited(app.sync());
    } catch (_) {
      if (mounted && _result == null) {
        showMessage(context, '結果を保存できませんでした。もう一度お試しください。');
      }
    } finally {
      if (mounted) setState(() => _savingResult = false);
    }
  }

  Future<void> _toggleBookmark() async {
    if (_savingBookmark) return;
    final app = ref.read(appProvider);
    final id = _question.id;
    setState(() => _savingBookmark = true);
    try {
      await app.repo.toggleBookmark(id);
      if (mounted && _question.id == id) {
        setState(() => _bookmark = app.repo.isBookmarked(id));
      }
      unawaited(app.sync());
    } catch (_) {
      if (mounted) {
        showMessage(
          context,
          _hasAnswer ? 'ブックマークを保存できませんでした。' : 'Couldn’t save your bookmark.',
        );
      }
    } finally {
      if (mounted) setState(() => _savingBookmark = false);
    }
  }

  Future<void> _editNote() async {
    if (_editingNote) return;
    _editingNote = true;
    _questionTimer.stop();
    _studyTimer.stop();
    final app = ref.read(appProvider);
    final id = _question.id;
    unawaited(_stopAudio());
    try {
      var text = await app.repo.note(id);
      if (!mounted || _question.id != id) return;
      final japanese = _hasAnswer;
      final note = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: japanese
              ? const Text('学習ノート')
              : const LocalizedText('Study note'),
          content: TextFormField(
            initialValue: text,
            onChanged: (value) => text = value,
            maxLength: 20000,
            maxLines: 5,
            decoration: const InputDecoration(counterText: ''),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: japanese
                  ? const Text('キャンセル')
                  : const LocalizedText('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, text),
              child: japanese ? const Text('保存') : const LocalizedText('Save'),
            ),
          ],
        ),
      );
      if (note != null) {
        await app.repo.saveNote(id, note);
        unawaited(app.sync());
      }
    } catch (_) {
      if (mounted) {
        showMessage(
          context,
          _hasAnswer ? '学習ノートを保存できませんでした。' : 'Couldn’t save your study note.',
        );
      }
    } finally {
      _editingNote = false;
      if (mounted && _foreground && _result == null) {
        _studyTimer.start();
        if (!_hasAnswer) _questionTimer.start();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final result = _result;
    if (result != null) {
      return _ExamBankResult(
        result: result,
        onReplay: _savingResult ? null : () => setState(_start),
      );
    }
    final q = _question;
    final answer = _answers[q.id];
    final answered = answer != null;
    final theme = Theme.of(context);
    final audio = _audio;
    final prompt = bankPrompt(q);
    final explanation = answered ? bankJapaneseExplanation(q) : '';
    final options = {for (final option in q.options) option.id: option};
    final lastQuestion = _index + 1 == _questions.length;
    final sectionTitle = switch (widget.section) {
      BankSection.vocabulary => '語彙',
      BankSection.kanji => '漢字',
      BankSection.listening => '聴解',
    };
    final course = widget.course;
    final courseTitle = switch (course) {
      BankCourse.jft => '国際交流基金日本語基礎テスト',
      BankCourse.ssw => '特定技能',
      BankCourse.jpt => 'ジェーピーティー',
      _ => '日本語能力試験・レベル ${course.level.substring(1)}',
    };
    final displaySection = app.t(widget.section.title);
    final displayProgress = app.tf('QUESTION {current} OF {total}', {
      'current': _index + 1,
      'total': _questions.length,
    });
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) unawaited(_stopAudio());
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !answered,
          leading: answered && Navigator.canPop(context)
              ? IconButton(
                  tooltip: '戻る',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.arrow_back),
                )
              : null,
          title: answered
              ? Text(sectionTitle)
              : Text(
                  displaySection,
                  style: _questionLabelStyle(
                    context,
                    displaySection,
                    theme.textTheme.titleLarge,
                  ),
                ),
          actions: [
            IconButton(
              tooltip: answered ? '学習ノート' : app.t('Study note'),
              onPressed: _editNote,
              icon: const Icon(Icons.note_alt_outlined),
            ),
            FutureBuilder<bool>(
              future: _bookmark,
              builder: (context, snapshot) {
                final marked = snapshot.data == true;
                return IconButton(
                  tooltip: answered
                      ? (marked ? 'ブックマークを削除' : '復習用にブックマーク')
                      : app.t(
                          marked ? 'Remove bookmark' : 'Bookmark for review',
                        ),
                  onPressed:
                      _savingBookmark ||
                          snapshot.connectionState != ConnectionState.done
                      ? null
                      : _toggleBookmark,
                  icon: Icon(marked ? Icons.bookmark : Icons.bookmark_border),
                );
              },
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: !answered,
          child: PageBody(
            key: ValueKey(q.id),
            children: [
              LinearProgressIndicator(
                value: (_index + 1) / _questions.length,
                minHeight: 4,
                borderRadius: BorderRadius.circular(8),
                semanticsLabel: answered ? '進捗' : null,
              ),
              const SizedBox(height: 18),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Pill(courseTitle),
                  Text(
                    answered
                        ? '第${_index + 1}問／全${_questions.length}問'
                        : displayProgress,
                    style: answered
                        ? theme.textTheme.labelMedium
                        : _questionLabelStyle(
                            context,
                            displayProgress,
                            theme.textTheme.bodyLarge,
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _QuestionLines(
                japanese: prompt.japanese,
                english: answered ? '' : prompt.english,
                japaneseStyle: theme.textTheme.titleLarge,
              ),
              if (audio != null) ...[
                const SizedBox(height: 16),
                _BankAudio(
                  controller: audio,
                  asset: q.audioAsset,
                  locked: answered,
                ),
              ],
              const SizedBox(height: 20),
              for (final (position, id) in _order[q.id]!.indexed) ...[
                _BankChoice(
                  key: ValueKey('bank-choice-${q.id}-$id'),
                  question: q,
                  option: options[id]!,
                  position: position,
                  answered: answered,
                  correct: answered && q.correctAnswers.contains(id),
                  wrong:
                      answer?.contains(id) == true &&
                      !q.correctAnswers.contains(id),
                  onTap: answered ? null : () => _select(id),
                ),
                const SizedBox(height: 9),
              ],
              if (explanation.isNotEmpty) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(explanation),
                ),
              ],
            ],
          ),
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (answered)
              SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                child: Row(
                  children: [
                    if (_answerSaved && !lastQuestion) ...[
                      TextButton(
                        key: const ValueKey('bank-finish-early'),
                        onPressed: _savingAnswer || _savingResult
                            ? null
                            : _finish,
                        child: const Text('終了'),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: FilledButton(
                        key: ValueKey(
                          lastQuestion ? 'bank-finish' : 'bank-next',
                        ),
                        onPressed: _savingAnswer || _savingResult
                            ? null
                            : !_answerSaved
                            ? _saveAnswer
                            : lastQuestion
                            ? _finish
                            : _next,
                        child: Text(
                          _savingAnswer || _savingResult
                              ? '保存中…'
                              : !_answerSaved
                              ? '再試行'
                              : lastQuestion
                              ? '終了'
                              : '次へ',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const PreparationBanner(),
          ],
        ),
      ),
    );
  }
}

TextStyle _englishStyle(BuildContext context, TextStyle? japaneseStyle) =>
    (japaneseStyle ?? const TextStyle()).copyWith(
      fontSize: (japaneseStyle?.fontSize ?? 16) * .65,
      fontWeight: FontWeight.w400,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );

TextStyle? _questionLabelStyle(
  BuildContext context,
  String label,
  TextStyle? style,
) =>
    RegExp(r'[A-Za-z]').hasMatch(label) ? _englishStyle(context, style) : style;

class _QuestionLines extends StatelessWidget {
  const _QuestionLines({
    required this.japanese,
    required this.english,
    required this.japaneseStyle,
  });

  final String japanese, english;
  final TextStyle? japaneseStyle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (japanese.isNotEmpty) Text(japanese, style: japaneseStyle),
      if (english.isNotEmpty) ...[
        if (japanese.isNotEmpty) const SizedBox(height: 2),
        Text(english, style: _englishStyle(context, japaneseStyle)),
      ],
    ],
  );
}

class _BankChoice extends StatelessWidget {
  const _BankChoice({
    super.key,
    required this.question,
    required this.option,
    required this.position,
    required this.answered,
    required this.correct,
    required this.wrong,
    this.onTap,
  });

  final StudyQuestion question;
  final QuestionOption option;
  final int position;
  final bool answered, correct, wrong;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tint = correct
        ? theme.brightness == Brightness.dark
              ? MichiColors.lime
              : MichiColors.green
        : wrong
        ? scheme.error
        : scheme.onSurfaceVariant;
    final texts = bankOption(question, option);
    return SurfaceCard(
      onTap: onTap,
      color: correct || wrong
          ? Color.alphaBlend(tint.withValues(alpha: .13), scheme.surface)
          : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: tint.withValues(alpha: .11),
            foregroundColor: tint,
            child: Text(
              answered ? 'アイウエ'[position] : String.fromCharCode(65 + position),
              style: theme.textTheme.labelMedium,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _QuestionLines(
              japanese: texts.japanese,
              english: '',
              japaneseStyle: theme.textTheme.bodyLarge,
            ),
          ),
          if (correct || wrong) ...[
            const SizedBox(width: 8),
            Icon(
              correct ? Icons.check_circle : Icons.cancel,
              color: tint,
              semanticLabel: correct ? '正解' : '不正解',
            ),
          ],
        ],
      ),
    );
  }
}

class _BankAudio extends StatelessWidget {
  const _BankAudio({
    required this.controller,
    required this.asset,
    required this.locked,
  });

  final JptAudioController controller;
  final String? asset;
  final bool locked;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final phase = controller.phase;
      final loading = phase == JptAudioPhase.loading;
      final error = controller.error;
      final playing = phase == JptAudioPhase.playing;
      final label = switch (phase) {
        JptAudioPhase.playing => 'Pause',
        JptAudioPhase.paused => 'Resume',
        JptAudioPhase.error => 'Retry audio',
        _ => 'Play recording',
      };
      final strings = AppStrings(Localizations.localeOf(context).languageCode);
      final displayLabel = locked
          ? '音声の再生'
          : strings.get(
              asset == null
                  ? 'Audio is unavailable.'
                  : error ?? (loading ? 'Loading audio…' : label),
            );
      return SurfaceCard(
        padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
        child: Row(
          children: [
            IconButton.filled(
              key: const ValueKey('bank-audio'),
              tooltip: locked ? displayLabel : strings.get(label),
              onPressed: locked || loading || asset == null
                  ? null
                  : () => controller.toggle('asset:///$asset'),
              icon: loading && !locked
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      playing && !locked
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                displayLabel,
                style: _questionLabelStyle(
                  context,
                  displayLabel,
                  Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _ExamBankResult extends StatelessWidget {
  const _ExamBankResult({required this.result, required this.onReplay});

  final HistoryEntry result;
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const LocalizedText('Results')),
      bottomNavigationBar: const PreparationBanner(),
      body: SafeArea(
        top: false,
        child: PageBody(
          children: [
            SurfaceCard(
              color: theme.brightness == Brightness.light
                  ? MichiColors.lime
                  : theme.colorScheme.primaryContainer,
              child: Column(
                children: [
                  Text(
                    result.title,
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  ProgressRing(value: result.accuracy, size: 102),
                  const SizedBox(height: 18),
                  Text(
                    '${result.correct} / ${result.total}',
                    style: theme.textTheme.headlineLarge,
                  ),
                  const LocalizedText('Correct answers'),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: onReplay,
              child: const LocalizedText('Play again'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const LocalizedText('Back to sections'),
            ),
          ],
        ),
      ),
    );
  }
}
