import 'dart:typed_data';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/app_controller.dart';
import '../../core/cached_audio.dart';
import '../../core/l10n.dart';
import '../../core/models.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import 'audio_policy.dart';

class QuestionRenderer extends ConsumerStatefulWidget {
  const QuestionRenderer({
    super.key,
    required this.question,
    required this.answer,
    required this.onChanged,
    this.locked = false,
    this.revealed = false,
    this.furigana = true,
    this.translationLanguage = 'en',
    this.showTranslation = true,
    this.examMode = false,
    this.optionOrder,
    this.audioPlayed = false,
    this.onExamPlaybackStart,
  });
  final StudyQuestion question;
  final List<String> answer;
  final ValueChanged<List<String>> onChanged;
  final bool locked, revealed, furigana, showTranslation, examMode;
  final String translationLanguage;
  final List<String>? optionOrder;
  final bool audioPlayed;
  final Future<bool> Function()? onExamPlaybackStart;
  @override
  ConsumerState<QuestionRenderer> createState() => _RendererState();
}

class _RendererState extends ConsumerState<QuestionRenderer> {
  final input = TextEditingController();
  @override
  void initState() {
    super.initState();
    input.text = widget.answer.firstOrNull ?? '';
  }

  @override
  void didUpdateWidget(QuestionRenderer old) {
    super.didUpdateWidget(old);
    if (old.question.id != widget.question.id) {
      input.text = widget.answer.firstOrNull ?? '';
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Widget image(StudyQuestion q) {
    final path = q.imageAsset!;
    if (path.startsWith('assets/')) {
      return Image.asset(
        path,
        height: 180,
        width: double.infinity,
        fit: BoxFit.contain,
        errorBuilder: (c, e, s) => const EmptyState(
          'Image unavailable',
          'Redownload this package or report the media issue.',
          icon: Icons.broken_image_outlined,
        ),
      );
    }
    return FutureBuilder<Uint8List>(
      future: ref.read(appProvider).media(path),
      builder: (context, s) {
        if (s.hasError) {
          return const EmptyState(
            'Image unavailable',
            'Download this pack while connected, then try again.',
          );
        }
        if (!s.hasData) {
          return const SizedBox(
            height: 180,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return Image.memory(
          s.data!,
          height: 180,
          width: double.infinity,
          fit: BoxFit.contain,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(Localizations.localeOf(context).languageCode);
    final q = widget.question;
    final options = widget.optionOrder == null
        ? q.options
        : [
            for (final id in widget.optionOrder!)
              ...q.options.where((o) => o.id == id),
          ];
    final order = widget.answer.isEmpty
        ? options.map((o) => o.id).toList()
        : widget.answer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (q.imageAsset?.isNotEmpty == true) ...[
          ClipRRect(borderRadius: BorderRadius.circular(16), child: image(q)),
          const SizedBox(height: 20),
        ],
        if (q.audioAsset?.isNotEmpty == true) ...[
          StudyAudioPlayer(
            key: ValueKey(q.id),
            asset: q.audioAsset!,
            examMode: widget.examMode,
            alreadyPlayed: widget.audioPlayed,
            locked: widget.locked,
            onExamPlaybackStart: widget.onExamPlaybackStart,
          ),
          const SizedBox(height: 20),
        ],
        if (shouldShowQuestionPassage(q, revealed: widget.revealed)) ...[
          SurfaceCard(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: Text(
              q.passage,
              style: const TextStyle(fontSize: 18, height: 1.9),
            ),
          ),
          const SizedBox(height: 22),
        ],
        if (widget.furigana && q.furigana.isNotEmpty) ...[
          Text(
            q.furigana,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 5),
        ],
        Text(
          q.prompt,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            height: 1.8,
          ),
        ),
        if (widget.showTranslation &&
            q.translations[widget.translationLanguage]?.isNotEmpty == true) ...[
          const SizedBox(height: 12),
          Text(
            q.translations[widget.translationLanguage]!,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 26),
        if (q.type == 'fill')
          TextField(
            controller: input,
            enabled: !widget.locked,
            onChanged: (v) => widget.onChanged([v]),
            decoration: InputDecoration(
              labelText: strings.get('Your answer'),
              hintText: strings.get('Type the missing word or expression'),
            ),
          )
        else if (q.type == 'ordering') ...[
          Text(
            strings.get('Drag the expressions into the correct order.'),
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 12),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: order.length,
            onReorderItem: (old, next) {
              if (widget.locked) {
                return;
              }
              final values = List<String>.from(order);
              final removed = values.removeAt(old);
              values.insert(next, removed);
              widget.onChanged(values);
            },
            itemBuilder: (context, i) {
              final o = q.options.firstWhere((o) => o.id == order[i]);
              return Padding(
                key: ValueKey(o.id),
                padding: const EdgeInsets.only(bottom: 10),
                child: SurfaceCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Text(
                        '${i + 1}',
                        style: const TextStyle(color: MichiColors.orange),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          o.text,
                          style: const TextStyle(fontSize: 18),
                        ),
                      ),
                      ReorderableDragStartListener(
                        index: i,
                        enabled: !widget.locked,
                        child: const SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (widget.answer.isEmpty)
            TextButton(
              onPressed: widget.locked ? null : () => widget.onChanged(order),
              child: Text(strings.get('Use this order')),
            ),
        ] else if (q.type == 'matching') ...[
          Text(
            strings.get(
              'Choose a match for each item, in the order shown above.',
            ),
          ),
          const SizedBox(height: 16),
          ...List.generate(
            q.correctAnswers.length,
            (i) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: DropdownButtonFormField<String>(
                key: ValueKey('${q.id}_$i'),
                initialValue:
                    widget.answer.length > i && widget.answer[i].isNotEmpty
                    ? widget.answer[i]
                    : null,
                decoration: InputDecoration(
                  labelText: '${strings.get('Item')} ${i + 1}',
                ),
                items: options
                    .map(
                      (o) => DropdownMenuItem(value: o.id, child: Text(o.text)),
                    )
                    .toList(),
                onChanged: widget.locked
                    ? null
                    : (v) {
                        final values = List.generate(
                          q.correctAnswers.length,
                          (j) =>
                              widget.answer.length > j ? widget.answer[j] : '',
                        );
                        values[i] = v!;
                        widget.onChanged(values);
                      },
              ),
            ),
          ),
        ] else
          ...options.asMap().entries.map((entry) {
            final o = entry.value;
            final selected = widget.answer.contains(o.id);
            final isCorrect =
                widget.revealed && q.correctAnswers.contains(o.id);
            final wrong = widget.revealed && selected && !isCorrect;
            final tint = isCorrect
                ? MichiColors.green
                : wrong
                ? MichiColors.orange
                : selected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outlineVariant;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                button: true,
                selected: selected,
                label: '${strings.get('Option')} ${entry.key + 1}: ${o.text}',
                child: Material(
                  color: isCorrect
                      ? MichiColors.green.withValues(alpha: .09)
                      : wrong
                      ? MichiColors.orange.withValues(alpha: .09)
                      : selected
                      ? Theme.of(context).colorScheme.primary
                            .withValues(alpha: .05)
                      : Theme.of(context).colorScheme.surfaceContainerLowest,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: tint,
                      width: selected || isCorrect ? 1.8 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: widget.locked
                        ? null
                        : () {
                            if (q.type == 'multiple') {
                              final answer = List<String>.from(widget.answer);
                              selected ? answer.remove(o.id) : answer.add(o.id);
                              widget.onChanged(answer);
                            } else {
                              widget.onChanged([o.id]);
                            }
                          },
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Container(
                            width: 29,
                            height: 29,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: tint.withValues(alpha: .1),
                            ),
                            child: Text(
                              String.fromCharCode(65 + entry.key),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              o.text,
                              style: const TextStyle(fontSize: 18, height: 1.5),
                            ),
                          ),
                          if (isCorrect)
                            const Icon(
                              Icons.check_circle,
                              color: MichiColors.green,
                              size: 21,
                            )
                          else if (wrong)
                            const Icon(
                              Icons.cancel,
                              color: MichiColors.orange,
                              size: 21,
                            )
                          else if (selected)
                            Icon(
                              q.type == 'multiple'
                                  ? Icons.check_box
                                  : Icons.radio_button_checked,
                              color: tint,
                              size: 21,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        if (q.type == 'multiple')
          Text(
            strings.get('Select all correct answers.'),
            style: const TextStyle(fontSize: 12, color: MichiColors.muted),
          ),
      ],
    );
  }
}

class StudyAudioPlayer extends ConsumerStatefulWidget {
  const StudyAudioPlayer({
    super.key,
    required this.asset,
    this.examMode = false,
    this.alreadyPlayed = false,
    this.locked = false,
    this.onExamPlaybackStart,
  });
  final String asset;
  final bool examMode;
  final bool alreadyPlayed, locked;
  final Future<bool> Function()? onExamPlaybackStart;
  @override
  ConsumerState<StudyAudioPlayer> createState() => _AudioState();
}

class _AudioState extends ConsumerState<StudyAudioPlayer> {
  final player = AudioPlayer();
  late final AppController app;
  bool ready = false, played = false, starting = false;
  String? error, temporaryPath;
  double speed = 1;
  @override
  void initState() {
    super.initState();
    app = ref.read(appProvider);
    app.addListener(_connectionChanged);
    load();
  }

  void _connectionChanged() {
    if (app.requireInternet && !app.onlineReady) {
      unawaited(player.pause().catchError((_) {}));
    }
  }

  Future<void> load() async {
    try {
      if (widget.asset.startsWith('assets/')) {
        await player.setAsset(widget.asset);
      } else {
        final bytes = await ref.read(appProvider).media(widget.asset);
        final mime = widget.asset.endsWith('.wav')
            ? 'audio/wav'
            : widget.asset.endsWith('.ogg')
            ? 'audio/ogg'
            : widget.asset.endsWith('.m4a')
            ? 'audio/mp4'
            : 'audio/mpeg';
        temporaryPath = await loadCachedAudio(player, bytes, mime);
      }
      if (mounted) {
        setState(() => ready = true);
      } else {
        await removeCachedAudio(temporaryPath);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = 'Audio could not be loaded. Redownload the package.',
        );
      }
    }
  }

  Future<void> play() async {
    if (!app.onlineReady) return;
    if (starting || !ready || (widget.examMode && widget.locked)) return;
    setState(() => starting = true);
    try {
      if (widget.examMode) {
        if (played || widget.alreadyPlayed) return;
        final permitted = await widget.onExamPlaybackStart?.call() ?? false;
        if (!permitted || !mounted) return;
        setState(() => played = true);
      } else {
        await player.seek(Duration.zero);
      }
      if (mounted) setState(() => starting = false);
      if (app.onlineReady) await player.play();
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Playback failed. Report the media issue.');
      }
    } finally {
      if (mounted) setState(() => starting = false);
    }
  }

  @override
  void dispose() {
    app.removeListener(_connectionChanged);
    player.dispose().then((_) => removeCachedAudio(temporaryPath));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(Localizations.localeOf(context).languageCode);
    return SurfaceCard(
      child: Column(
        children: [
          if (error != null)
            Text(strings.get(error!))
          else
            StreamBuilder<PlayerState>(
              stream: player.playerStateStream,
              builder: (context, s) {
                final playing = s.data?.playing ?? false;
                return Row(
                  children: [
                    IconButton(
                      tooltip: strings.get(
                        widget.examMode
                            ? 'Play recording once'
                            : playing
                            ? 'Pause'
                            : 'Play recording',
                      ),
                      onPressed:
                          !ready ||
                              starting ||
                              (widget.examMode &&
                                  (widget.locked ||
                                      played ||
                                      widget.alreadyPlayed ||
                                      playing ||
                                      widget.onExamPlaybackStart == null))
                          ? null
                          : playing
                          ? () async {
                              await player.pause();
                            }
                          : play,
                      icon: Icon(
                        playing
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_fill,
                        size: 38,
                        color: MichiColors.green,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        strings.get('Listen carefully'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (!widget.examMode)
                      DropdownButton<double>(
                        value: speed,
                        items: [.75, 1.0, 1.25, 1.5]
                            .map(
                              (s) => DropdownMenuItem(
                                value: s,
                                child: Text('$s×'),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          setState(() => speed = v!);
                          player.setSpeed(speed);
                        },
                      ),
                  ],
                );
              },
            ),
          if (widget.examMode)
            Text(
              strings.get('Exam mode · one playback · normal speed'),
              style: const TextStyle(fontSize: 11),
            ),
        ],
      ),
    );
  }
}
