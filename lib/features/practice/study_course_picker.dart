import 'package:flutter/material.dart';

import '../../core/app_controller.dart';
import '../../shared/localized_text.dart';

/// A learner's course selection, independent of their long-term study goal.
class StudyCourse {
  const StudyCourse({required this.exam, this.level = '', this.fieldId = ''});

  final String exam, level, fieldId;

  bool matches(StudyCourse other) =>
      exam == other.exam &&
      (exam != 'jlpt' || level == other.level) &&
      (exam != 'ssw' || fieldId == other.fieldId);
}

Future<void> applyStudyCourse(AppController app, StudyCourse course) async {
  if (course.exam == 'jlpt') await app.set('level', course.level);
  if (course.exam == 'ssw') await app.set('fieldId', course.fieldId);
  await app.set('exam', course.exam);
}

/// Lists every course so changing level never requires finishing a quiz.
Future<StudyCourse?> chooseStudyCourse(
  BuildContext context,
  AppController app, {
  StudyCourse? current,
  String description =
      'Choose any course. Your unfinished practice is saved for later.',
}) => showModalBottomSheet<StudyCourse>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheetContext) {
    Widget courseTile(StudyCourse course, String title, IconData icon) {
      final selected = current?.matches(course) ?? false;
      return ListTile(
        leading: Icon(icon),
        title: Text(title),
        selected: selected,
        trailing: selected ? const Icon(Icons.check_circle_outline) : null,
        onTap: () => Navigator.pop(sheetContext, course),
      );
    }

    final fields = app
        .items('sswFields')
        .where((field) => field['enabled'] != false);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * .85,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LocalizedText(
                    'Change course',
                    style: Theme.of(sheetContext).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  LocalizedText(description),
                ],
              ),
            ),
            for (final level in ['N5', 'N4', 'N3', 'N2', 'N1'])
              courseTile(
                StudyCourse(exam: 'jlpt', level: level),
                'JLPT $level',
                Icons.menu_book_outlined,
              ),
            const Divider(),
            courseTile(
              const StudyCourse(exam: 'jft'),
              'JFT-Basic',
              Icons.chat_bubble_outline,
            ),
            courseTile(
              const StudyCourse(exam: 'jpt'),
              'JPT',
              Icons.school_outlined,
            ),
            const Divider(),
            for (final field in fields)
              courseTile(
                StudyCourse(exam: 'ssw', fieldId: field['id'] as String),
                'SSW · ${app.t('${field['title']}')}',
                Icons.work_outline,
              ),
            if (fields.isEmpty)
              courseTile(
                StudyCourse(exam: 'ssw', fieldId: app.fieldId),
                'SSW',
                Icons.work_outline,
              ),
          ],
        ),
      ),
    );
  },
);
