part of '../main.dart';

// Admin screens: dashboard, courses -> lessons (video) / notes (PDF), students.
// Every write goes through the Go API; files upload straight to R2.

Future<AcademyData> _admin(String method, String path, [Object? body]) async {
  final out = await Api.instance.call(method, path, body: body);
  if (method != 'GET') Api.instance.contentVersion.value++;
  return out;
}

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});
  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  late Future<AcademyData> _stats = _load();

  Future<AcademyData> _load() => Api.instance.call('GET', '/api/v1/admin/stats');

  void _refresh() => setState(() => _stats = _load());

  Widget _metric(String title, Object? value, IconData icon, Widget page) => Card(
        child: InkWell(
          onTap: () => _openPage(page),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: blue),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${value ?? '—'}',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: navy)),
                Text(title),
              ]),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(children: [
              Expanded(
                  child: Text('Admin dashboard',
                      style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: navy))),
              IconButton(tooltip: 'Refresh dashboard', onPressed: _refresh, icon: const Icon(Icons.refresh)),
            ]),
            FutureBuilder<AcademyData>(
              future: _stats,
              builder: (_, snap) {
                final s = snap.data ?? const {};
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 6, children: [
                    _metric('Courses', s['courses'], Icons.menu_book, const _AdminCourses()),
                    _metric('Lessons', s['lessons'], Icons.play_circle_outline,
                        const _AdminCourses(pickForLessons: true)),
                    _metric('Students', s['students'], Icons.people_outline, const _AdminStudents()),
                    _metric('Active', s['activeStudents'], Icons.person_outline,
                        const _AdminStudents(activeOnly: true)),
                    _metric('Inactive', s['inactiveStudents'], Icons.person_off_outlined,
                        const _AdminStudents(activeOnly: false)),
                    _metric('Payments to verify', s['pendingPayments'], Icons.receipt_long_outlined,
                        const MyPaymentsScreen(admin: true)),
                    _metric('Unread support', s['unreadTickets'], Icons.support_agent_outlined,
                        const SupportScreen(admin: true)),
                    _metric('Installs (7 days)', s['installs7d'], Icons.download_outlined, const _AdminStudents()),
                    _metric('Active (7 days)', s['activeUsers7d'], Icons.trending_up, const _AdminStudents()),
                  ]),
                  if (snap.hasError) Text(adminDiagnostic(snap.error)),
                ]);
              },
            ),
            const SizedBox(height: 18),
            _link('Courses, videos and PDF notes', Icons.video_library_outlined, const _AdminCourses()),
            _link('Students and enrolments', Icons.groups_outlined, const _AdminStudents()),
            _link('Payments (UPI) to verify', Icons.receipt_long_outlined, const MyPaymentsScreen(admin: true)),
            _link('Support inbox', Icons.support_agent_outlined, const SupportScreen(admin: true)),
            const SizedBox(height: 10),
            Text(
              'Tip: large uploads and app releases are easier from the web portal: '
              '$apiBaseUrl/admin/',
              style: TextStyle(color: blueGrey, fontSize: 12),
            ),
          ],
        ),
      );

  Future<void> _openPage(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _refresh();
  }

  Widget _link(String title, IconData icon, Widget page) => Card(
        child: ListTile(
          leading: Icon(icon, color: blue),
          title: Text(title),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _openPage(page),
        ),
      );
}

// ---------------------------------------------------------------- forms ----

class _Field {
  final String key, name;
  final bool required, number;
  final int lines;
  final Map<String, String>? choices;
  const _Field(this.key, this.name,
      {this.required = true, this.number = false, this.lines = 1, this.choices});
}

/// What a file field accepts. [kind] is the backend upload kind.
class _FileSpec {
  final String label, kind;
  final List<String> extensions;
  const _FileSpec(this.label, this.kind, this.extensions);
}

const _videoSpec = _FileSpec('Video (MP4, up to 200 MB)', 'video', ['mp4', 'webm', 'mov', 'mkv']);
const _pdfSpec = _FileSpec('PDF file (up to 25 MB)', 'pdf', ['pdf']);
const _imageSpec = _FileSpec('Thumbnail image (JPG/PNG, up to 5 MB)', 'image', ['jpg', 'jpeg', 'png', 'webp']);

