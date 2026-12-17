import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/content_bank.dart';
import '../../core/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/localized_text.dart';
import '../../shared/widgets.dart';
import '../../shared/preparation_banner.dart';
import 'exam_bank_quiz.dart';

class ExamBankSectionsScreen extends ConsumerStatefulWidget {
  const ExamBankSectionsScreen({super.key, required this.course});

  final BankCourse course;

  @override
  ConsumerState<ExamBankSectionsScreen> createState() =>
      _ExamBankSectionsScreenState();
}

class _ExamBankSectionsScreenState
    extends ConsumerState<ExamBankSectionsScreen> {
  final _downloads = <BankSection>{};
  late final Map<BankSection, Future<BankSectionStatus>> _statuses;
  BankSection? _opening;

  QuestionBank get _bank => ref.read(questionBankProvider);

  @override
  void initState() {
    super.initState();
    _statuses = {
      for (final section in BankSection.values)
        section: _bank.status(widget.course, section),
    };
  }

  Future<void> _open(BankSection section) async {
    if (_opening != null) return;
    setState(() => _opening = section);
    try {
      final questions = await _bank.questions(widget.course, section);
      if (!mounted) return;
      if (questions.isEmpty) {
        showMessage(context, 'This section is unavailable.');
        return;
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ExamBankQuizScreen(
            course: widget.course,
            section: section,
            questions: questions,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Couldn’t open this section. Try again.');
      }
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  Future<void> _download(BankSection section) async {
    if (_downloads.contains(section)) return;
    setState(() => _downloads.add(section));
    try {
      await _bank.download(widget.course, section);
      if (mounted) _reload(section);
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Couldn’t save this section. Try again.');
      }
    } finally {
      if (mounted) setState(() => _downloads.remove(section));
    }
  }

  void _reload(BankSection section) => setState(() {
    _statuses[section] = _bank.status(widget.course, section);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = AppStrings(Localizations.localeOf(context).languageCode);
    return Scaffold(
      bottomNavigationBar: const PreparationBanner(),
      appBar: AppBar(title: Text(widget.course.title)),
      body: SafeArea(
        top: false,
        child: PageBody(
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                color: theme.brightness == Brightness.light
                    ? MichiColors.lime
                    : scheme.primaryContainer,
              ),
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Pill(
                    'Practice',
                    color: scheme.surface.withValues(alpha: .55),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.course.title,
                    style: theme.textTheme.headlineLarge,
                  ),
                  const SizedBox(height: 4),
                  LocalizedText(
                    'Choose a section to study.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            for (final section in BankSection.values) ...[
              FutureBuilder<BankSectionStatus>(
                future: _statuses[section],
                builder: (context, snapshot) {
                  final downloading = _downloads.contains(section);
                  final loading =
                      snapshot.connectionState != ConnectionState.done;
                  final status = snapshot.data;
                  final available = !loading && status?.available == true;
                  final downloaded = status?.downloaded == true;
                  final subtitle = loading
                      ? strings.get('Loading…')
                      : snapshot.hasError
                      ? strings.get('Couldn’t load this section.')
                      : available
                      ? status!.count == 1
                            ? strings.get('1 question')
                            : strings.format('{count} questions', {
                                'count': status.count,
                              })
                      : strings.get('Unavailable');
                  return SurfaceCard(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          key: ValueKey('bank-section-${section.name}'),
                          leading: CircleAvatar(
                            radius: 23,
                            backgroundColor: scheme.secondaryContainer,
                            foregroundColor: scheme.onSecondaryContainer,
                            child: Icon(switch (section) {
                              BankSection.vocabulary => Icons.translate_rounded,
                              BankSection.kanji => Icons.draw_outlined,
                              BankSection.listening => Icons.headphones_rounded,
                            }),
                          ),
                          contentPadding: EdgeInsets.zero,
                          title: LocalizedText(
                            section.title,
                            style: theme.textTheme.titleLarge,
                          ),
                          subtitle: Text(subtitle),
                          trailing: _opening == section
                              ? const _SmallProgress()
                              : const Icon(Icons.chevron_right_rounded),
                          onTap: available && _opening == null
                              ? () => _open(section)
                              : null,
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: snapshot.hasError
                              ? TextButton(
                                  onPressed: () => _reload(section),
                                  child: const LocalizedText('Retry'),
                                )
                              : OutlinedButton.icon(
                                  key: ValueKey(
                                    'bank-download-${section.name}',
                                  ),
                                  onPressed:
                                      available && !downloaded && !downloading
                                      ? () => _download(section)
                                      : null,
                                  icon: downloading
                                      ? const _SmallProgress()
                                      : Icon(
                                          downloaded
                                              ? Icons.check_circle_outline
                                              : Icons.download_rounded,
                                        ),
                                  label: LocalizedText(
                                    downloading
                                        ? 'Downloading…'
                                        : downloaded
                                        ? 'Downloaded'
                                        : 'Download',
                                  ),
                                ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

class _SmallProgress extends StatelessWidget {
  const _SmallProgress();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 16,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}
