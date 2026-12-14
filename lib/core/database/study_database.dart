import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

/// SQLite is hosted on a background isolate on mobile and a worker on web.
/// Explicit SQL keeps the schema and indexes reviewable without code generation.
class StudyDatabase extends GeneratedDatabase {
  StudyDatabase()
    : super(
        driftDatabase(
          name: 'michi_study',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.dart.js'),
            onResult: (result) {
              if (result.chosenImplementation ==
                  WasmStorageImplementation.inMemory) {
                throw StateError(
                  'Persistent study storage is unavailable in this browser. '
                  'Please use a browser with storage enabled.',
                );
              }
            },
          ),
        ),
      );
  StudyDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 2;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      for (final sql in _schema) {
        await customStatement(sql);
      }
    },
    onUpgrade: (_, from, to) async {
      if (from < 2) {
        await customStatement(
          'CREATE TABLE IF NOT EXISTS media_cache ('
          'path TEXT PRIMARY KEY, bytes BLOB NOT NULL,size INTEGER NOT NULL,accessed_at TEXT NOT NULL)',
        );
        await customStatement(
          'CREATE INDEX IF NOT EXISTS media_cache_lru ON media_cache(accessed_at,path)',
        );
      }
    },
    beforeOpen: (_) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA busy_timeout = 5000');
    },
  );

  static const _schema = <String>[
    '''CREATE TABLE packages (
      id TEXT PRIMARY KEY, version INTEGER NOT NULL, json TEXT NOT NULL,
      downloaded_at TEXT NOT NULL)''',
    '''CREATE TABLE questions (
      id TEXT PRIMARY KEY, package_id TEXT NOT NULL REFERENCES packages(id)
      ON DELETE CASCADE, exam TEXT NOT NULL, level TEXT NOT NULL,
      category TEXT NOT NULL COLLATE NOCASE, field_id TEXT NOT NULL, type TEXT NOT NULL,
      fingerprint TEXT NOT NULL, json TEXT NOT NULL)''',
    'CREATE INDEX question_filter ON questions(exam, level, category, id)',
    'CREATE INDEX question_field ON questions(field_id, category, id)',
    'CREATE INDEX question_package ON questions(package_id)',
    'CREATE UNIQUE INDEX question_fingerprint ON questions(fingerprint)',
    '''CREATE VIRTUAL TABLE question_search USING fts5(
      question_id UNINDEXED, text, tokenize='trigram')''',
    '''CREATE TABLE short_search (term TEXT NOT NULL, question_id TEXT NOT NULL,
      PRIMARY KEY(term, question_id)) WITHOUT ROWID''',
    'CREATE INDEX short_search_question ON short_search(question_id)',
    '''CREATE TABLE attempts (
      id TEXT PRIMARY KEY, question_id TEXT NOT NULL, exam TEXT NOT NULL,
      level TEXT NOT NULL, category TEXT NOT NULL, answer TEXT NOT NULL,
      correct INTEGER NOT NULL CHECK(correct IN (0,1)), seconds INTEGER NOT NULL,
      studied_at TEXT NOT NULL, day TEXT NOT NULL)''',
    'CREATE INDEX attempts_question ON attempts(question_id, studied_at DESC)',
    'CREATE INDEX attempts_day ON attempts(day, question_id)',
    'CREATE INDEX attempts_category ON attempts(category, correct)',
    '''CREATE TABLE reviews (
      question_id TEXT PRIMARY KEY, repetitions INTEGER NOT NULL DEFAULT 0,
      interval_days INTEGER NOT NULL DEFAULT 0, ease REAL NOT NULL DEFAULT 2.5,
      due_at TEXT NOT NULL, last_correct INTEGER NOT NULL DEFAULT 0,
      updated_at TEXT NOT NULL)''',
    'CREATE INDEX reviews_due ON reviews(due_at, question_id)',
    'CREATE INDEX reviews_mistakes ON reviews(last_correct, question_id)',
    '''CREATE TABLE bookmarks (id TEXT PRIMARY KEY, folder TEXT NOT NULL,
      deleted INTEGER NOT NULL DEFAULT 0, updated_at TEXT NOT NULL)''',
    '''CREATE TABLE notes (id TEXT PRIMARY KEY, text TEXT NOT NULL,
      deleted INTEGER NOT NULL DEFAULT 0, updated_at TEXT NOT NULL)''',
    '''CREATE TABLE exam_history (id TEXT PRIMARY KEY, started_at TEXT NOT NULL,
      json TEXT NOT NULL)''',
    'CREATE INDEX history_date ON exam_history(started_at DESC)',
    '''CREATE TABLE local_state (id TEXT PRIMARY KEY, json TEXT NOT NULL)''',
    '''CREATE TABLE content_state (id TEXT PRIMARY KEY, version INTEGER NOT NULL)''',
    '''CREATE TABLE media_cache (path TEXT PRIMARY KEY, bytes BLOB NOT NULL,
      size INTEGER NOT NULL, accessed_at TEXT NOT NULL)''',
    'CREATE INDEX media_cache_lru ON media_cache(accessed_at, path)',
    '''CREATE TABLE sync_outbox (id TEXT PRIMARY KEY, kind TEXT NOT NULL,
      entity_id TEXT NOT NULL, json TEXT NOT NULL, updated_at TEXT NOT NULL)''',
    'CREATE INDEX sync_pending ON sync_outbox(updated_at, id)',
  ];
}