const _contentTypes = {
  'mp4': 'video/mp4', 'webm': 'video/webm', 'mov': 'video/quicktime', 'mkv': 'video/x-matroska',
  'pdf': 'application/pdf', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png',
  'webp': 'image/webp', 'apk': 'application/vnd.android.package-archive',
};

class _FormResult {
  final AcademyData data;
  final File? file;
  const _FormResult(this.data, this.file);
}

Future<_FormResult?> _editRecord(BuildContext context, String title, List<_Field> fields,
        Map<String, String> switches, AcademyData initial,
        {_FileSpec? file, bool fileRequired = false, String? currentFile}) =>
    showDialog<_FormResult>(
      context: context,
      builder: (_) => _RecordForm(
          title: title, fields: fields, switches: switches, initial: initial,
          file: file, fileRequired: fileRequired, currentFile: currentFile),
    );

class _RecordForm extends StatefulWidget {
  final String title;
  final List<_Field> fields;
  final Map<String, String> switches;
  final AcademyData initial;
  final _FileSpec? file;
  final bool fileRequired;
  final String? currentFile;
  const _RecordForm(
      {required this.title, required this.fields, required this.switches, required this.initial,
      this.file, this.fileRequired = false, this.currentFile});
  @override
  State<_RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<_RecordForm> {
  final _key = GlobalKey<FormState>();
  late final _text = {
    for (final field in widget.fields) field.key: TextEditingController(text: label(widget.initial, field.key))
  };
  late final _values = {for (final key in widget.switches.keys) key: widget.initial[key] == true};
  File? _picked;
  String? _fileError;

  @override
  void dispose() {
    for (final controller in _text.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _validate(_Field field, String? input) {
    final value = input?.trim() ?? '';
    if (value.isEmpty) return field.required ? 'Enter ${field.name.toLowerCase()}.' : null;
    if (field.number && (int.tryParse(value) == null || int.parse(value) < 0 || int.parse(value) > 100000)) {
      return 'Enter a whole number from 0 to 100,000.';
    }
    return null;
  }

  Future<void> _pick() async {
    final spec = widget.file!;
    final picked = await FilePicker.pickFile(
        type: FileType.custom, allowedExtensions: spec.extensions);
    final path = picked?.path;
    if (path != null) {
      setState(() {
        _picked = File(path);
        _fileError = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: 480,
          child: Form(
            key: _key,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final field in widget.fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: field.choices != null
                        ? DropdownButtonFormField<String>(
                            initialValue: field.choices!.containsKey(_text[field.key]!.text)
                                ? _text[field.key]!.text
                                : field.choices!.keys.first,
                            isExpanded: true,
                            decoration: InputDecoration(labelText: field.name),
                            items: [
                              for (final choice in field.choices!.entries)
                                DropdownMenuItem(
                                    value: choice.key,
                                    child: Text(choice.value, overflow: TextOverflow.ellipsis)),
                            ],
                            onChanged: (value) => _text[field.key]!.text = value ?? '',
                          )
                        : TextFormField(
                            controller: _text[field.key],
                            decoration: InputDecoration(labelText: field.name),
                            keyboardType: field.number ? TextInputType.number : TextInputType.text,
                            maxLines: field.lines,
                            maxLength: field.lines > 1 ? 4000 : 160,
                            validator: (value) => _validate(field, value),
                          ),
                  ),
                if (widget.file != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.attach_file, color: blue),
                    title: Text(widget.file!.label),
                    subtitle: Text(
                      _fileError ??
                          (_picked != null
                              ? _picked!.uri.pathSegments.last
                              : widget.currentFile != null
                                  ? 'Current: ${widget.currentFile} (pick to replace)'
                                  : 'No file chosen'),
                      style: TextStyle(color: _fileError != null ? Colors.red : null),
                    ),
                    trailing: OutlinedButton(onPressed: _pick, child: const Text('Choose')),
                  ),
                for (final entry in widget.switches.entries)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.value),
                    value: _values[entry.key]!,
                    onChanged: (value) => setState(() => _values[entry.key] = value),
                  ),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (!_key.currentState!.validate()) return;
              if (widget.fileRequired && _picked == null && widget.currentFile == null) {
                setState(() => _fileError = 'Choose a file.');
                return;
              }
              Navigator.pop(
                  context,
                  _FormResult({
                    ..._values,
                    for (final field in widget.fields)
                      field.key: field.number
                          ? int.parse(_text[field.key]!.text.trim())
                          : _text[field.key]!.text.trim(),
                  }, _picked));
            },
            child: const Text('Save'),
          ),
        ],
      );
}

