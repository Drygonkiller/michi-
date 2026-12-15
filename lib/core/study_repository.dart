import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../features/content/content_validator.dart';
import 'database/spaced_review.dart';
import 'database/study_database.dart';
import 'firebase/online_library.dart';
import 'models.dart';

/// Local-first study data. Network failures never discard activity: every user
/// mutation and its durable outbox entry are committed in the same transaction.
typedef StudyTrackCount = ({
  String exam,
  String level,
  String fieldId,
  int count,
});

class StudyRepository {
  StudyRepository({
    StudyDatabase? database,
    Future<String> Function()? starterLoader,
    DateTime Function()? clock,
    this.seedStarter = true,
    this.preserveExistingLibrary = false,
  }) : database = database ?? StudyDatabase(),
       _starterLoader =
           starterLoader ??
           (() => rootBundle.loadString('assets/content/starter.json')),
       _clock = clock ?? DateTime.now;
  final StudyDatabase database;
  final Future<String> Function() _starterLoader;
  final DateTime Function() _clock;
  final bool seedStarter;
  final bool preserveExistingLibrary;
  Future<void>? _initializing;
  final _random = Random.secure();

  static const maxCachedMediaBytes = 256 * 1024 * 1024;
  static const maxMediaItemBytes = 32 * 1024 * 1024;

  Future<Uint8List?> readMedia(String path) async {
    await initialize();
    final rows = await _select('SELECT bytes FROM media_cache WHERE path=?', [
      path,
    ]);
    if (rows.isEmpty) return null;
    await database.customStatement(
      'UPDATE media_cache SET accessed_at=? WHERE path=?',
      [_clock().toUtc().toIso8601String(), path],
    );
    return rows.first.read<Uint8List>('bytes');
  }

  /// Media is downloaded once from the configured Firebase Storage project.
  /// A bounded persistent LRU avoids unbounded storage growth on budget phones.
  Future<void> saveMedia(String path, Uint8List bytes) async {
    await initialize();
    if (path.isEmpty ||
        path.length > 2000 ||
        path.contains('..') ||
        bytes.isEmpty ||
        bytes.length > maxMediaItemBytes) {
      throw ArgumentError('Invalid media path or media exceeds 32 MB');
    }
    await database.transaction(() async {
      await database.customStatement(
        'INSERT INTO media_cache(path,bytes,size,accessed_at) VALUES(?,?,?,?) '
        'ON CONFLICT(path) DO UPDATE SET bytes=excluded.bytes,size=excluded.size,accessed_at=excluded.accessed_at',
        [path, bytes, bytes.length, _clock().toUtc().toIso8601String()],
      );
      final total = (await _select(
        'SELECT COALESCE(SUM(size),0) AS size FROM media_cache',
      )).first.read<int>('size');
      var remaining = total;
      if (remaining <= maxCachedMediaBytes) return;
      final candidates = await _select(
        'SELECT path,size FROM media_cache WHERE path<>? ORDER BY accessed_at,path',
        [path],
      );
      for (final row in candidates) {
        await database.customStatement('DELETE FROM media_cache WHERE path=?', [
          row.read<String>('path'),
        ]);
        remaining -= row.read<int>('size');
        if (remaining <= maxCachedMediaBytes) break;
      }
    });
  }

  Future<void> initialize() =>
      _initializing ??= _initialize().catchError((Object error) {
        _initializing = null;
        throw error;
      });

  /// Reinstall the bundled content after the learner explicitly deletes it.
  /// Existing notes, attempts and bookmarks stay attached to their stable IDs.
  Future<void> restoreStarter() async {
    if (!seedStarter) {
      throw StateError('Practice content is supplied by the online library.');
    }
    await initialize();
    final json = Map<String, dynamic>.from(
      jsonDecode(await _starterLoader()) as Map,
    );
    final manifest = PackageManifest.fromJson(
      Map<String, dynamic>.from(json['manifest'] as Map),
    );
    await _importValidated(
      validateContentPack(json, manifest, allowStarterReview: true),
    );
  }

  Future<void> _initialize() async {
    if (!seedStarter) return;
    if (preserveExistingLibrary &&
        (await _select(
          'SELECT 1 FROM packages UNION ALL SELECT 1 FROM local_state '
          "WHERE id='session' OR id GLOB 'paused-session:*' LIMIT 1",
        )).isNotEmpty) {
      return;
    }
    final raw = jsonDecode(await _starterLoader()) as Map;
    final json = Map<String, dynamic>.from(raw);
    final manifest = PackageManifest.fromJson(
      Map<String, dynamic>.from(json['manifest'] as Map),
    );
    final installed = await _select(
      'SELECT version FROM packages WHERE id = ?',
      [manifest.id],
    );
    final seeded = await _select(
      'SELECT version FROM content_state WHERE id=?',
      [manifest.id],
    );
    if (installed.isEmpty && seeded.isNotEmpty) return;
    if (installed.isNotEmpty &&
        installed.first.read<int>('version') >= manifest.version) {
      return;
    }
    await _importValidated(
      validateContentPack(json, manifest, allowStarterReview: true),
    );
    await database.customStatement(
      'INSERT INTO content_state(id,version) VALUES(?,?) '
      'ON CONFLICT(id) DO UPDATE SET version=excluded.version',
      [manifest.id, manifest.version],
    );
  }

