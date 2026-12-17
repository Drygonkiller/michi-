import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_controller.dart';
import 'models.dart';
import 'study_repository.dart';

enum BankCourse {
  n5('JLPT N5', 'jlpt', 'N5', 'content/jlpt/n5'),
  n4('JLPT N4', 'jlpt', 'N4', 'content/jlpt/n4'),
  n3('JLPT N3', 'jlpt', 'N3', 'content/jlpt/n3'),
  n2('JLPT N2', 'jlpt', 'N2', 'content/jlpt/n2'),
  n1('JLPT N1', 'jlpt', 'N1', 'content/jlpt/n1'),
  jft('JFT-Basic', 'jft', 'JFT-Basic', 'content/jft'),
  ssw('SSW', 'ssw', 'SSW', 'content/ssw'),
  jpt('JPT', 'jpt', '', 'content/jpt');

  const BankCourse(this.title, this.exam, this.level, this.assetDirectory);

  final String title, exam, level, assetDirectory;
  String get slug => name;
}

enum BankSection {
  vocabulary('Vocabulary', 500),
  kanji('Kanji', 500),
  listening('Listening', 250);

  const BankSection(this.title, this.expectedCount);

  final String title;
  final int expectedCount;

  String assetPath(BankCourse course) => '${course.assetDirectory}/$name.json';
}

@immutable
class BankSectionStatus {
  const BankSectionStatus({required this.count, required this.downloaded});

  final int count;
  final bool downloaded;
  bool get available => count > 0;
}

abstract interface class QuestionBank {
  Future<BankSectionStatus> status(BankCourse course, BankSection section);
  Future<List<StudyQuestion>> questions(BankCourse course, BankSection section);
  Future<void> download(BankCourse course, BankSection section);
}

final questionBankProvider = Provider<QuestionBank>(
  (ref) =>
      BundledQuestionBank(ref.watch(appProvider.select((app) => app.repo))),
);

class BundledQuestionBank implements QuestionBank {
  BundledQuestionBank(this._repository, {AssetBundle? bundle})
    : _bundle = bundle ?? rootBundle;

  final StudyRepository _repository;
  final AssetBundle _bundle;
  Future<Set<String>>? _assetPaths;
  final _sections = <(BankCourse, BankSection), Future<_BankData?>>{};

  @override
  Future<BankSectionStatus> status(
    BankCourse course,
    BankSection section,
  ) async {
    final bank = await _load(course, section);
    if (bank == null) {
      return const BankSectionStatus(count: 0, downloaded: false);
    }
    return BankSectionStatus(
      count: bank.questions.length,
      downloaded: await _repository.isBundledSectionDownloaded(
        bank.manifest.id,
      ),
    );
  }

  @override
  Future<List<StudyQuestion>> questions(
    BankCourse course,
    BankSection section,
  ) async {
    final bank = await _load(course, section);
    if (bank == null) return const [];
    await _repository.saveBundledSection(
      bank.manifest,
      bank.questions,
      downloaded: false,
    );
    return bank.questions;
  }

  @override
  Future<void> download(BankCourse course, BankSection section) async {
    final bank = await _load(course, section);
    if (bank == null) {
      throw StateError('${course.title} ${section.title} is unavailable.');
    }
    // Questions are saved in SQLite. Audio already lives on-device as a
    // bundled asset, so downloading does not duplicate the recording files.
    await _repository.saveBundledSection(
      bank.manifest,
      bank.questions,
      downloaded: true,
    );
  }

  Future<_BankData?> _load(BankCourse course, BankSection section) {
    final key = (course, section);
    return _sections.putIfAbsent(key, () async {
      try {
        final assets = await (_assetPaths ??= AssetManifest.loadFromAssetBundle(
          _bundle,
        ).then((manifest) => manifest.listAssets().toSet()));
        final path = section.assetPath(course);
        if (!assets.contains(path)) return null;
        final raw = await _bundle.loadString(path, cache: false);
        final bank = await compute(_decodeBankSection, (
          course: course,
          section: section,
          raw: raw,
        ));
        for (final question in bank.questions) {
          final audio = question.audioAsset;
          if (audio != null && !assets.contains(audio)) {
            throw FormatException(
              'Missing bundled recording for ${question.id}',
            );
          }
        }
        return bank;
      } catch (_) {
        _sections.remove(key);
        rethrow;
      }
    });
  }
}

@immutable
class _BankData {
  const _BankData(this.manifest, this.questions);

  final PackageManifest manifest;
  final List<StudyQuestion> questions;
}