/// Uploads [file] with a blocking progress dialog. Returns the upload id.
Future<String?> _uploadWithProgress(BuildContext context, File file, String kind) async {
  final ext = file.path.split('.').last.toLowerCase();
  final type = _contentTypes[ext];
  if (type == null) {
    showAcademyError(context, const AcademyException('This file type is not supported.'));
    return null;
  }
  final progress = ValueNotifier<double>(0);
  var cancelled = false;
  final navigator = Navigator.of(context);
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text('Uploading…'),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, p, __) => Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(value: p),
            const SizedBox(height: 10),
            Text('${(p * 100).toStringAsFixed(0)}% · ${file.uri.pathSegments.last}'),
            const SizedBox(height: 6),
            Text('Keep the app open until the upload finishes.',
                style: TextStyle(color: blueGrey, fontSize: 12)),
          ]),
        ),
        actions: [TextButton(onPressed: () => cancelled = true, child: const Text('Cancel'))],
      ),
    ),
  ));
  try {
    return await Api.instance.upload(file, kind, type,
        onProgress: (p) => progress.value = p, cancelled: () => cancelled);
  } catch (error) {
    if (context.mounted) showAcademyError(context, error);
    return null;
  } finally {
    navigator.pop();
  }
}

// -------------------------------------------------------------- courses ----

class _AdminCourses extends StatefulWidget {
  final bool pickForLessons;
  const _AdminCourses({this.pickForLessons = false});
  @override
  State<_AdminCourses> createState() => _AdminCoursesState();
}

class _AdminCoursesState extends State<_AdminCourses> {
  late Future<AcademyData> _courses = _load();
  Future<AcademyData> _load() => Api.instance.call('GET', '/api/v1/courses');
  void _reload() => setState(() => _courses = _load());

  static const _fields = [
    _Field('title', 'Course title'),
    _Field('subtitle', 'Short description', required: false, lines: 3),
    _Field('duration', 'Duration (e.g. 6 weeks)', required: false),
    _Field('order', 'Display order', number: true),
  ];

  Future<void> _edit([AcademyData? course]) async {
    final result = await _editRecord(
      context, course == null ? 'Add course' : 'Edit course', _fields,
      const {'published': 'Published (visible to enrolled students)', 'active': 'Active'},
      course ?? const {'order': 0, 'active': true, 'published': false},
      file: _imageSpec,
      currentFile: course?['thumbnailUrl'] != null ? 'thumbnail' : null,
    );
    if (result == null || !mounted) return;
    try {
      final body = {...result.data};
      if (result.file != null) {
        final id = await _uploadWithProgress(context, result.file!, 'image');
        if (id == null) return;
        body['thumbnailUploadId'] = id;
      }
      if (course == null) {
        await _admin('POST', '/api/v1/admin/courses', body);
      } else {
        await _admin('PATCH', '/api/v1/admin/courses/${course['id']}', body);
      }
      _reload();
    } catch (error) {
      if (mounted) showAcademyError(context, error);
    }
  }

