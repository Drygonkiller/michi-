import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import '../../core/firebase/firebase_gateway.dart';
import '../../core/models.dart';
import '../../shared/localized_text.dart';
import '../content/content_validator.dart';

/// All client controls are additionally protected by Firestore / Storage rules
/// and trusted publication functions. Navigating to /admin grants no authority.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key, required this.gateway});
  final FirebaseGateway gateway;
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  bool _checking = true, _authorized = false, _busy = false;
  String? _error;
  int _section = 0;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _rows = [];
  DocumentSnapshot<Map<String, dynamic>>? _last;
  final List<DocumentSnapshot<Map<String, dynamic>>?> _pages = [null];
  int _page = 0;
  static const sections = [
    'Questions',
    'Content packages',
    'Exams',
    'SSW fields',
    'Official sources',
    'Exam schedules',
    'Announcements',
    'Question reports',
  ];
  static const collections = [
    'content_drafts',
    'content_manifests',
    'exam_configs',
    'ssw_fields',
    'official_sources',
    'exam_schedules',
    'announcements',
    'question_reports',
  ];
  final _email = TextEditingController(), _password = TextEditingController();
  Uint8List? _package;
  Map<String, dynamic>? _packageJson;
  String? _packageName;
  double? _uploadProgress;
  final _packId = TextEditingController(text: 'jlpt-n5-original'),
      _packTitle = TextEditingController(text: 'JLPT N5 original practice'),
      _packVersion = TextEditingController(text: '1');

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    for (final controller in [
      _email,
      _password,
      _packId,
      _packTitle,
      _packVersion,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final approved =
          widget.gateway.configured && await widget.gateway.isAdmin();
      if (!mounted) return;
      setState(() {
        _authorized = approved;
        _checking = false;
      });
      if (approved) await _load(reset: true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _authorized = false;
          _checking = false;
          _error = 'Administrator authorization could not be verified. Check your connection and sign in again.';
        });
      }
    }
  }

  Future<void> _run(Future<void> Function() action, {String? success}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted && success != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(success)));
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message ?? 'The server rejected this operation.';
        });
      }
    } on ContentValidationException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
        });
      }
    } on FormatException {
      if (mounted) {
        setState(() {
          _error = 'Invalid JSON. Check commas, quotes and field types.';
        });
      }
    } on StateError catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message.toString();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'The operation could not be completed. Check administrator approval, App Check and your connection.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _pages.clear();
      _pages.add(null);
      _page = 0;
    }
    Query<Map<String, dynamic>> query = widget.gateway.firestore
        .collection(collections[_section])
        .orderBy(FieldPath.documentId)
        .limit(50);
    final cursor = _pages[_page];
    if (cursor != null) query = query.startAfterDocument(cursor);
    final snapshot = await query.get(const GetOptions(source: Source.server));
    if (mounted) {
      setState(() {
        _rows = snapshot.docs;
        _last = _rows.isEmpty ? null : _rows.last;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const LocalizedText('Michi · Administration'),
        actions: [
          if (_authorized)
            IconButton(
              tooltip: 'Reload records',
              onPressed: _busy ? null : () => _run(() => _load()),
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: _checking
          ? const Center(child: CircularProgressIndicator())
          : !_authorized
          ? _accessScreen()
          : Column(
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  MaterialBanner(
                    content: Text(_error!),
                    actions: [
                      TextButton(
                        onPressed: () => setState(() => _error = null),
                        child: const LocalizedText('Dismiss'),
                      ),
                    ],
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.verified_user_outlined),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Owner-approved account · ${widget.gateway.user?.email ?? ''}',
                          maxLines: 2,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 54,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: sections.length,
                    separatorBuilder: (_, index) => const SizedBox(width: 8),
                    itemBuilder: (_, index) => ChoiceChip(
                      label: Text(sections[index]),
                      selected: _section == index,
                      onSelected: _busy
                          ? null
                          : (selected) {
                              if (!selected) return;
                              setState(() {
                                _section = index;
                                _error = null;
                              });
                              _run(() => _load(reset: true));
                            },
                    ),
                  ),
                ),
                Expanded(child: _section == 1 ? _packageManager() : _records()),
              ],
            ),
    );
  }

  Widget _accessScreen() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.admin_panel_settings_outlined, size: 64),
            const SizedBox(height: 20),
            Text(
              widget.gateway.user == null
                  ? 'Administrator sign in'
                  : 'Access Denied',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              !widget.gateway.configured
                  ? 'The Firebase project is not configured. Follow FIREBASE_SETUP.md to connect the backend.'
                  : widget.gateway.user != null
                  ? 'Only accounts approved by the owner can access this dashboard. Administrator approval is verified by the server.'
                  : 'Sign in using your owner-approved Firebase account.',
              textAlign: TextAlign.center,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (widget.gateway.configured && widget.gateway.user == null) ...[
              const SizedBox(height: 24),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                        await widget.gateway.signIn(
                          _email.text,
                          _password.text,
                        );
                        _password.clear();
                        await _check();
                      }),
                child: Text(_busy ? 'Signing in…' : 'Sign in'),
              ),
            ],
            if (widget.gateway.configured && widget.gateway.user != null) ...[
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                        await widget.gateway.signOut();
                        await _check();
                      }),
                child: const LocalizedText('Sign out'),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _records() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (_section != 7)
              FilledButton.icon(
                onPressed: _busy ? null : () => _edit(),
                icon: const Icon(Icons.add),
                label: Text(
                  _section == 0
                      ? 'Create original question'
                      : 'Add ${sections[_section].toLowerCase()}',
                ),
              ),
            if (_section == 0)
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(
                        _importDrafts,
                        success: 'Questions imported as drafts.',
                      ),
                icon: const Icon(Icons.upload_file),
                label: const LocalizedText('Bulk import JSON'),
              ),
            if (_section == 0)
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(
                        _exportDrafts,
                        success: 'Question export saved.',
                      ),
                icon: const Icon(Icons.download),
                label: const LocalizedText('Export questions'),
              ),
            if (_section == 0)
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(
                        () => _exportDrafts(approvedOnly: true),
                        success: 'Approved question pack saved.',
                      ),
                icon: const Icon(Icons.task_alt),
                label: const LocalizedText('Export approved pack'),
              ),
          ],
        ),
      ),
      if (_section == 0)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: LocalizedText(
            'Review workflow: draft → validated → language_review → academic_review → approved → published package. Only original or licensed questions may be published.',
          ),
        ),
      Expanded(
        child: _rows.isEmpty
            ? const Center(
                child: LocalizedText('No records yet. Add a record to begin.'),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _rows.length,
                separatorBuilder: (_, index) => const SizedBox(height: 8),
                itemBuilder: (_, index) {
                  final doc = _rows[index], data = doc.data();
                  final title =
                      (data['title'] ??
                              data['name'] ??
                              data['prompt'] ??
                              data['questionId'] ??
                              doc.id)
                          .toString();
                  final state =
                      (data['status'] ??
                              data['reviewStatus'] ??
                              (data['isPublished'] == true
                                  ? 'Published'
                                  : 'Draft'))
                          .toString();
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  title,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Chip(label: Text(state)),
                            ],
                          ),
                          Text(
                            doc.id,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _busy ? null : () => _edit(doc: doc),
                                icon: const Icon(Icons.edit_outlined),
                                label: const LocalizedText('Edit'),
                              ),
                              if (_section == 0)
                                OutlinedButton(
                                  onPressed: _busy ? null : () => _review(doc),
                                  child: const LocalizedText('Review state'),
                                ),
                              if (_section == 6 && data['isPublished'] == true)
                                OutlinedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _sendNotification(doc),
                                  icon: const Icon(
                                    Icons.notifications_outlined,
                                  ),
                                  label: const LocalizedText(
                                    'Send notification',
                                  ),
                                ),
                              if (_section != 7)
                                TextButton(
                                  onPressed: _busy ? null : () => _delete(doc),
                                  child: const LocalizedText('Delete'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Previous page',
              onPressed: _busy || _page == 0
                  ? null
                  : () => _run(() async {
                      _page--;
                      await _load();
                    }),
              icon: const Icon(Icons.chevron_left),
            ),
            Text('Page ${_page + 1} · up to 50 records'),
            IconButton(
              tooltip: 'Next page',
              onPressed: _busy || _rows.length < 50
                  ? null
                  : () => _run(() async {
                      if (_pages.length == _page + 1) _pages.add(_last);
                      _page++;
                      await _load();
                    }),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    ],
  );

  Future<void> _edit({QueryDocumentSnapshot<Map<String, dynamic>>? doc}) async {
    final raw = doc == null ? _template(_section) : _jsonSafe(doc.data());
    raw.remove('updatedAt');
    raw.remove('createdAt');
    final id = TextEditingController(text: doc?.id ?? ''),
        editor = TextEditingController(
          text: const JsonEncoder.withIndent('  ').convert(raw),
        );
    String? dialogError;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            doc == null
                ? 'Create ${sections[_section].toLowerCase()}'
                : 'Edit ${doc.id}',
          ),
          content: SizedBox(
            width: 760,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (doc == null)
                    TextField(
                      controller: id,
                      decoration: const InputDecoration(
                        labelText:
                            'Stable ID (letters, digits, hyphens, underscores)',
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    _section == 7
                        ? 'Change status to Open, Investigating, Fixed or Rejected. Add resolution text.'
                        : 'Edit the structured fields below. Use isPublished true to make verified metadata visible to learners. Questions are published through Content packages.',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: editor,
                    minLines: 12,
                    maxLines: 24,
                    keyboardType: TextInputType.multiline,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Record JSON',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (dialogError != null)
                    Text(
                      dialogError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const LocalizedText('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                try {
                  final value = jsonDecode(editor.text);
                  if (value is! Map) throw const FormatException();
                  if (doc == null &&
                      !RegExp(r'^[a-zA-Z0-9_-]{1,160}$').hasMatch(id.text)) {
                    setDialogState(
                      () => dialogError = 'Enter a valid stable ID.',
                    );
                    return;
                  }
                  Navigator.pop(context, true);
                } catch (_) {
                  setDialogState(
                    () => dialogError = 'Enter a valid JSON object.',
                  );
                }
              },
              child: const LocalizedText('Save'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true && mounted) {
      final data = Map<String, dynamic>.from(jsonDecode(editor.text) as Map);
      await _run(() async {
        if (_section == 0) {
          if (data['copyrightStatus'] == 'restricted') {
            throw StateError('Restricted content cannot be added.');
          }
          data['id'] = doc?.id ?? id.text;
          data['isPublished'] = false;
          if ([
            'validated',
            'language_review',
            'academic_review',
            'approved',
          ].contains(data['reviewStatus'])) {
            validateContentPack(
              {
                'questions': [
                  {...data, 'isPublished': true, 'reviewStatus': 'approved'},
                ],
              },
              const PackageManifest(
                id: 'validation',
                title: 'Draft validation',
                exam: 'mixed',
                version: 1,
                filePath: '',
                fileSize: 0,
                checksum: '',
                questionCount: 1,
              ),
            );
          }
        }
        if (_section == 7) {
          if (![
            'Open',
            'Investigating',
            'Fixed',
            'Rejected',
          ].contains(data['status'])) {
            throw StateError('Select a supported report status.');
          }
          await doc!.reference.update({
            'status': data['status'],
            'resolution': data['resolution']?.toString() ?? '',
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          data['updatedAt'] = FieldValue.serverTimestamp();
          final ref = widget.gateway.firestore
              .collection(collections[_section])
              .doc(doc?.id ?? id.text);
          if (doc == null && (await ref.get()).exists) {
            throw StateError(
              'This ID already exists. Edit the existing record.',
            );
          }
          await ref.set(data);
        }
        await _load();
      }, success: 'Record saved.');
    }
    id.dispose();
    editor.dispose();
  }

  Future<void> _delete(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${doc.id}?'),
        content: const LocalizedText(
          'This removes the administrative record. Published question packages retain their own content until unpublished.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const LocalizedText('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const LocalizedText('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _run(() async {
        await doc.reference.delete();
        await _load();
      }, success: 'Record deleted.');
    }
  }

  Future<void> _review(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const LocalizedText('Academic review state'),
        children:
            [
                  'draft',
                  'validated',
                  'language_review',
                  'academic_review',
                  'approved',
                  'archived',
                ]
                .map(
                  (state) => SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, state),
                    child: Text(state.replaceAll('_', ' ')),
                  ),
                )
                .toList(),
      ),
    );
    if (selected != null && mounted) {
      await _run(() async {
        if ([
          'validated',
          'language_review',
          'academic_review',
          'approved',
        ].contains(selected)) {
          validateContentPack(
            {
              'questions': [
                {
                  ..._jsonSafe(doc.data()),
                  'id': doc.id,
                  'reviewStatus': 'approved',
                  'isPublished': true,
                },
              ],
            },
            const PackageManifest(
              id: 'validation',
              title: 'Draft validation',
              exam: 'mixed',
              version: 1,
              filePath: '',
              fileSize: 0,
              checksum: '',
              questionCount: 1,
            ),
          );
        }
        await doc.reference.update({
          'reviewStatus': selected,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        await _load();
      }, success: 'Review state updated.');
    }
  }

  Widget _packageManager() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      LocalizedText(
        'Publish reviewed content',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 8),
      const LocalizedText(
        'Upload original or licensed JSON/gzip. The trusted server decompresses, validates every question, verifies copyright metadata and computes SHA-256 before creating a public manifest. A new release must increase the version.',
      ),
      const SizedBox(height: 20),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          SizedBox(
            width: 280,
            child: TextField(
              controller: _packId,
              decoration: const InputDecoration(labelText: 'Package ID'),
            ),
          ),
          SizedBox(
            width: 320,
            child: TextField(
              controller: _packTitle,
              decoration: const InputDecoration(labelText: 'Package title'),
            ),
          ),
          SizedBox(
            width: 100,
            child: TextField(
              controller: _packVersion,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Version'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _run(_choosePackage),
            icon: const Icon(Icons.upload_file),
            label: const LocalizedText('Choose JSON or gzip'),
          ),
          FilledButton.icon(
            onPressed: _busy || _package == null
                ? null
                : () => _run(_publish, success: 'Validated package published.'),
            icon: const Icon(Icons.cloud_upload_outlined),
            label: const LocalizedText('Validate & publish'),
          ),
        ],
      ),
      if (_packageName != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(
            '$_packageName · ${((_package?.length ?? 0) / 1024).toStringAsFixed(1)} KB · ${_questions(_packageJson!).length} questions\nSHA-256 ${sha256.convert(_package!)}',
          ),
        ),
      if (_uploadProgress != null)
        LinearProgressIndicator(value: _uploadProgress),
      const SizedBox(height: 24),
      LocalizedText(
        'Published manifests',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 12),
      if (_rows.isEmpty)
        const LocalizedText('No published package manifests yet.'),
      ..._rows.map((doc) {
        final data = doc.data();
        return Card(
          child: ListTile(
            title: Text((data['title'] ?? doc.id).toString()),
            subtitle: Text(
              'v${data['version']} · ${data['questionCount']} questions · ${data['isPublished'] == true ? 'Published' : 'Unpublished'}',
            ),
            trailing: TextButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      await widget.gateway.functions
                          .httpsCallable('setPackagePublication')
                          .call({
                            'packageId': doc.id,
                            'isPublished': data['isPublished'] != true,
                          });
                      await _load();
                    }, success: 'Publication updated.'),
              child: Text(
                data['isPublished'] == true ? 'Unpublish' : 'Republish',
              ),
            ),
          ),
        );
      }),
    ],
  );
  Future<void> _choosePackage() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json', 'gz'],
    );
    if (file == null) return;
    final size = await file.length();
    if (size == null || size > 32 * 1024 * 1024) {
      throw StateError('Choose a readable package no larger than 32 MB.');
    }
    final raw = await file.readAsBytes();
    final jsonBytes = file.name.endsWith('.gz') ? _boundedGzip(raw) : raw;
    if (jsonBytes.length > 96 * 1024 * 1024) {
      throw StateError('Expanded package exceeds 96 MB.');
    }
    final decoded = jsonDecode(utf8.decode(jsonBytes));
    final object = decoded is List
        ? <String, dynamic>{'questions': decoded}
        : Map<String, dynamic>.from(decoded as Map);
    final questions = _questions(object);
    if (questions.isEmpty || questions.length > 20000) {
      throw StateError('Choose a package with 1–20,000 questions.');
    }
    final bytes = Uint8List.fromList(
      GZipEncoder().encode(utf8.encode(jsonEncode({'questions': questions}))),
    );
    final manifest = object['manifest'];
    if (manifest is Map) {
      _packId.text = (manifest['id'] ?? manifest['packageId'] ?? _packId.text)
          .toString();
      _packTitle.text = (manifest['title'] ?? _packTitle.text).toString();
      _packVersion.text = (manifest['version'] ?? 1).toString();
    }
    if (!mounted) return;
    setState(() {
      _package = bytes;
      _packageJson = object;
      _packageName = file.name;
    });
  }

  Future<void> _publish() async {
    if (!await widget.gateway.isAdmin()) {
      throw StateError('Administrator approval has expired. Sign in again.');
    }
    final questions = _questions(_packageJson!);
    final version = int.tryParse(_packVersion.text);
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,160}$').hasMatch(_packId.text) ||
        version == null ||
        version < 1) {
      throw StateError('Enter a valid package ID and positive version.');
    }
    final uid = widget.gateway.user!.uid;
    final path =
        'staging/$uid/${DateTime.now().microsecondsSinceEpoch}.json.gz';
    final task = FirebaseStorage.instance
        .ref(path)
        .putData(_package!, SettableMetadata(contentType: 'application/gzip'));
    final subscription = task.snapshotEvents.listen((snapshot) {
      if (mounted && snapshot.totalBytes > 0) {
        setState(
          () =>
              _uploadProgress = snapshot.bytesTransferred / snapshot.totalBytes,
        );
      }
    });
    try {
      await task;
      final first = questions.first;
      final exams = questions.map((question) => question['exam']).toSet();
      final levels = questions
          .map((question) => question['level'] ?? '')
          .toSet();
      final categories = questions
          .map((question) => question['category'] ?? '')
          .toSet();
      await widget.gateway.functions
          .httpsCallable(
            'publishPackage',
            options: HttpsCallableOptions(timeout: const Duration(minutes: 5)),
          )
          .call({
            'stagingPath': path,
            'manifest': {
              'id': _packId.text,
              'title': _packTitle.text,
              'version': version,
              'exam': exams.length == 1
                  ? (first['exam'] ?? first['examType'])
                  : 'mixed',
              'level': levels.length == 1 ? (first['level'] ?? '') : '',
              'category': categories.length == 1
                  ? (first['category'] ?? '')
                  : 'all',
              'checksum': sha256.convert(_package!).toString(),
              'questionCount': questions.length,
            },
          });
      await _load();
    } finally {
      await subscription.cancel();
      if (mounted) setState(() => _uploadProgress = null);
    }
  }

  Future<void> _importDrafts() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (file == null) return;
    final size = await file.length();
    if (size == null || size > 32 * 1024 * 1024) {
      throw StateError('Choose a JSON file no larger than 32 MB.');
    }
    final bytes = await file.readAsBytes();
    final decoded = jsonDecode(utf8.decode(bytes));
    final questions = _questions(
      decoded is List
          ? {'questions': decoded}
          : Map<String, dynamic>.from(decoded as Map),
    );
    if (questions.length > 5000) {
      throw StateError(
        'Import up to 5,000 review drafts at once. Publish larger question banks as packages.',
      );
    }
    final ids = <String>{};
    for (final q in questions) {
      final id = (q['id'] ?? q['questionId'] ?? '').toString();
      if (!RegExp(r'^[a-zA-Z0-9_-]{1,160}$').hasMatch(id) || !ids.add(id)) {
        throw StateError('Each question requires a unique stable ID.');
      }
      if (q['copyrightStatus'] == 'restricted') {
        throw StateError('Restricted content cannot be imported.');
      }
    }
    final allIds = ids.toList();
    for (var i = 0; i < allIds.length; i += 30) {
      final existing = await widget.gateway.firestore
          .collection('content_drafts')
          .where(
            FieldPath.documentId,
            whereIn: allIds.sublist(i, (i + 30).clamp(0, allIds.length)),
          )
          .get();
      if (existing.docs.isNotEmpty) {
        throw StateError(
          'Question ${existing.docs.first.id} already exists. Import blocked to protect review history.',
        );
      }
    }
    for (var start = 0; start < questions.length; start += 400) {
      final batch = widget.gateway.firestore.batch();
      for (final q in questions.skip(start).take(400)) {
        final id = (q['id'] ?? q['questionId']).toString();
        batch.set(widget.gateway.firestore.doc('content_drafts/$id'), {
          ...q,
          'id': id,
          'isPublished': false,
          'reviewStatus': 'draft',
          'copyrightStatus': q['copyrightStatus'] ?? 'original',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
    await _load(reset: true);
  }

  Future<void> _exportDrafts({bool approvedOnly = false}) async {
    final questions = <Map<String, dynamic>>[];
    DocumentSnapshot<Map<String, dynamic>>? last;
    while (true) {
      Query<Map<String, dynamic>> query = widget.gateway.firestore
          .collection('content_drafts')
          .orderBy(FieldPath.documentId)
          .limit(200);
      if (approvedOnly) {
        query = query.where('reviewStatus', isEqualTo: 'approved');
      }
      if (last != null) query = query.startAfterDocument(last);
      final docs = await query.get();
      questions.addAll(
        docs.docs.map(
          (doc) => {
            ..._jsonSafe(doc.data()),
            if (approvedOnly) 'isPublished': true,
          },
        ),
      );
      if (docs.docs.length < 200) break;
      last = docs.docs.last;
    }
    if (questions.isEmpty) {
      throw StateError(
        approvedOnly
            ? 'No academically approved questions are available.'
            : 'No question drafts are available.',
      );
    }
    await FilePicker.saveFile(
      dialogTitle: 'Export question drafts',
      fileName: approvedOnly
          ? 'michi-approved-pack.json'
          : 'michi-question-drafts.json',
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: Uint8List.fromList(
        utf8.encode(
          const JsonEncoder.withIndent('  ').convert({'questions': questions}),
        ),
      ),
    );
  }

  Future<void> _sendNotification(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final topic = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const LocalizedText('Send to learners who opted in'),
        children: ['content', 'exam', 'study']
            .map(
              (name) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, name),
                child: Text('$name notifications'),
              ),
            )
            .toList(),
      ),
    );
    if (topic != null && mounted) {
      await _run(() async {
        await widget.gateway.functions.httpsCallable('sendAnnouncement').call({
          'announcementId': doc.id,
          'topic': topic,
        });
      }, success: 'Announcement dispatched to consenting devices.');
    }
  }

  static List<Map<String, dynamic>> _questions(Map<String, dynamic> json) =>
      (json['questions'] as List? ?? [])
          .map((q) => Map<String, dynamic>.from(q as Map))
          .toList();
  static Map<String, dynamic> _jsonSafe(Map map) => map.map(
    (key, value) => MapEntry(
      key.toString(),
      value is Timestamp
          ? value.toDate().toUtc().toIso8601String()
          : value is Map
          ? _jsonSafe(value)
          : value,
    ),
  );
  static Map<String, dynamic> _template(int section) => switch (section) {
    0 => {
      'id': '',
      'exam': 'jlpt',
      'level': 'N5',
      'category': 'Grammar',
      'type': 'single',
      'prompt': '',
      'furigana': '',
      'translations': {'en': '', 'ne': '', 'hi': ''},
      'options': [
        {'id': 'a', 'text': ''},
        {'id': 'b', 'text': ''},
        {'id': 'c', 'text': ''},
        {'id': 'd', 'text': ''},
      ],
      'correctAnswers': ['a'],
      'explanations': {'en': '', 'ja': '', 'ne': '', 'hi': ''},
      'copyrightStatus': 'original',
      'sourceType': 'original',
      'sourceReference': '',
      'reviewStatus': 'draft',
      'isPublished': false,
      'difficulty': 1,
      'version': 1,
      'tags': [],
    },
    2 => {
      'title': 'JLPT N5',
      'exam': 'jlpt',
      'level': 'N5',
      'enabled': true,
      'isPublished': false,
      'sections': [
        {
          'id': 'vocabulary',
          'title': 'Vocabulary',
          'minutes': 20,
          'questionCount': 25,
        },
        {
          'id': 'grammar_reading',
          'title': 'Grammar and reading',
          'minutes': 40,
          'questionCount': 35,
        },
        {
          'id': 'listening',
          'title': 'Listening',
          'minutes': 30,
          'questionCount': 24,
        },
      ],
      'sourceLink': 'https://www.jlpt.jp/e/guideline/testsections.html',
      'lastVerified': '2026-10-06',
    },
    3 => {
      'name': '',
      'fieldId': '',
      'order': 0,
      'enabled': true,
      'isPublished': false,
      'overview': '',
      'roles': [],
      'topics': ['vocabulary', 'safety', 'workplace'],
      'sourceLink': '',
      'lastVerified': '',
      'status': 'Needs verification',
    },
    4 => {
      'organization': '',
      'title': '',
      'officialDomain': '',
      'url': '',
      'examType': '',
      'lastChecked': '',
      'notes': '',
      'active': true,
      'isPublished': false,
    },
    5 => {
      'title': '',
      'exam': 'jlpt',
      'country': '',
      'applicationStart': '',
      'applicationEnd': '',
      'examDate': '',
      'resultDate': '',
      'sourceName': '',
      'sourceLink': '',
      'lastVerified': '',
      'status': 'Upcoming',
      'isPublished': false,
    },
    6 => {
      'title': '',
      'body': '',
      'exam': '',
      'category': 'content',
      'isPublished': false,
    },
    _ => {'isPublished': false},
  };
}

List<int> _boundedGzip(List<int> bytes) {
  final output = _BoundedAdminOutput();
  if (!const GZipDecoder().decodeStream(
    InputMemoryStream(bytes),
    output,
    verify: true,
  )) {
    throw StateError('The gzip file is incomplete.');
  }
  return output.getBytes();
}

class _BoundedAdminOutput extends OutputMemoryStream {
  void _check(int more) {
    if (length + more > 96 * 1024 * 1024) {
      throw StateError('Expanded package exceeds 96 MB.');
    }
  }

  @override
  void writeByte(int value) {
    _check(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _check(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _check(stream.length);
    super.writeStream(stream);
  }
}
