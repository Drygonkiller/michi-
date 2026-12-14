import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../features/content/content_validator.dart';
import '../models.dart';

const onlineLibraryMaximumPages = 80;
const onlineLibraryMaximumPageBytes = 384 * 1024;
const onlineLibraryMaximumQuestions = 5000;

class OnlineLibraryReceipt {
  const OnlineLibraryReceipt({
    required this.revision,
    required this.questionCount,
    required this.catalog,
    this.updated = false,
    this.updateDeferred = false,
  });
  final int revision, questionCount;
  final Map<String, dynamic> catalog;
  final bool updated, updateDeferred;
}

class OnlineLibraryManifest {
  const OnlineLibraryManifest({
    required this.revision,
    required this.questionCount,
    required this.pageIds,
    required this.checksums,
    required this.contentChecksum,
  });
  final int revision, questionCount;
  final List<String> pageIds;
  final Map<String, String> checksums;
  final String contentChecksum;

  factory OnlineLibraryManifest.fromJson(Map<String, dynamic> json) {
    Never reject(String reason) =>
        throw ContentValidationException(['Online library: $reason']);
    if (json['isPublished'] != true ||
        json['schemaVersion'] != 1 ||
        json['reviewStatus'] != 'starter-reviewed' ||
        json['academicReviewRequired'] != true) {
      reject('unavailable publication/schema/review state');
    }
    final revision = json['revision'], count = json['questionCount'];
    if (revision is! int ||
        revision < 2 ||
        count is! int ||
        count < 1 ||
        count > onlineLibraryMaximumQuestions) {
      reject('invalid revision or question count');
    }
    final rawIds = json['pageIds'], rawChecksums = json['checksums'];
    if (rawIds is! List ||
        rawIds.isEmpty ||
        rawIds.length > onlineLibraryMaximumPages ||
        rawChecksums is! Map) {
      reject('invalid page list');
    }
    final ids = <String>[];
    final checksums = <String, String>{};
    for (final id in rawIds) {
      if (id is! String ||
          !RegExp('^r$revision-[a-z0-9-]{1,40}\$').hasMatch(id) ||
          ids.contains(id)) {
        reject('invalid or duplicate page ID');
      }
      final checksum = rawChecksums[id];
      if (checksum is! String || !_sha256.hasMatch(checksum)) {
        reject('invalid page checksum');
      }
      ids.add(id);
      checksums[id] = checksum;
    }
    if (rawChecksums.length != ids.length ||
        json['contentChecksum'] is! String ||
        !_sha256.hasMatch(json['contentChecksum'] as String)) {
      reject('invalid content checksum');
    }
    final combined = sha256
        .convert(utf8.encode(ids.map((id) => checksums[id]).join('\n')))
        .toString();
    if (combined != json['contentChecksum']) {
      reject('page set checksum mismatch');
    }
    return OnlineLibraryManifest(
      revision: revision,
      questionCount: count,
      pageIds: List.unmodifiable(ids),
      checksums: Map.unmodifiable(checksums),
      contentChecksum: combined,
    );
  }
}

final _sha256 = RegExp(r'^[a-f0-9]{64}$');

class ValidatedOnlineLibrary {
  const ValidatedOnlineLibrary({
    required this.manifest,
    required this.pack,
    required this.catalog,
  });
  final OnlineLibraryManifest manifest;
  final ValidatedPack pack;
  final Map<String, dynamic> catalog;
}