  Future<void> _archive(AcademyData course) async {
    if (!await confirmAcademyAction(context, 'Archive course?',
        '“${label(course, 'title')}” will be hidden from everyone. Its lessons and notes are kept.')) {
      return;
    }
    try {
      await _admin('DELETE', '/api/v1/admin/courses/${course['id']}');
      _reload();
    } catch (error) {
      if (mounted) showAcademyError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.pickForLessons ? 'Choose a course' : 'Manage courses'),
          actions: [
            if (!widget.pickForLessons)
              IconButton(tooltip: 'Add course', onPressed: _edit, icon: const Icon(Icons.add)),
          ],
        ),
        body: FutureBuilder<AcademyData>(
          future: _courses,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: _RetryNotice(error: snap.error, onRetry: _reload));
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final courses = records(snap.data!, 'courses');
            if (courses.isEmpty) {
              return const Center(child: Text('No courses yet. Tap + to add one.'));
            }
            return RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView(padding: const EdgeInsets.all(16), children: [
                for (final c in courses)
                  Card(
                    child: ListTile(
                      title: Text(label(c, 'title', 'Untitled')),
                      subtitle: Text('${c['published'] == true ? 'Published' : 'Draft'}'
                          '${c['active'] == false ? ' · inactive' : ''} · ${c['lessons'] ?? 0} lessons'),
                      onTap: () async {
                        await Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => _AdminCourseContent(course: c)));
                        _reload();
                      },
                      trailing: widget.pickForLessons
                          ? const Icon(Icons.chevron_right)
                          : Wrap(children: [
                              IconButton(
                                  tooltip: 'Edit',
                                  icon: Icon(Icons.edit_outlined, color: blue),
                                  onPressed: () => _edit(c)),
                              IconButton(
                                  tooltip: 'Archive',
                                  icon: const Icon(Icons.archive_outlined, color: Colors.red),
                                  onPressed: () => _archive(c)),
                            ]),
                    ),
                  ),
              ]),
            );
          },
        ),
      );
}

// ---------------------------------------------------- lessons and notes ----

class _AdminCourseContent extends StatefulWidget {
  final AcademyData course;
  const _AdminCourseContent({required this.course});
  @override
  State<_AdminCourseContent> createState() => _AdminCourseContentState();
}