_BankData _decodeBankSection(
  ({BankCourse course, BankSection section, String raw}) input,
) {
  final (:course, :section, :raw) = input;
  final decoded = jsonDecode(raw);
  if (decoded is! List || decoded.length != section.expectedCount) {
    throw FormatException(
      'Wrong question count in ${section.assetPath(course)}',
    );
  }
  final questions = <StudyQuestion>[];
  final ids = <String>{};
  final audioPaths = <String>{};
  final idPattern = RegExp(r'^[a-z0-9-]+$');
  final audioPattern = RegExp(r'^audio/[a-z0-9-]+\.mp3$');
  for (final row in decoded) {
    if (row is! Map<String, dynamic>) {
      throw const FormatException('Invalid bundled question.');
    }
    final id = row['id'];
    final prompt = row['prompt'];
    final level = row['level'];
    final choices = row['options'];
    final correctIndex = row['correctIndex'];
    if (id is! String ||
        !idPattern.hasMatch(id) ||
        !ids.add(id) ||
        prompt is! String ||
        prompt.trim().isEmpty ||
        row['section'] != section.name ||
        level is! String ||
        (course == BankCourse.jpt
            ? !const {'N4', 'N5'}.contains(level)
            : level != course.level) ||
        choices is! List ||
        choices.length != 4 ||
        correctIndex is! int ||
        correctIndex < 0 ||
        correctIndex >= choices.length) {
      throw FormatException(
        'Invalid question in ${section.assetPath(course)}: $id',
      );
    }
    final options = [
      for (var index = 0; index < choices.length; index++)
        QuestionOption(
          id: const ['a', 'b', 'c', 'd'][index],
          text: _choiceText(choices[index], section),
        ),
    ];
    final String? audioAsset;
    if (section == BankSection.listening) {
      final audio = row['audioPath'];
      if (audio is! String ||
          !audioPattern.hasMatch(audio) ||
          !audioPaths.add(audio)) {
        throw FormatException('Invalid recording path for $id');
      }
      audioAsset = '${course.assetDirectory}/$audio';
    } else {
      audioAsset = null;
    }
    final openJlpt = row['source'] == 'OpenJLPT';
    questions.add(
      StudyQuestion(
        id: id,
        exam: course.exam,
        level: level,
        category: section.title,
        type: section == BankSection.listening ? 'audio' : 'single',
        prompt: prompt,
        furigana: row['furigana'] as String? ?? '',
        translations: _languageText(row['translations']),
        explanations: {
          ..._languageText(row['explanation']),
          ..._languageText(row['explanations']),
        },
        options: List.unmodifiable(options),
        correctAnswers: [options[correctIndex].id],
        audioAsset: audioAsset,
        subcategory: row['type'] as String? ?? '',
        sourceType: openJlpt ? 'licensed' : 'original',
        sourceReference: openJlpt
            ? 'OpenJLPT · ${row['openjlpt_id'] ?? ''}'
            : 'Michi',
        copyrightStatus: openJlpt ? 'CC BY-SA 4.0' : 'original',
      ),
    );
  }
  final bytes = utf8.encode(raw);
  return _BankData(
    PackageManifest(
      id: 'bundled-${course.slug}-${section.name}',
      title: '${course.title} · ${section.title}',
      exam: course.exam,
      level: course.level,
      category: section.title,
      version: 1,
      filePath: section.assetPath(course),
      fileSize: bytes.length,
      checksum: sha256.convert(bytes).toString(),
      questionCount: questions.length,
    ),
    List.unmodifiable(questions),
  );
}

String _choiceText(Object? value, BankSection section) {
  if (section == BankSection.listening && value is Map) {
    final japanese = value['japanese'];
    final english = value['english'];
    if (japanese is String &&
        japanese.trim().isNotEmpty &&
        english is String &&
        english.trim().isNotEmpty) {
      return _japaneseChoice(japanese);
    }
  } else if (section != BankSection.listening &&
      value is String &&
      value.trim().isNotEmpty) {
    return _japaneseChoice(value);
  }
  throw const FormatException('Invalid bundled question option.');
}

String _japaneseChoice(String value) {
  final text = value.trim();
  if (!RegExp(r'[\u3040-\u30ff\u3400-\u9fff]').hasMatch(text) ||
      RegExp(r'[A-Za-zＡ-Ｚａ-ｚ]').hasMatch(text)) {
    throw const FormatException(
      'A bundled answer must contain Japanese text only.',
    );
  }
  return text;
}

Map<String, String> _languageText(Object? value) {
  if (value is String && value.trim().isNotEmpty) return {'en': value};
  if (value is! Map) return const {};
  return {
    for (final entry in value.entries)
      if (entry.key is String && entry.value is String)
        entry.key as String: entry.value as String,
  };
}