/// Validate every bounded server document before any content enters SQLite.
/// Original pilot review is explicit; drafts and restricted content still fail.
ValidatedOnlineLibrary validateOnlineLibrary(
  OnlineLibraryManifest manifest,
  Map<String, Map<String, dynamic>> pages,
) {
  final questions = <Map<String, dynamic>>[];
  Map<String, dynamic>? catalog;
  Never reject(String reason) =>
      throw ContentValidationException(['Online library: $reason']);
  if (pages.length != manifest.pageIds.length) reject('incomplete snapshot');
  var bytesTotal = 0;
  for (final id in manifest.pageIds) {
    final page = pages[id];
    if (page == null ||
        page['isPublished'] != true ||
        page['schemaVersion'] != 1 ||
        page['revision'] != manifest.revision ||
        page['payload'] is! String ||
        page['checksum'] != manifest.checksums[id]) {
      reject('invalid page $id');
    }
    final bytes = utf8.encode(page['payload'] as String);
    if (bytes.isEmpty ||
        bytes.length > onlineLibraryMaximumPageBytes ||
        sha256.convert(bytes).toString() != manifest.checksums[id]) {
      reject('page integrity mismatch $id');
    }
    bytesTotal += bytes.length;
    if (bytesTotal > 12 * 1024 * 1024) reject('snapshot is too large');
    final decoded = jsonDecode(page['payload'] as String);
    if (decoded is! Map) reject('page must contain an object');
    final payload = Map<String, dynamic>.from(decoded);
    if (payload.keys.length != 1) reject('invalid page payload');
    if (payload['questions'] is List) {
      final items = payload['questions'] as List;
      if (items.isEmpty ||
          items.length > 100 ||
          items.any((item) => item is! Map)) {
        reject('invalid question page');
      }
      questions.addAll(
        items.map((item) => Map<String, dynamic>.from(item as Map)),
      );
      if (questions.length > onlineLibraryMaximumQuestions) {
        reject('too many questions');
      }
    } else if (payload['catalog'] is Map && catalog == null) {
      catalog = Map<String, dynamic>.from(payload['catalog'] as Map);
    } else {
      reject('invalid or duplicate catalog page');
    }
  }
  if (questions.length != manifest.questionCount || catalog == null) {
    reject('question count or catalog missing');
  }
  validateOnlineCatalog(catalog, questions.map((q) => q['id']).toSet());
  final pack = validateContentPack(
    {'questions': questions},
    PackageManifest(
      id: 'michi-starter',
      title: 'Michi · Online practice collection',
      exam: 'all',
      level: 'all',
      category: 'Mixed',
      version: manifest.revision,
      filePath: 'firestore/online_library/current',
      fileSize: bytesTotal,
      checksum: manifest.contentChecksum,
      questionCount: manifest.questionCount,
    ),
    allowStarterReview: true,
  );
  // Pilot review only applies to wholly original authored exercises.
  if (pack.questions.any(
    (q) =>
        q.reviewStatus == 'starter-reviewed' && q.copyrightStatus != 'original',
  )) {
    reject('pilot questions must be original');
  }
  return ValidatedOnlineLibrary(
    manifest: manifest,
    pack: pack,
    catalog: catalog,
  );
}

void validateOnlineCatalog(
  Map<String, dynamic> catalog,
  Set<dynamic> questionIds,
) {
  Never reject(String reason) =>
      throw ContentValidationException(['Online catalog: $reason']);
  if (catalog['schemaVersion'] != 1 ||
      catalog['contentNotice'] is! String ||
      (catalog['contentNotice'] as String).trim().isEmpty) {
    reject('schema and pilot notice required');
  }
  for (final key in [
    'lessons',
    'vocabulary',
    'kanji',
    'sswFields',
    'sources',
    'examConfigs',
  ]) {
    final items = catalog[key];
    if (items is! List || items.length > 2000) reject('invalid $key list');
    final ids = <String>{};
    for (final raw in items) {
      if (raw is! Map ||
          raw['id'] is! String ||
          !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,159}$')
              .hasMatch(raw['id'] as String) ||
          !ids.add(raw['id'] as String)) {
        reject('invalid or duplicate $key ID');
      }
      if (['lessons', 'vocabulary', 'kanji'].contains(key)) {
        if (raw['copyrightStatus'] != 'original' ||
            raw['isPublished'] != true ||
            raw['reviewStatus'] != 'starter-reviewed') {
          reject('unreviewed or restricted $key');
        }
        if (key == 'lessons') {
          if (raw['title'] is! String ||
              raw['body'] is! String ||
              (raw['title'] as String).trim().isEmpty ||
              (raw['body'] as String).trim().isEmpty ||
              raw['questionIds'] is! List ||
              (raw['questionIds'] as List).any(
                (id) => !questionIds.contains(id),
              )) {
            reject('invalid lesson content');
          }
        } else if (raw['meaning'] is! String ||
            (raw['meaning'] as String).trim().isEmpty) {
          reject('missing $key meaning');
        }
      }
      if (key == 'sources') {
        final url = raw['url'] is String
            ? Uri.tryParse(raw['url'] as String)
            : null;
        if (url?.scheme != 'https' || url!.host.isEmpty) {
          reject('invalid source URL');
        }
      }
    }
  }
}