class _AdminCourseContentState extends State<_AdminCourseContent> {
  String get _id => label(widget.course, 'id');
  late Future<AcademyData> _content = _load();
  Future<AcademyData> _load() => Api.instance.call('GET', '/api/v1/courses/$_id');
  void _reload() => setState(() => _content = _load());
  List<AcademyData> _chapters = const [];

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      _reload();
    } catch (error) {
      if (mounted) showAcademyError(context, error);
    }
  }

  Future<void> _editLesson([AcademyData? lesson]) async {
    final video = lesson?['video'] as AcademyData?;
    final result = await _editRecord(
      context, lesson == null ? 'Add lesson' : 'Edit lesson',
      [
        const _Field('title', 'Lesson title'),
        const _Field('description', 'Description', required: false, lines: 3),
        if (_chapters.isNotEmpty)
          _Field('chapterId', 'Chapter', required: false, choices: {
            '': 'No chapter (directly in the course)',
            for (final c in _chapters) label(c, 'id'): label(c, 'title', 'Chapter'),
          }),
        const _Field('duration', 'Duration (e.g. 12 min)', required: false),
        const _Field('order', 'Display order', number: true),
      ],
      const {'published': 'Published (visible to enrolled students)'},
      {...(lesson ?? const {'order': 0, 'published': false}), 'chapterId': label(lesson ?? const {}, 'chapterId')},
      file: _videoSpec,
      currentFile: video == null ? null : label(video, 'fileName', 'video'),
    );
    if (result == null || !mounted) return;
    await _run(() async {
      final body = {...result.data};
      if (result.file != null) {
        final id = await _uploadWithProgress(context, result.file!, 'video');
        if (id == null) return;
        body['videoUploadId'] = id;
      }
      if (lesson == null) {
        await _admin('POST', '/api/v1/admin/courses/$_id/lessons', body);
      } else {
        await _admin('PATCH', '/api/v1/admin/lessons/${lesson['id']}', body);
      }
    });
  }

  Future<void> _editNote(List<AcademyData> lessons, [AcademyData? note]) async {
    final file = note?['file'] as AcademyData?;
    final result = await _editRecord(
      context, note == null ? 'Add PDF note' : 'Edit PDF note',
      [
        const _Field('title', 'PDF title'),
        const _Field('description', 'Description', required: false, lines: 3),
        _Field('lessonId', 'Linked lesson', required: false, choices: {
          '': 'Whole course',
          for (final l in lessons) label(l, 'id'): label(l, 'title', 'Untitled lesson'),
        }),
      ],
      const {},
      note ?? const {'lessonId': ''},
      file: _pdfSpec,
      fileRequired: note == null,
      currentFile: file == null ? null : label(file, 'fileName', 'PDF'),
    );
    if (result == null || !mounted) return;
    await _run(() async {
      final body = {...result.data};
      if (result.file != null) {
        final id = await _uploadWithProgress(context, result.file!, 'pdf');
        if (id == null) return;
        body['fileUploadId'] = id;
      }
      if (note == null) {
        await _admin('POST', '/api/v1/admin/courses/$_id/notes', body);
      } else {
        await _admin('PATCH', '/api/v1/admin/notes/${note['id']}', body);
      }
    });
  }

  Future<void> _delete(String what, String path, String name, String extra) async {
    if (!await confirmAcademyAction(context, 'Delete $what?', '“$name” will be deleted. $extra')) return;
    await _run(() => _admin('DELETE', path));
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: Text(label(widget.course, 'title', 'Course')),
            bottom: const TabBar(tabs: [Tab(text: 'Lessons'), Tab(text: 'PDF notes')]),
          ),
          body: FutureBuilder<AcademyData>(
            future: _content,
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(child: _RetryNotice(error: snap.error, onRetry: _reload));
              }
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              _chapters = records(snap.data!, 'chapters').toList()..sort(_byOrder);
              final lessons = records(snap.data!, 'lessons');
              final notes = records(snap.data!, 'notes');
              String chapterTitle(AcademyData l) =>
                  label(_chapters.firstWhere((c) => c['id'] == l['chapterId'], orElse: () => {}), 'title');
              String lessonTitle(String id) =>
                  id.isEmpty ? 'Whole course' : label(lessons.firstWhere((l) => l['id'] == id, orElse: () => {}), 'title', 'Removed lesson');
              return TabBarView(children: [
                _list(
                  empty: 'No lessons yet.',
                  add: () => _editLesson(),
                  addLabel: 'Add lesson',
                  children: [
                    for (final l in lessons)
                      Card(
                        child: ListTile(
                          leading: Icon(l['hasVideo'] == true ? Icons.play_circle_outline : Icons.videocam_off_outlined,
                              color: l['hasVideo'] == true ? blue : Colors.orange),
                          title: Text(label(l, 'title')),
                          subtitle: Text('${chapterTitle(l).isEmpty ? '' : '📁 ${chapterTitle(l)} · '}'
                              '${l['published'] == true ? 'Published' : 'Draft'}'
                              '${l['hasVideo'] == true ? '' : ' · no video yet'}'),
                          onTap: l['hasVideo'] == true
                              ? () => Navigator.of(context).push(MaterialPageRoute<void>(
                                  builder: (_) => _LessonPlayer(
                                      course: Course.fromData(_id, widget.course), lessons: lessons,
                                      start: lessons.indexOf(l))))
                              : null,
                          trailing: Wrap(children: [
                            IconButton(
                                tooltip: 'Edit',
                                icon: Icon(Icons.edit_outlined, color: blue),
                                onPressed: () => _editLesson(l)),
                            IconButton(
                                tooltip: 'Delete',
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                                onPressed: () => _delete('lesson', '/api/v1/admin/lessons/${l['id']}',
                                    label(l, 'title'), 'Its video and linked PDF notes are removed too.')),
                          ]),
                        ),
                      ),
                  ],
                ),
                _list(
                  empty: 'No PDF notes yet.',
                  add: () => _editNote(lessons),
                  addLabel: 'Add PDF note',
                  children: [
                    for (final n in notes)
                      Card(
                        child: ListTile(
                          leading: Icon(Icons.picture_as_pdf_outlined, color: blue),
                          title: Text(label(n, 'title')),
                          subtitle: Text(lessonTitle(label(n, 'lessonId'))),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => _PdfScreen(
                                  title: label(n, 'title'), payload: {'itemId': n['id']}))),
                          trailing: Wrap(children: [
                            IconButton(
                                tooltip: 'Edit',
                                icon: Icon(Icons.edit_outlined, color: blue),
                                onPressed: () => _editNote(lessons, n)),
                            IconButton(
                                tooltip: 'Delete',
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                                onPressed: () => _delete('PDF note', '/api/v1/admin/notes/${n['id']}',
                                    label(n, 'title'), 'This cannot be undone.')),
                          ]),
                        ),
                      ),
                  ],
                ),
              ]);
            },
          ),
        ),
      );

  Widget _list({required String empty, required VoidCallback add, required String addLabel,
          required List<Widget> children}) =>
      RefreshIndicator(
        onRefresh: () async => _reload(),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          FilledButton.icon(onPressed: add, icon: const Icon(Icons.add), label: Text(addLabel)),
          const SizedBox(height: 10),
          if (children.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(empty)),
          ...children,
        ]),
      );
}