  Future<List<StudyQuestion>> questions({
    String? exam,
    String? level,
    String? category,
    String? fieldId,
    String? search,
    int limit = 50,
    bool mistakesOnly = false,
    bool bookmarksOnly = false,
    bool dueOnly = false,
    int offset = 0,
  }) async {
    await initialize();
    final where = <String>[], args = <Object>[];
    for (final filter in {
      'exam': exam,
      'level': level,
      'category': category,
      'field_id': fieldId,
    }.entries) {
      if (filter.value?.isNotEmpty == true) {
        where.add('q.${filter.key} = ?');
        args.add(filter.value!);
      }
    }
    if (mistakesOnly) {
      where.add(
        'EXISTS (SELECT 1 FROM reviews r WHERE r.question_id=q.id AND r.last_correct=0)',
      );
    }
    if (bookmarksOnly) {
      where.add(
        'EXISTS (SELECT 1 FROM bookmarks b WHERE b.id=q.id AND b.deleted=0)',
      );
    }
    if (dueOnly) {
      where.add(
        'EXISTS (SELECT 1 FROM reviews r WHERE r.question_id=q.id AND r.due_at<=?)',
      );
      args.add(_clock().toUtc().toIso8601String());
    }
    final term = search?.trim().toLowerCase() ?? '';
    if (term.isNotEmpty) {
      if (term.runes.length >= 3) {
        where.add(
          'q.id IN (SELECT question_id FROM question_search WHERE question_search MATCH ?)',
        );
        args.add('"${term.replaceAll('"', '""')}"');
      } else {
        where.add(
          'q.id IN (SELECT question_id FROM short_search WHERE term = ?)',
        );
        args.add(term);
      }
    }
    args.add(limit.clamp(1, 500));
    args.add(max(0, offset));
    final rows = await _select(
      'SELECT q.json FROM questions q '
      '${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} ORDER BY q.id LIMIT ? OFFSET ?',
      args,
    );
    return rows
        .map(
          (r) => StudyQuestion.fromJson(
            jsonDecode(r.read<String>('json')) as Map<String, dynamic>,
          ),
        )
        .toList();
  }

  Future<StudyQuestion?> question(String id) async {
    await initialize();
    final rows = await _select('SELECT json FROM questions WHERE id = ?', [id]);
    return rows.isEmpty
        ? null
        : StudyQuestion.fromJson(jsonDecode(rows.first.read<String>('json')));
  }

  Future<StudyStats> stats() async {
    await initialize();
    final aggregate = (await _select(
      'SELECT COUNT(*) AS total, COALESCE(SUM(correct),0) AS correct, '
      'COALESCE(SUM(seconds),0) AS seconds FROM attempts',
    )).first;
    final categories = await _select(
      'SELECT category, COUNT(*) AS total, SUM(correct) AS correct FROM attempts GROUP BY category',
    );
    final days = await _select(
      'SELECT day, COUNT(DISTINCT question_id) AS meaningful, '
      'MIN(200, SUM(CASE WHEN correct=1 THEN 10 ELSE 4 END)) AS xp FROM attempts GROUP BY day ORDER BY day DESC',
    );
    final eligible = days
        .where((r) => r.read<int>('meaningful') >= 10)
        .map((r) => r.read<String>('day'))
        .toSet();
    final now = _clock();
    // UTC calendar iteration avoids 23/25-hour daylight-saving days affecting
    // streak continuity. Study-day labels themselves follow the device timezone.
    var cursor = DateTime.utc(now.year, now.month, now.day);
    final today = _day(cursor);
    if (!eligible.contains(today)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (eligible.contains(_day(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    final total = aggregate.read<int>('total'),
        correct = aggregate.read<int>('correct');
    return StudyStats(
      total: total,
      correct: correct,
      today: days
          .where((r) => r.read<String>('day') == today)
          .fold(0, (n, r) => n + r.read<int>('meaningful')),
      streak: streak,
      xp: days.fold(0, (n, r) => n + r.read<int>('xp')),
      minutes: aggregate.read<int>('seconds') ~/ 60,
      accuracy: total == 0 ? 0 : correct / total,
      categoryAccuracy: {
        for (final r in categories)
          r.read<String>('category'):
              r.read<int>('correct') / r.read<int>('total'),
      },
      history: await history(),
    );
  }

  /// Count tracks in SQLite without decoding every question's full JSON.
  Future<List<StudyTrackCount>> studyTrackCounts() async {
    await initialize();
    final rows = await _select(
      'SELECT exam,level,field_id,COUNT(*) AS question_count FROM questions '
      'GROUP BY exam,level,field_id ORDER BY exam,level,field_id',
    );
    return [
      for (final row in rows)
        (
          exam: row.read<String>('exam'),
          level: row.read<String>('level'),
          fieldId: row.read<String>('field_id'),
          count: row.read<int>('question_count'),
        ),
    ];
  }

  Future<void> recordAttempt(
    StudyQuestion q,
    List<String> answer, {
    int seconds = 30,
    String? attemptId,
    DateTime? studiedAt,
  }) async {
    await initialize();
    final now = studiedAt ?? _clock();
    final correct = scoreAnswer(q, answer), id = attemptId ?? _id();
    if (id.isEmpty || id.contains('/') || id.length > 400) {
      throw ArgumentError('Invalid attempt ID');
    }
    final payload = <String, dynamic>{
      'id': id,
      'questionId': q.id,
      'exam': q.exam,
      'level': q.level,
      'category': q.category,
      'answer': answer,
      'correct': correct,
      'seconds': seconds.clamp(0, 7200),
      'studiedAt': now.toUtc().toIso8601String(),
      'day': _day(now),
    };
    await database.transaction(() async {
      if (await _attemptAlreadyRecorded(id, q, answer, correct)) return;
      await _insertAttempt(id, payload);
      await _grade(q.id, correct ? 4 : 1, correct, now);
      await _queue('progress', id, payload);
    });
  }

  /// Retain server-validated JPT snapshots in the existing question store so
  /// mistakes, history, search and spaced review share their normal stable IDs.
  /// This is an additive cache: it never replaces a library or saved session.
  Future<void> cacheJptQuestions(List<StudyQuestion> questions) async {
    await initialize();
    if (questions.isEmpty) return;
    final level = questions.first.level;
    if (!{'N1', 'N2', 'N3', 'N4', 'N5'}.contains(level) ||
        questions.any((q) => q.exam != 'jpt' || q.level != level)) {
      throw ArgumentError('JPT snapshots must belong to one valid level');
    }
    final packageId = 'jpt-live-${level.toLowerCase()}';
    final manifest = PackageManifest(
      id: packageId,
      title: 'JPT $level online practice',
      exam: 'jpt',
      level: level,
      version: 1,
      filePath: 'firestore/jpt_questions',
      fileSize: 0,
      checksum: '',
      questionCount: questions.length,
    );
    validateContentPack({
      'questions': questions.map((q) => q.toJson()).toList(),
    }, manifest);
    await database.transaction(() async {
      final previous = await _select('SELECT json FROM packages WHERE id=?', [
        packageId,
      ]);
      await database.customStatement(
        'INSERT OR IGNORE INTO packages(id,version,json,downloaded_at) VALUES(?,?,?,?)',
        [
          packageId,
          1,
          jsonEncode(manifest.toJson()),
          _clock().toUtc().toIso8601String(),
        ],
      );
      var changed = false;
      for (final q in questions) {
        final old = await _select(
          'SELECT package_id,json FROM questions WHERE id=?',
          [q.id],
        );
        if (old.isNotEmpty &&
            old.first.read<String>('package_id') != packageId) {
          throw StateError('JPT question ID conflicts with another library');
        }
        final encoded = jsonEncode(q.toJson());
        if (old.isNotEmpty && old.first.read<String>('json') == encoded) {
          continue;
        }
        changed = true;
        await database.customStatement(
          'DELETE FROM question_search WHERE question_id=?',
          [q.id],
        );
        await database.customStatement(
          'DELETE FROM short_search WHERE question_id=?',
          [q.id],
        );
        await database.customStatement(
          'INSERT INTO questions(id,package_id,exam,level,category,field_id,type,fingerprint,json) '
          'VALUES(?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET '
          'category=excluded.category,type=excluded.type,fingerprint=excluded.fingerprint,json=excluded.json',
          [
            q.id,
            packageId,
            q.exam,
            q.level,
            q.category,
            q.fieldId,
            q.type,
            questionFingerprint(q),
            encoded,
          ],
        );
        final text = [
          q.prompt,
          q.furigana,
          q.passage,
          ...q.translations.values,
          ...q.tags,
          ...q.options.map((o) => o.text),
        ].join(' ').toLowerCase();
        await database.customStatement(
          'INSERT INTO question_search(question_id,text) VALUES(?,?)',
          [q.id, text],
        );
        for (final token in _shortTerms(text)) {
          await database.customStatement(
            'INSERT OR IGNORE INTO short_search(term,question_id) VALUES(?,?)',
            [token, q.id],
          );
        }
      }
      if (!changed) return;
      final rows = await _select(
        'SELECT json FROM questions WHERE package_id=? ORDER BY id',
        [packageId],
      );
      final oldManifest = previous.isEmpty
          ? null
          : PackageManifest.fromJson(
              jsonDecode(previous.first.read<String>('json')),
            );
      final next = {
        ...manifest.toJson(),
        'version': (oldManifest?.version ?? 0) + 1,
        'questionCount': rows.length,
        'checksum': sha256
            .convert(
              utf8.encode(rows.map((r) => r.read<String>('json')).join('\n')),
            )
            .toString(),
      };
      await database.customStatement(
        'UPDATE packages SET version=?,json=?,downloaded_at=? WHERE id=?',
        [
          next['version'],
          jsonEncode(next),
          _clock().toUtc().toIso8601String(),
          packageId,
        ],
      );
    });
  }

  Future<bool> _attemptAlreadyRecorded(
    String id,
    StudyQuestion q,
    List<String> answer,
    bool correct,
  ) async {
    final previous = await _select(
      'SELECT question_id,answer,correct FROM attempts WHERE id=?',
      [id],
    );
    if (previous.isEmpty) return false;
    final row = previous.first;
    if (row.read<String>('question_id') != q.id ||
        row.read<String>('answer') != jsonEncode(answer) ||
        row.read<int>('correct') != (correct ? 1 : 0)) {
      throw StateError(
        'An attempt cannot be overwritten with a different answer',
      );
    }
    return true;
  }

  Future<void> saveHistory(HistoryEntry entry) async {
    await initialize();
    _validateHistory(entry);
    await database.transaction(() async {
      if ((await _select('SELECT 1 FROM exam_history WHERE id=?', [
        entry.id,
      ])).isNotEmpty) {
        return;
      }
      final now = _clock();
      if (entry.questionIds.isNotEmpty) {
        if (entry.total != entry.questionIds.length ||
            entry.questionIds.toSet().length != entry.questionIds.length ||
            entry.answers.keys.any((id) => !entry.questionIds.contains(id))) {
          throw ArgumentError(
            'Session question IDs do not match its answers/count',
          );
        }
        var scored = 0, skipped = 0;
        final answered = entry.answers.values.where((a) => a.isNotEmpty).length;
        final seconds = (entry.durationSeconds ~/ max(1, answered)).clamp(
          0,
          7200,
        );
        for (final questionId in entry.questionIds) {
          final answer = entry.answers[questionId] ?? const <String>[];
          if (answer.isEmpty) {
            skipped++;
            continue;
          }
          final rows = await _select('SELECT json FROM questions WHERE id=?', [
            questionId,
          ]);
          if (rows.isEmpty) {
            throw StateError(
              'A session question is no longer downloaded: $questionId',
            );
          }
          final q = StudyQuestion.fromJson(
            jsonDecode(rows.first.read<String>('json')),
          );
          final correct = scoreAnswer(q, answer),
              attemptId = '${entry.id}_$questionId';
          if (correct) scored++;
          if (await _attemptAlreadyRecorded(attemptId, q, answer, correct)) {
            continue;
          }
          final payload = <String, dynamic>{
            'id': attemptId,
            'questionId': q.id,
            'exam': q.exam,
            'level': q.level,
            'category': q.category,
            'answer': answer,
            'correct': correct,
            'seconds': seconds,
            'studiedAt': now.toUtc().toIso8601String(),
            'day': _day(now),
          };
          await _insertAttempt(attemptId, payload);
          await _grade(q.id, correct ? 4 : 1, correct, now);
          await _queue('progress', attemptId, payload);
        }
        if (scored != entry.correct || skipped != entry.skipped) {
          throw ArgumentError('Session result does not match scored answers');
        }
      }
      await database.customStatement(
        'INSERT INTO exam_history(id,started_at,json) VALUES(?,?,?)',
        [
          entry.id,
          entry.startedAt.toUtc().toIso8601String(),
          jsonEncode(entry.toJson()),
        ],
      );
      await _queue('exam_history', entry.id, entry.toJson());
    });
  }

  Future<List<HistoryEntry>> history() async {
    await initialize();
    final rows = await _select(
      'SELECT json FROM exam_history ORDER BY started_at DESC LIMIT 100',
    );
    return rows
        .map((r) => HistoryEntry.fromJson(jsonDecode(r.read<String>('json'))))
        .toList();
  }

  Future<void> toggleBookmark(String id, {String folder = 'Favorites'}) async {
    await initialize();
    await database.transaction(() async {
      final current = await isBookmarked(id);
      final payload = <String, dynamic>{
        'id': id,
        'folder': folder,
        'deleted': current,
        'updatedAt': _clock().toUtc().toIso8601String(),
      };
      await _mergeItem('bookmarks', id, payload);
      await _queue('bookmarks', id, payload);
    });
  }

  Future<bool> isBookmarked(String id) async {
    await initialize();
    return (await _select('SELECT 1 FROM bookmarks WHERE id=? AND deleted=0', [
      id,
    ])).isNotEmpty;
  }

  Future<void> saveNote(String id, String text) async {
    await initialize();
    if (text.length > 20000) {
      throw ArgumentError('Notes are limited to 20,000 characters');
    }
    final payload = <String, dynamic>{
      'id': id,
      'text': text,
      'deleted': text.isEmpty,
      'updatedAt': _clock().toUtc().toIso8601String(),
    };
    await database.transaction(() async {
      await _mergeItem('notes', id, payload);
      await _queue('notes', id, payload);
    });
  }

  Future<String> note(String id) async {
    await initialize();
    final rows = await _select(
      'SELECT text FROM notes WHERE id=? AND deleted=0',
      [id],
    );
    return rows.isEmpty ? '' : rows.first.read<String>('text');
  }

  Future<void> gradeReview(String id, int quality) async {
    await initialize();
    await database.transaction(
      () => _grade(id, quality, quality >= 3, _clock()),
    );
  }

  Future<void> _grade(
    String id,
    int quality,
    bool correct,
    DateTime now,
  ) async {
    final rows = await _select('SELECT * FROM reviews WHERE question_id=?', [
      id,
    ]);
    final old = rows.isEmpty
        ? ReviewSchedule(dueAt: now)
        : ReviewSchedule(
            repetitions: rows.first.read<int>('repetitions'),
            intervalDays: rows.first.read<int>('interval_days'),
            ease: rows.first.read<double>('ease'),
            dueAt: DateTime.parse(rows.first.read<String>('due_at')),
          );
    // Practising a familiar card before it is due still counts as study, but
    // must not multiply its review interval on every repeat in the same day.
    if (correct &&
        rows.isNotEmpty &&
        rows.first.read<int>('last_correct') == 1 &&
        old.dueAt.isAfter(now)) {
      return;
    }
    final next = old.grade(quality, now);
    await database.customStatement(
      'INSERT INTO reviews(question_id,repetitions,interval_days,ease,due_at,last_correct,updated_at) '
      'VALUES(?,?,?,?,?,?,?) ON CONFLICT(question_id) DO UPDATE SET repetitions=excluded.repetitions,'
      'interval_days=excluded.interval_days,ease=excluded.ease,due_at=excluded.due_at,last_correct=excluded.last_correct,updated_at=excluded.updated_at',
      [
        id,
        next.repetitions,
        next.intervalDays,
        next.ease,
        next.dueAt.toUtc().toIso8601String(),
        correct ? 1 : 0,
        now.toUtc().toIso8601String(),
      ],
    );
  }

  Future<List<InstalledPackage>> installedPackages() async {
    await initialize();
    final rows = await _select('SELECT * FROM packages ORDER BY id');
    return rows
        .map(
          (r) => InstalledPackage(
            manifest: PackageManifest.fromJson(
              jsonDecode(r.read<String>('json')),
            ),
            downloadedAt: DateTime.parse(r.read<String>('downloaded_at')),
          ),
        )
        .toList();
  }

  Future<void> importPack(
    List<int> compressed,
    PackageManifest manifest,
  ) async {
    await initialize();
    final validated = await compute(decodeContentPack, <String, dynamic>{
      'bytes': compressed,
      'manifest': manifest.toJson(),
    });
    await _importValidated(validated);
  }

  Future<bool> isBundledSectionDownloaded(String id) async {
    await initialize();
    return (await _select(
      'SELECT 1 FROM packages p JOIN content_state s '
      'ON s.id = p.id WHERE p.id = ?',
      [id],
    )).isNotEmpty;
  }

  /// Registers question IDs for review, notes and bookmarks. An explicit
  /// download also records the learner's offline selection atomically.
  Future<void> saveBundledSection(
    PackageManifest manifest,
    List<StudyQuestion> questions, {
    required bool downloaded,
  }) async {
    await initialize();
    await _importValidated(
      ValidatedPack(manifest, questions),
      bundledSection: true,
      markBundledDownload: downloaded,
    );
  }

  /// A validated server snapshot is required by the app before calling
  /// this. SQLite holds the validated session data and durable learner records;
  /// it does not grant permission to use the app without an internet connection.
  Future<OnlineLibraryReceipt> importOnlineLibrary(
    ValidatedOnlineLibrary library,
  ) async {
    await initialize();
    return database.transaction(() async {
      final existing = await _select('SELECT json FROM packages WHERE id=?', [
        library.pack.manifest.id,
      ]);
      final stateRows = await _select(
        'SELECT json FROM local_state WHERE id=?',
        ['online-library'],
      );
      final state = stateRows.isEmpty
          ? null
          : jsonDecode(stateRows.first.read<String>('json'))
                as Map<String, dynamic>;
      if (existing.isNotEmpty) {
        final installed = PackageManifest.fromJson(
          jsonDecode(existing.first.read<String>('json'))
              as Map<String, dynamic>,
        );
        if (installed.version > library.manifest.revision) {
          throw ContentValidationException([
            'Online library downgrades are not allowed',
          ]);
        }
        if (installed.version == library.manifest.revision &&
            installed.checksum != library.manifest.contentChecksum) {
          throw ContentValidationException([
            'Online content changed without a revision increase',
          ]);
        }
        if (installed.version == library.manifest.revision && state != null) {
          return OnlineLibraryReceipt(
            revision: installed.version,
            questionCount: installed.questionCount,
            catalog: Map<String, dynamic>.from(state['catalog'] as Map),
          );
        }
        if (!await _onlineLibraryPreservesActiveSession(library.pack)) {
          return OnlineLibraryReceipt(
            revision: installed.version,
            questionCount: installed.questionCount,
            catalog: state == null
                ? library.catalog
                : Map<String, dynamic>.from(state['catalog'] as Map),
            updateDeferred: true,
          );
        }
      }
      await _importValidated(
        library.pack,
        preserveCompatibleOnlineSession: true,
      );
      await database.customStatement(
        'INSERT INTO local_state(id,json) VALUES(?,?) '
        'ON CONFLICT(id) DO UPDATE SET json=excluded.json',
        [
          'online-library',
          jsonEncode({
            'revision': library.manifest.revision,
            'checksum': library.manifest.contentChecksum,
            'catalog': library.catalog,
          }),
        ],
      );
      return OnlineLibraryReceipt(
        revision: library.manifest.revision,
        questionCount: library.manifest.questionCount,
        catalog: library.catalog,
        updated: true,
      );
    });
  }

  /// Only the online library can retain sessions during replacement, and even
  /// that path must prove their question data unchanged inside this import
  /// transaction. Active and paused session rows are never rewritten by import.
  Future<void> _importValidated(
    ValidatedPack pack, {
    bool preserveCompatibleOnlineSession = false,
    bool bundledSection = false,
    bool markBundledDownload = false,
  }) async {
    await database.transaction(() async {
      final existing = await _select(
        'SELECT version,json FROM packages WHERE id=?',
        [pack.manifest.id],
      );
      if (markBundledDownload) {
        await database.customStatement(
          'INSERT INTO content_state(id,version) VALUES(?,?) '
          'ON CONFLICT(id) DO UPDATE SET version=excluded.version',
          [pack.manifest.id, pack.manifest.version],
        );
      }
      if (existing.isNotEmpty) {
        final old = PackageManifest.fromJson(
          jsonDecode(existing.first.read<String>('json')),
        );
        if (old.version > pack.manifest.version) {
          throw ContentValidationException([
            'Package downgrades are not allowed',
          ]);
        }
        if (old.version == pack.manifest.version) {
          if (old.checksum == pack.manifest.checksum) return;
          if (!bundledSection) {
            throw ContentValidationException([
              'Content changed without a version increase',
            ]);
          }
        }
      }
      // A first-time bundled section adds separate IDs. Replacements still
      // verify saved sessions before changing any of their questions.
      if ((!bundledSection || existing.isNotEmpty) &&
          (!(preserveCompatibleOnlineSession || bundledSection) ||
              !await _onlineLibraryPreservesActiveSession(pack))) {
        await _ensureNoActiveSession();
      }
      await _deleteQuestionIndexes(pack.manifest.id);
      await database.customStatement(
        'DELETE FROM questions WHERE package_id=?',
        [pack.manifest.id],
      );
      await database.customStatement(
        'INSERT INTO packages(id,version,json,downloaded_at) VALUES(?,?,?,?) '
        'ON CONFLICT(id) DO UPDATE SET version=excluded.version,json=excluded.json,downloaded_at=excluded.downloaded_at',
        [
          pack.manifest.id,
          pack.manifest.version,
          jsonEncode(pack.manifest.toJson()),
          _clock().toUtc().toIso8601String(),
        ],
      );
      // Small batches keep both native isolate messages and browser worker
      // messages bounded even when importing thousands of questions.
      for (var start = 0; start < pack.questions.length; start += 100) {
        final chunk = pack.questions.skip(start).take(100);
        await database.batch((batch) {
          for (final q in chunk) {
            final text = [
              q.prompt,
              q.furigana,
              q.passage,
              ...q.translations.values,
              ...q.tags,
              ...q.options.map((o) => o.text),
            ].join(' ').toLowerCase();
            batch.customStatement(
              'INSERT INTO questions(id,package_id,exam,level,category,field_id,type,fingerprint,json) '
              'VALUES(?,?,?,?,?,?,?,?,?)',
              [
                q.id,
                pack.manifest.id,
                q.exam,
                q.level,
                q.category,
                q.fieldId,
                q.type,
                // Distinct listening recordings can share an option set.
                bundledSection ? 'bundled:${q.id}' : questionFingerprint(q),
                jsonEncode(q.toJson()),
              ],
            );
            batch.customStatement(
              'INSERT INTO question_search(question_id,text) VALUES(?,?)',
              [q.id, text],
            );
            for (final token in _shortTerms(text)) {
              batch.customStatement(
                'INSERT OR IGNORE INTO short_search(term,question_id) VALUES(?,?)',
                [token, q.id],
              );
            }
          }
        });
      }
    });
  }

  /// Called only within the online import transaction (and rechecked by the
  /// writer). Question identity alone is insufficient: answers, option order,
  /// media, version and every other serialized field must all remain identical.
  Future<bool> _onlineLibraryPreservesActiveSession(ValidatedPack pack) async {
    final rows = await _select(
      "SELECT json FROM local_state WHERE id='session' OR id GLOB 'paused-session:*'",
    );
    final replacements = {for (final q in pack.questions) q.id: q};
    for (final row in rows) {
      dynamic session;
      try {
        session = jsonDecode(row.read<String>('json'));
      } on FormatException {
        return false;
      }
      if (session is! Map || session['questionIds'] is! List) return false;
      final ids = session['questionIds'] as List;
      if (ids.isEmpty ||
          ids.length > onlineLibraryMaximumQuestions ||
          ids.any((id) => id is! String || id.isEmpty) ||
          ids.toSet().length != ids.length) {
        return false;
      }
      for (final id in ids) {
        final existing = await _select(
          'SELECT json,package_id FROM questions WHERE id=?',
          [id as String],
        );
        if (existing.isEmpty) return false;
        // A level served by another package, such as the separate JPT cache,
        // is untouched by this import and must not block a compatible update.
        if (existing.single.read<String>('package_id') != pack.manifest.id) {
          continue;
        }
        final replacement = replacements[id];
        if (replacement == null) return false;
        try {
          final original = StudyQuestion.fromJson(
            jsonDecode(existing.single.read<String>('json'))
                as Map<String, dynamic>,
          );
          if (jsonEncode(original.toJson()) !=
              jsonEncode(replacement.toJson())) {
            return false;
          }
        } on FormatException {
          return false;
        } on TypeError {
          return false;
        }
      }
    }
    return true;
  }

  Future<void> deletePack(String id) async {
    await initialize();
    await database.transaction(() async {
      await _ensureNoActiveSession();
      await _deleteQuestionIndexes(id);
      await database.customStatement('DELETE FROM packages WHERE id=?', [id]);
      if (id.startsWith('bundled-')) {
        await database.customStatement('DELETE FROM content_state WHERE id=?', [
          id,
        ]);
      }
    });
  }

  Future<void> _deleteQuestionIndexes(String id) async {
    await database.customStatement(
      'DELETE FROM question_search WHERE question_id IN (SELECT id FROM questions WHERE package_id=?)',
      [id],
    );
    await database.customStatement(
      'DELETE FROM short_search WHERE question_id IN (SELECT id FROM questions WHERE package_id=?)',
      [id],
    );
  }

  Future<void> _ensureNoActiveSession() async {
    final active = await _select(
      "SELECT id FROM local_state WHERE id='session' OR id GLOB 'paused-session:*' LIMIT 1",
    );
    if (active.isNotEmpty) {
      throw StateError(
        'Finish your saved study session before changing downloaded content.',
      );
    }
  }

  Future<void> saveSession(Map<String, dynamic> json) async {
    await initialize();
    await database.customStatement(
      'INSERT INTO local_state(id,json) VALUES(?,?) '
      'ON CONFLICT(id) DO UPDATE SET json=excluded.json',
      ['session', jsonEncode(json)],
    );
  }

  Future<Map<String, dynamic>?> loadSession() async {
    await initialize();
    final rows = await _select('SELECT json FROM local_state WHERE id=?', [
      'session',
    ]);
    return rows.isEmpty
        ? null
        : jsonDecode(rows.first.read<String>('json')) as Map<String, dynamic>;
  }

  Future<void> clearSession() async {
    await initialize();
    await database.customStatement('DELETE FROM local_state WHERE id=?', [
      'session',
    ]);
  }

  /// Track identity deliberately excludes mode/category: choosing a different
  /// practice mode within one track still offers the learner their saved quiz.
  /// JSON encoding keeps field IDs containing punctuation unambiguous.
  static String sessionTrackKey({
    required String exam,
    String level = '',
    String fieldId = '',
    String selectionKey = '',
  }) {
    final normalizedExam = exam.trim().toLowerCase();
    return jsonEncode([
      normalizedExam,
      {'jlpt', 'jpt'}.contains(normalizedExam)
          ? level.trim().toUpperCase()
          : '',
      normalizedExam == 'ssw' ? fieldId.trim() : '',
      if (selectionKey.isNotEmpty) selectionKey,
    ]);
  }

  Future<String> _trackKeyForSession(Map<String, dynamic> session) async {
    final exam = (session['exam'] ?? '').toString().trim().toLowerCase();
    var level = (session['level'] ?? '').toString();
    var fieldId = (session['fieldId'] ?? '').toString();
    // Older sessions did not store their SSW industry. The first question is
    // authoritative, so an old saved quiz can still be resumed by its industry.
    if ((exam == 'ssw' && fieldId.isEmpty) ||
        (exam == 'jlpt' && level.isEmpty)) {
      final ids = session['questionIds'];
      if (ids is List && ids.isNotEmpty && ids.first is String) {
        final rows = await _select(
          'SELECT level,field_id FROM questions WHERE id=?',
          [ids.first as String],
        );
        if (rows.isNotEmpty) {
          if (level.isEmpty) level = rows.single.read<String>('level');
          if (fieldId.isEmpty) fieldId = rows.single.read<String>('field_id');
        }
      }
    }
    return sessionTrackKey(
      exam: exam,
      level: level,
      fieldId: fieldId,
      selectionKey: (session['selectionKey'] ?? '').toString(),
    );
  }

  String _pausedSessionId(String trackKey) =>
      'paused-session:${base64Url.encode(utf8.encode(trackKey))}';

  Future<Map<String, dynamic>?> _loadPausedSession(String trackKey) async {
    final rows = await _select('SELECT json FROM local_state WHERE id=?', [
      _pausedSessionId(trackKey),
    ]);
    return rows.isEmpty
        ? null
        : Map<String, dynamic>.from(
            jsonDecode(rows.single.read<String>('json')) as Map,
          );
  }

  Future<void> _parkSession(Map<String, dynamic> session) async {
    await database.customStatement(
      'INSERT INTO local_state(id,json) VALUES(?,?) '
      'ON CONFLICT(id) DO UPDATE SET json=excluded.json',
      [
        _pausedSessionId(await _trackKeyForSession(session)),
        jsonEncode(session),
      ],
    );
  }

  /// Reads the selected track without activating it or changing any answers.
  Future<Map<String, dynamic>?> loadSessionForTrack({
    required String exam,
    String level = '',
    String fieldId = '',
    String selectionKey = '',
  }) async {
    await initialize();
    final target = sessionTrackKey(
      exam: exam,
      level: level,
      fieldId: fieldId,
      selectionKey: selectionKey,
    );
    final active = await loadSession();
    if (active != null && await _trackKeyForSession(active) == target) {
      return active;
    }
    return _loadPausedSession(target);
  }

  /// Moves between tracks in one transaction. If creating the next session
  /// fails, the previous active quiz and every paused quiz remain unchanged.
  Future<Map<String, dynamic>> activateStudySession(
    Map<String, dynamic> newSession, {
    bool resumeSaved = true,
  }) async {
    await initialize();
    if (newSession['id'] is! String || (newSession['id'] as String).isEmpty) {
      throw ArgumentError('A study session must have a stable non-empty ID');
    }
    return database.transaction(() async {
      final target = await _trackKeyForSession(newSession);
      final active = await loadSession();
      if (resumeSaved &&
          active != null &&
          await _trackKeyForSession(active) == target) {
        return active;
      }
      final next = resumeSaved
          ? await _loadPausedSession(target) ?? newSession
          : newSession;
      if (active != null) await _parkSession(active);
      // Use the established write path, including repository subclasses that
      // surface full-storage failures. The surrounding transaction rolls back.
      await saveSession(next);
      await database.customStatement('DELETE FROM local_state WHERE id=?', [
        _pausedSessionId(target),
      ]);
      return Map<String, dynamic>.from(jsonDecode(jsonEncode(next)) as Map);
    });
  }

  /// Used when opening a separate quiz flow (for example JPT) rather than
  /// replacing the legacy quiz route. Keeping the slot makes return safe.
  Future<bool> pauseActiveSession({String? expectedSessionId}) async {
    await initialize();
    return database.transaction(() async {
      final active = await loadSession();
      if (active == null ||
          (expectedSessionId != null && active['id'] != expectedSessionId)) {
        return false;
      }
      await _parkSession(active);
      await clearSession();
      return true;
    });
  }

  /// Queued autosaves from an old route must not overwrite the newly selected
  /// track. Matching the session ID and writing are one atomic operation.
  Future<bool> saveSessionIfActive(Map<String, dynamic> json) async {
    await initialize();
    return database.transaction(() async {
      final active = await loadSession();
      if (json['id'] is! String ||
          (json['id'] as String).isEmpty ||
          active == null ||
          active['id'] != json['id']) {
        return false;
      }
      await saveSession(json);
      return true;
    });
  }

  /// A late submission from a disposed quiz cannot clear another active track.
  Future<bool> clearSessionIfActive(String id) async {
    await initialize();
    return database.transaction(() async {
      final active = await loadSession();
      if (active == null || active['id'] != id) return false;
      await clearSession();
      return true;
    });
  }

  Future<List<Map<String, dynamic>>> pendingSync() async {
    await initialize();
    final rows = await _select(
      'SELECT * FROM sync_outbox ORDER BY updated_at,id LIMIT 100',
    );
    return rows
        .map(
          (r) => <String, dynamic>{
            'id': r.read<String>('id'),
            'kind': r.read<String>('kind'),
            'entityId': r.read<String>('entity_id'),
            'payload': jsonDecode(r.read<String>('json')),
            'updatedAt': r.read<String>('updated_at'),
          },
        )
        .toList();
  }

  Future<void> acknowledgeSync(List<String> ids) async {
    await initialize();
    await database.batch((b) {
      for (final id in ids) {
        b.customStatement('DELETE FROM sync_outbox WHERE id=?', [id]);
      }
    });
  }

  Future<void> _queue(
    String kind,
    String entityId,
    Map<String, dynamic> payload,
  ) => database.customStatement(
    'INSERT INTO sync_outbox(id,kind,entity_id,json,updated_at) VALUES(?,?,?,?,?)',
    [
      _id(),
      kind,
      entityId,
      jsonEncode(payload),
      _clock().toUtc().toIso8601String(),
    ],
  );

  Future<void> mergeCloudData(
    String kind,
    String id,
    Map<String, dynamic> payload,
  ) async {
    await initialize();
    await database.transaction(() async {
      if (kind == 'progress') {
        final existed = (await _select('SELECT 1 FROM attempts WHERE id=?', [
          id,
        ])).isNotEmpty;
        if (existed) return;
        await _insertAttempt(id, payload);
        final studiedAt = DateTime.parse(payload['studiedAt'].toString());
        final reviews = await _select(
          'SELECT updated_at FROM reviews WHERE question_id=?',
          [payload['questionId'].toString()],
        );
        if (reviews.isEmpty ||
            DateTime.parse(reviews.first.read<String>('updated_at'))
                .isBefore(studiedAt)) {
          await _grade(
            payload['questionId'].toString(),
            payload['correct'] == true ? 4 : 1,
            payload['correct'] == true,
            studiedAt,
          );
        }
      } else if (kind == 'bookmarks' || kind == 'notes') {
        await _mergeItem(kind, id, payload);
      } else if (kind == 'exam_history') {
        final entry = HistoryEntry.fromJson({...payload, 'id': id});
        _validateHistory(entry);
        await database.customStatement(
          'INSERT OR IGNORE INTO exam_history(id,started_at,json) VALUES(?,?,?)',
          [
            id,
            entry.startedAt.toUtc().toIso8601String(),
            jsonEncode(entry.toJson()),
          ],
        );
      } else {
        throw ArgumentError.value(kind, 'kind', 'Unsupported sync collection');
      }
    });
  }

  Future<void> _insertAttempt(String id, Map<String, dynamic> p) async {
    final studiedAt = DateTime.parse(p['studiedAt'].toString())
        .toUtc()
        .toIso8601String();
    if (p['correct'] is! bool ||
        p['answer'] is! List ||
        p['seconds'] is! num ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(p['day'].toString())) {
      throw const FormatException('Invalid study attempt');
    }
    await database.customStatement(
      'INSERT OR IGNORE INTO attempts(id,question_id,exam,level,category,answer,correct,seconds,studied_at,day) '
      'VALUES(?,?,?,?,?,?,?,?,?,?)',
      [
        id,
        p['questionId'].toString(),
        p['exam'].toString(),
        (p['level'] ?? '').toString(),
        p['category'].toString(),
        jsonEncode(p['answer']),
        p['correct'] == true ? 1 : 0,
        (p['seconds'] as num).toInt().clamp(0, 7200),
        studiedAt,
        p['day'].toString(),
      ],
    );
  }

  Future<void> _mergeItem(
    String kind,
    String id,
    Map<String, dynamic> p,
  ) async {
    final updatedAt = DateTime.parse(p['updatedAt'].toString())
        .toUtc()
        .toIso8601String();
    final existing = await _select('SELECT updated_at FROM $kind WHERE id=?', [
      id,
    ]);
    if (existing.isNotEmpty &&
        existing.first.read<String>('updated_at').compareTo(updatedAt) > 0) {
      return;
    }
    final column = kind == 'notes' ? 'text' : 'folder',
        value = (p[column] ?? '').toString();
    if (value.length > 20000) {
      throw const FormatException('Sync item is too large');
    }
    await database.customStatement(
      'INSERT INTO $kind(id,$column,deleted,updated_at) VALUES(?,?,?,?) '
      'ON CONFLICT(id) DO UPDATE SET $column=excluded.$column,deleted=excluded.deleted,updated_at=excluded.updated_at',
      [id, value, p['deleted'] == true ? 1 : 0, updatedAt],
    );
  }

  Future<void> clearUserData() async {
    await initialize();
    await database.transaction(() async {
      for (final table in [
        'attempts',
        'reviews',
        'bookmarks',
        'notes',
        'exam_history',
        'local_state',
        'sync_outbox',
      ]) {
        await database.customStatement('DELETE FROM $table');
      }
    });
  }

  Future<void> close() => database.close();
  Future<List<QueryRow>> _select(String sql, [List<Object> args = const []]) =>
      database
          .customSelect(
            sql,
            variables: args
                .map(
                  (v) => v is int
                      ? Variable.withInt(v)
                      : v is double
                      ? Variable.withReal(v)
                      : Variable.withString(v.toString()),
                )
                .toList(),
          )
          .get();
  String _id() =>
      '${_clock().toUtc().microsecondsSinceEpoch.toRadixString(36)}-${List.generate(12, (_) => _random.nextInt(36).toRadixString(36)).join()}';
  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static Set<String> _shortTerms(String text) {
    final runes = text.runes.toList(), result = <String>{};
    for (var i = 0; i < runes.length; i++) {
      if (runes[i] <= 32) continue;
      result.add(String.fromCharCode(runes[i]));
      if (i + 1 < runes.length && runes[i + 1] > 32) {
        result.add(String.fromCharCodes([runes[i], runes[i + 1]]));
      }
    }
    return result;
  }

  static void _validateHistory(HistoryEntry e) {
    if (e.id.isEmpty ||
        e.total < 0 ||
        e.correct < 0 ||
        e.skipped < 0 ||
        e.correct + e.skipped > e.total ||
        e.durationSeconds < 0) {
      throw ArgumentError('Invalid exam history counts');
    }
  }
}