// ------------------------------------------------------------- students ----

class _AdminStudents extends StatefulWidget {
  final bool? activeOnly;
  const _AdminStudents({this.activeOnly});
  @override
  State<_AdminStudents> createState() => _AdminStudentsState();
}

class _AdminStudentsState extends State<_AdminStudents> {
  late Future<AcademyData> _students = _load();
  String _query = '';

  Future<AcademyData> _load() => AcademyService.request('students');

  Future<void> _create() async {
    final result = await _editRecord(
      context, 'Add student',
      const [
        _Field('name', 'Full name'),
        _Field('email', 'Email address'),
        _Field('password', 'Temporary password (min 8 characters)'),
      ],
      const {},
      const {},
    );
    if (result == null || !mounted) return;
    try {
      await _admin('POST', '/api/v1/admin/students', result.data);
      setState(() => _students = _load());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Student added. Share the email and temporary password with them.')));
      }
    } catch (error) {
      if (mounted) showAcademyError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(switch (widget.activeOnly) {
              true => 'Active students',
              false => 'Inactive students',
              null => 'Students'
            }),
            actions: [
              IconButton(tooltip: 'Add student', onPressed: _create, icon: const Icon(Icons.person_add_alt)),
              IconButton(
                tooltip: 'Refresh students',
                onPressed: () => setState(() => _students = _load()),
                icon: const Icon(Icons.refresh),
              ),
            ]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Search by name or email'),
              onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
            ),
          ),
          Expanded(
              child: FutureBuilder<AcademyData>(
            future: _students,
            builder: (context, snapshot) {
              if (snapshot.hasError) return Center(child: Text(adminDiagnostic(snapshot.error)));
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final matches = records(snapshot.data!, 'students')
                  .where((item) => widget.activeOnly == null || item['active'] == widget.activeOnly)
                  .where((item) => '${label(item, 'email')} ${label(item, 'name')}'.toLowerCase().contains(_query))
                  .toList();
              if (matches.isEmpty) return const Center(child: Text('No matching students.'));
              return ListView.builder(
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  final student = matches[index];
                  return ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(label(student, 'name', 'Student')),
                    subtitle: Text('${label(student, 'email')} · '
                        '${student['active'] == true ? 'Active' : 'Inactive'}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => _AdminStudentProfile(uid: label(student, 'uid')),
                      ));
                      if (mounted) setState(() => _students = _load());
                    },
                  );
                },
              );
            },
          )),
        ]),
      );
}

class _AdminStudentProfile extends StatefulWidget {
  final String uid;
  const _AdminStudentProfile({required this.uid});
  @override
  State<_AdminStudentProfile> createState() => _AdminStudentProfileState();
}

class _AdminStudentProfileState extends State<_AdminStudentProfile> {
  late Future<AcademyData> _student = _load();
  bool _saving = false;

  Future<AcademyData> _load() => AcademyService.request('studentDetails', {'uid': widget.uid});

  Future<void> _save(String action, AcademyData data) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await AcademyService.request(action, {'uid': widget.uid, ...data});
      Api.instance.contentVersion.value++;
      if (mounted) setState(() => _student = _load());
    } catch (error) {
      if (mounted) showAcademyError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resetPassword() async {
    final result = await _editRecord(context, 'Set a new password',
        const [_Field('password', 'New password (min 8 characters)')], const {}, const {});
    if (result == null || !mounted) return;
    try {
      await Api.instance.call('POST', '/api/v1/admin/students/${widget.uid}/password', body: result.data);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Password changed. The student was signed out of all devices.')));
      }
    } catch (error) {
      if (mounted) showAcademyError(context, error);
    }
  }

  Future<void> _assign() async {
    try {
      final courses = records(await Api.instance.call('GET', '/api/v1/courses'), 'courses');
      if (!mounted) return;
      if (courses.isEmpty) throw const AcademyException('Add a course before assigning access.');
      final selected = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Choose a course'),
          children: [
            for (final course in courses)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, label(course, 'id')),
                child: Text(label(course, 'title', 'Untitled course')),
              ),
          ],
        ),
      );
      if (selected == null || !mounted) return;
      await _expiry(selected);
    } catch (error) {
      if (mounted) showAcademyError(context, error);
    }
  }

  Future<void> _expiry(String courseId) async {
    final timed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Course access expiry'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No expiry')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Choose date')),
        ],
      ),
    );
    if (timed == null || !mounted) return;
    DateTime? expires;
    if (timed) {
      final today = DateTime.now();
      final date = await showDatePicker(
          context: context, firstDate: today, initialDate: today, lastDate: DateTime(today.year + 10));
      if (date == null || !mounted) return;
      expires = DateTime(date.year, date.month, date.day + 1);
    }
    await _save('setEnrollment', {'courseId': courseId, 'expiresAt': expires?.millisecondsSinceEpoch});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Student profile')),
        body: FutureBuilder<AcademyData>(
          future: _student,
          builder: (context, snapshot) {
            if (snapshot.hasError) return Center(child: Text(adminDiagnostic(snapshot.error)));
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
            final data = snapshot.data!;
            final student = data['student'] as AcademyData;
            final active = student['active'] == true;
            return ListView(padding: const EdgeInsets.all(20), children: [
              if (_saving) const LinearProgressIndicator(),
              Text(label(student, 'name', 'Student'), style: Theme.of(context).textTheme.headlineSmall),
              Text(label(student, 'email')),
              SwitchListTile(
                title: const Text('Active access'),
                value: active,
                onChanged: _saving
                    ? null
                    : (value) async {
                        if (await confirmAcademyAction(
                            context,
                            'Change student access?',
                            value
                                ? 'This student will be able to sign in again.'
                                : 'This student will be signed out everywhere and lose access.')) {
                          await _save('setStudentActive', {'active': value});
                        }
                      },
              ),
              Wrap(spacing: 8, children: [
                FilledButton.icon(
                    onPressed: _saving ? null : _assign, icon: const Icon(Icons.add), label: const Text('Assign course')),
                OutlinedButton.icon(
                    onPressed: _saving ? null : _resetPassword,
                    icon: const Icon(Icons.password),
                    label: const Text('Reset password')),
              ]),
              const SizedBox(height: 14),
              Text('Enrolments', style: Theme.of(context).textTheme.titleLarge),
              if (records(data, 'enrollments').isEmpty) const Text('No courses assigned.'),
              for (final enrollment in records(data, 'enrollments'))
                ListTile(
                  title: Text(label(enrollment, 'title', 'Unavailable course')),
                  subtitle: Text(enrollment['inactive'] == true
                      ? 'Inactive · tap to reassign'
                      : enrollment['expired'] == true
                          ? 'Expired · tap to extend'
                          : enrollment['expiresAt'] is int
                              ? 'Expires ${MaterialLocalizations.of(context).formatShortDate(DateTime.fromMillisecondsSinceEpoch(enrollment['expiresAt'] as int).subtract(const Duration(milliseconds: 1)))}'
                              : 'No expiry'),
                  onTap: _saving ? null : () => _expiry(label(enrollment, 'courseId')),
                  trailing: IconButton(
                    tooltip: 'Remove course access',
                    onPressed: _saving
                        ? null
                        : () async {
                            if (await confirmAcademyAction(context, 'Remove course access?',
                                'The student will lose access to this course.')) {
                              await _save('setEnrollment', {'courseId': enrollment['courseId'], 'remove': true});
                            }
                          },
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                ),
            ]);
          },
        ),
      );
}
