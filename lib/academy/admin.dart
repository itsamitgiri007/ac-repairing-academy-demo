part of '../main.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});
  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  late final _courses =
      FirebaseFirestore.instance.collection('courses').snapshots();
  late Future<List<AcademyData>> _students = _loadStudents();
  late Future<int?> _lessons = _countLessons();

  Future<int?> _countLessons() async {
    final db = FirebaseFirestore.instance;
    final courses = await db
        .collection('courses')
        .get(const GetOptions(source: Source.server));
    final counts = await Future.wait(courses.docs
        .where((doc) => doc.data()['deleted'] != true)
        .map((doc) async =>
            (await doc.reference.collection('lessons').count().get()).count ??
            (throw const AcademyException(
                'Firestore returned no lesson count.'))));
    return counts.fold<int>(
        0, (totalLessons, courseLessons) => totalLessons + courseLessons);
  }

  Future<List<AcademyData>> _loadStudents() async {
    final students = <AcademyData>[];
    String? page;
    do {
      final result =
          await AcademyService.request('students', {'pageToken': page});
      students.addAll(records(result, 'students'));
      page = result['nextPage'] as String?;
    } while (page != null && mounted);
    return students;
  }

  void _refresh() => setState(() {
        _students = _loadStudents();
        _lessons = _countLessons();
      });

  Widget _metric(String title, String value, IconData icon, Widget page) =>
      Card(
        child: InkWell(
            onTap: () => _openPage(page),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: blue),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value,
                          style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                              color: navy)),
                      Text(title),
                    ],
                  ),
                ],
              ),
            )),
      );

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(children: [
              const Expanded(
                  child: Text('Admin dashboard',
                      style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          color: navy))),
              IconButton(
                  tooltip: 'Refresh dashboard',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh)),
            ]),
            StreamBuilder<QuerySnapshot<AcademyData>>(
              stream: _courses,
              builder: (_, snapshot) => FutureBuilder<int?>(
                future: _lessons,
                builder: (_, lessons) => FutureBuilder<List<AcademyData>>(
                  future: _students,
                  builder: (_, students) {
                    final roster = students.data;
                    final active = roster
                        ?.where((student) => student['active'] == true)
                        .length;
                    return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(spacing: 6, children: [
                            _metric(
                                'Courses',
                                snapshot.data?.docs
                                        .where((doc) =>
                                            doc.data()['deleted'] != true)
                                        .length
                                        .toString() ??
                                    '—',
                                Icons.menu_book,
                                const _AdminCourses()),
                            _metric(
                                'Lessons',
                                lessons.data?.toString() ?? '—',
                                Icons.play_circle_outline,
                                const _AdminCourses(lessonsOnly: true)),
                            _metric(
                                'Students',
                                roster?.length.toString() ?? '—',
                                Icons.people_outline,
                                _AdminStudents(load: _loadStudents)),
                            _metric(
                                'Active',
                                active?.toString() ?? '—',
                                Icons.person_outline,
                                _AdminStudents(
                                    load: _loadStudents, activeOnly: true)),
                            _metric(
                                'Inactive',
                                roster == null
                                    ? '—'
                                    : (roster.length - active!).toString(),
                                Icons.person_off_outlined,
                                _AdminStudents(
                                    load: _loadStudents, activeOnly: false)),
                          ]),
                          if (snapshot.hasError)
                            Text('Courses: ${adminDiagnostic(snapshot.error)}'),
                          if (lessons.hasError)
                            Text('Lessons: ${adminDiagnostic(lessons.error)}'),
                          if (students.hasError)
                            Text(
                                'Students: ${adminDiagnostic(students.error)}'),
                        ]);
                  },
                ),
              ),
            ),
            const SizedBox(height: 18),
            _link('Courses, videos and PDF notes', Icons.video_library_outlined,
                const _AdminCourses()),
            _link('Students and enrolments', Icons.groups_outlined,
                _AdminStudents(load: _loadStudents)),
          ],
        ),
      );

  Future<void> _openPage(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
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

class _Field {
  final String key, name;
  final bool required, number;
  final int lines;
  final String? prefix, sample;
  final Map<String, String>? choices;
  const _Field(this.key, this.name,
      {this.required = true,
      this.number = false,
      this.lines = 1,
      this.prefix,
      this.sample,
      this.choices});
}

Future<AcademyData?> _editRecord(
  BuildContext context,
  String title,
  List<_Field> fields,
  Map<String, String> switches,
  AcademyData initial,
) =>
    showDialog<AcademyData>(
      context: context,
      builder: (_) => _RecordForm(
          title: title, fields: fields, switches: switches, initial: initial),
    );

class _RecordForm extends StatefulWidget {
  final String title;
  final List<_Field> fields;
  final Map<String, String> switches;
  final AcademyData initial;
  const _RecordForm(
      {required this.title,
      required this.fields,
      required this.switches,
      required this.initial});
  @override
  State<_RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<_RecordForm> {
  final _key = GlobalKey<FormState>();
  late final _text = {
    for (final field in widget.fields)
      field.key: TextEditingController(text: label(widget.initial, field.key))
  };
  late final _values = {
    for (final key in widget.switches.keys) key: widget.initial[key] == true
  };

  @override
  void dispose() {
    for (final controller in _text.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _validate(_Field field, String? input) {
    final value = input?.trim() ?? '';
    if (value.isEmpty) {
      return field.required ? 'Enter ${field.name.toLowerCase()}.' : null;
    }
    if (field.number &&
        (int.tryParse(value) == null ||
            int.parse(value) < 0 ||
            int.parse(value) > 100000)) {
      return 'Enter a whole number from 0 to 100,000.';
    }
    if (field.key == 'mediaUrl') {
      return validLessonSource(value, pdf: field.sample == samplePdf)
          ? null
          : 'Enter a direct HTTPS file link or select the sample.';
    }
    if (field.prefix == 'https://') {
      final uri = Uri.tryParse(value);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        return 'Enter a public HTTPS image URL.';
      }
    } else if (field.prefix != null &&
        (!value.startsWith(field.prefix!) ||
            value.contains('\\') ||
            value
                .split('/')
                .any((part) => part.isEmpty || part == '.' || part == '..'))) {
      return 'Enter a private object key starting with ${field.prefix}.';
    }
    return null;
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
                            initialValue: field.choices!
                                    .containsKey(_text[field.key]!.text)
                                ? _text[field.key]!.text
                                : null,
                            isExpanded: true,
                            decoration: InputDecoration(labelText: field.name),
                            items: [
                              for (final choice in field.choices!.entries)
                                DropdownMenuItem(
                                    value: choice.key,
                                    child: Text(choice.value,
                                        overflow: TextOverflow.ellipsis)),
                            ],
                            onChanged: (value) =>
                                _text[field.key]!.text = value ?? '',
                          )
                        : TextFormField(
                            controller: _text[field.key],
                            decoration: InputDecoration(
                              labelText: field.name,
                              helperText: field.sample == null
                                  ? null
                                  : 'Paste an HTTPS link or tap the file icon.',
                              suffixIcon: field.sample == null
                                  ? null
                                  : IconButton(
                                      tooltip: field.sample == samplePdf
                                          ? 'Use sample PDF'
                                          : 'Use sample video',
                                      icon: const Icon(
                                          Icons.insert_drive_file_outlined),
                                      onPressed: () {
                                        _text[field.key]!.text = field.sample!;
                                      },
                                    ),
                            ),
                            keyboardType: field.number
                                ? TextInputType.number
                                : TextInputType.text,
                            maxLines: field.lines,
                            maxLength: field.lines > 1 ? 4000 : 600,
                            validator: (value) => _validate(field, value),
                          ),
                  ),
                for (final entry in widget.switches.entries)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.value),
                    value: _values[entry.key]!,
                    onChanged: (value) =>
                        setState(() => _values[entry.key] = value),
                  ),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (!_key.currentState!.validate()) return;
              Navigator.pop(context, <String, dynamic>{
                ..._values,
                for (final field in widget.fields)
                  field.key: field.number
                      ? int.parse(_text[field.key]!.text.trim())
                      : _text[field.key]!.text.trim(),
              });
            },
            child: const Text('Save'),
          ),
        ],
      );
}

class _AdminCourses extends StatelessWidget {
  final bool lessonsOnly;
  const _AdminCourses({this.lessonsOnly = false});
  @override
  Widget build(BuildContext context) => _AdminRecords(
        title: lessonsOnly ? 'Choose a course for lessons' : 'Manage courses',
        selectionOnly: lessonsOnly,
        collection: FirebaseFirestore.instance.collection('courses'),
        fields: const [
          _Field('title', 'Course title'),
          _Field('subtitle', 'Description', lines: 3),
          _Field('duration', 'Duration'),
          _Field('order', 'Display order', number: true),
          _Field('thumbnailUrl', 'Thumbnail image URL',
              required: false, prefix: 'https://'),
        ],
        defaults: const {'order': 0, 'active': true, 'published': false},
        switches: const {'published': 'Published', 'active': 'Active'},
        archive: true,
        open: (context, course) => Navigator.of(context).push(
          MaterialPageRoute<void>(
              builder: (_) => _AdminCourseContent(
                  course: course, lessonsOnly: lessonsOnly)),
        ),
      );
}

class _AdminCourseContent extends StatelessWidget {
  final QueryDocumentSnapshot<AcademyData> course;
  final bool lessonsOnly;
  const _AdminCourseContent({required this.course, this.lessonsOnly = false});

  Future<void> _openNotes(BuildContext context) async {
    try {
      final snapshot = await course.reference
          .collection('lessons')
          .get(_SparkAcademy.server);
      if (!context.mounted) return;
      final choices = {
        '': 'Course-wide note',
        for (final doc in snapshot.docs)
          doc.id: label(doc.data(), 'title', 'Untitled lesson'),
      };
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => _AdminRecords(
                title: 'PDF notes',
                collection: course.reference.collection('notes'),
                fields: [
                  const _Field('title', 'PDF title'),
                  const _Field('description', 'Description',
                      required: false, lines: 3),
                  _Field('lessonId', 'Linked lesson',
                      required: false, choices: choices),
                  const _Field('mediaUrl', 'PDF source', sample: samplePdf),
                ],
                validate: (data) async {
                  final id = label(data, 'lessonId');
                  if (id.isNotEmpty &&
                      !(await course.reference
                              .collection('lessons')
                              .doc(id)
                              .get(_SparkAcademy.server))
                          .exists) {
                    throw const AcademyException(
                        'Choose a lesson belonging to this course.');
                  }
                },
              )));
    } catch (error) {
      if (context.mounted) {
        showAcademyError(context, AcademyException(adminDiagnostic(error)));
      }
    }
  }

  Widget _lessons() => _AdminRecords(
        title: 'Lessons and videos',
        collection: course.reference.collection('lessons'),
        fields: const [
          _Field('title', 'Lesson title'),
          _Field('description', 'Description', required: false, lines: 3),
          _Field('duration', 'Duration'),
          _Field('order', 'Display order', number: true),
          _Field('mediaUrl', 'video source', sample: sampleVideo),
        ],
        defaults: const {'order': 0, 'published': false, 'preview': false},
        switches: const {'published': 'Published'},
      );
  @override
  Widget build(BuildContext context) => lessonsOnly
      ? _lessons()
      : Scaffold(
          appBar: AppBar(
              title: Text(label(course.data(), 'title', 'Course content'))),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                  child: ListTile(
                title: const Text('Lessons and videos'),
                leading: const Icon(Icons.video_library_outlined),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => _lessons())),
              )),
              Card(
                  child: ListTile(
                title: const Text('PDF notes'),
                leading: const Icon(Icons.picture_as_pdf_outlined),
                onTap: () => _openNotes(context),
              )),
            ],
          ),
        );
}

class _AdminRecords extends StatelessWidget {
  final String title;
  final CollectionReference<AcademyData> collection;
  final List<_Field> fields;
  final Map<String, String> switches;
  final AcademyData defaults;
  final bool archive, selectionOnly;
  final void Function(BuildContext, QueryDocumentSnapshot<AcademyData>)? open;
  final Future<void> Function(AcademyData)? validate;
  const _AdminRecords({
    required this.title,
    required this.collection,
    required this.fields,
    this.switches = const {},
    this.defaults = const {},
    this.archive = false,
    this.selectionOnly = false,
    this.open,
    this.validate,
  });

  Future<void> _write(void Function(WriteBatch) change) async {
    final batch = FirebaseFirestore.instance.batch();
    change(batch);
    final course = collection.parent;
    if (collection.id == 'lessons' && course != null) {
      batch.update(course, {'lessonsUpdatedAt': FieldValue.serverTimestamp()});
    }
    await batch.commit();
  }

  Future<void> _edit(BuildContext context,
      [QueryDocumentSnapshot<AcademyData>? doc]) async {
    final data = await _editRecord(
        context, doc == null ? 'Add item' : 'Edit item', fields, switches, {
      ...defaults,
      if (doc != null) ...doc.data(),
    });
    if (data == null || !context.mounted) return;
    try {
      if (!await _hasAdminRole(
          options: const GetOptions(source: Source.server))) {
        throw const AcademyException(
            'Administrator access could not be verified.');
      }
      await validate?.call(data);
      if (doc == null) {
        await _write((batch) => batch.set(collection.doc(),
            {...data, 'createdAt': FieldValue.serverTimestamp()}));
      } else {
        await _write((batch) => batch.update(doc.reference, data));
      }
    } catch (error) {
      if (context.mounted) {
        showAcademyError(context, AcademyException(adminDiagnostic(error)));
      }
    }
  }

  Future<void> _delete(
      BuildContext context, QueryDocumentSnapshot<AcademyData> doc) async {
    final name = label(doc.data(), 'title', 'this item');
    if (!await confirmAcademyAction(
        context,
        'Delete item?',
        archive
            ? '“$name” will be removed from the catalogue. Its history is retained.'
            : '“$name” will be removed. This cannot be undone.')) {
      return;
    }
    try {
      if (!await _hasAdminRole(
          options: const GetOptions(source: Source.server))) {
        throw const AcademyException(
            'Administrator access could not be verified.');
      }
      if (archive) {
        await doc.reference
            .update({'deleted': true, 'active': false, 'published': false});
      } else {
        await _write((batch) => batch.delete(doc.reference));
      }
    } catch (error) {
      if (context.mounted) {
        showAcademyError(context, AcademyException(adminDiagnostic(error)));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title), actions: [
          if (!selectionOnly)
            IconButton(
                tooltip: 'Add item',
                onPressed: () => _edit(context),
                icon: const Icon(Icons.add)),
        ]),
        body: StreamBuilder<QuerySnapshot<AcademyData>>(
          stream: collection.snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text(adminDiagnostic(snapshot.error)));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final docs = snapshot.data!.docs
                .where((doc) => doc.data()['deleted'] != true)
                .toList()
              ..sort((left, right) {
                final order = (int.tryParse(label(left.data(), 'order')) ?? 0)
                    .compareTo(int.tryParse(label(right.data(), 'order')) ?? 0);
                return order == 0
                    ? label(left.data(), 'title')
                        .compareTo(label(right.data(), 'title'))
                    : order;
              });
            if (docs.isEmpty) {
              return const Center(
                  child: Text('No items yet. Tap Add to get started.'));
            }
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: docs.length,
              itemBuilder: (context, index) {
                final doc = docs[index];
                return Card(
                  child: ListTile(
                    title: Text(label(doc.data(), 'title', 'Untitled')),
                    subtitle: switches.containsKey('published')
                        ? Text(doc.data()['published'] == true
                            ? 'Published'
                            : 'Draft')
                        : null,
                    onTap: open == null ? null : () => open!(context, doc),
                    trailing: selectionOnly
                        ? const Icon(Icons.chevron_right)
                        : Wrap(children: [
                            IconButton(
                                tooltip: 'Edit',
                                icon: const Icon(Icons.edit_outlined,
                                    color: blue),
                                onPressed: () => _edit(context, doc)),
                            IconButton(
                                tooltip: 'Delete',
                                icon: const Icon(Icons.delete_outline,
                                    color: Colors.red),
                                onPressed: () => _delete(context, doc)),
                          ]),
                  ),
                );
              },
            );
          },
        ),
      );
}

class _AdminStudents extends StatefulWidget {
  final Future<List<AcademyData>> Function() load;
  final bool? activeOnly;
  const _AdminStudents({required this.load, this.activeOnly});
  @override
  State<_AdminStudents> createState() => _AdminStudentsState();
}

class _AdminStudentsState extends State<_AdminStudents> {
  late Future<List<AcademyData>> _students = widget.load();
  String _query = '';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(switch (widget.activeOnly) {
              true => 'Active students',
              false => 'Inactive students',
              null => 'Students'
            }),
            actions: [
              IconButton(
                tooltip: 'Refresh students',
                onPressed: () => setState(() => _students = widget.load()),
                icon: const Icon(Icons.refresh),
              ),
            ]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Search by name or email'),
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            ),
          ),
          Expanded(
              child: FutureBuilder<List<AcademyData>>(
            future: _students,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text(adminDiagnostic(snapshot.error)));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final matches = snapshot.data!
                  .where((item) =>
                      widget.activeOnly == null ||
                      item['active'] == widget.activeOnly)
                  .where((item) =>
                      '${label(item, 'email')} ${label(item, 'name')}'
                          .toLowerCase()
                          .contains(_query))
                  .toList();
              if (matches.isEmpty) {
                return const Center(child: Text('No matching students.'));
              }
              return ListView.builder(
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  final student = matches[index];
                  return ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(label(student, 'email', 'Student')),
                    subtitle:
                        Text(student['active'] == true ? 'Active' : 'Inactive'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) =>
                            _AdminStudentProfile(uid: label(student, 'uid')),
                      ));
                      if (mounted) setState(() => _students = widget.load());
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

  Future<AcademyData> _load() =>
      AcademyService.request('studentDetails', {'uid': widget.uid});

  Future<void> _save(String action, AcademyData data) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await AcademyService.request(action, {'uid': widget.uid, ...data});
      if (mounted) setState(() => _student = _load());
    } catch (error) {
      if (mounted) {
        showAcademyError(context, AcademyException(adminDiagnostic(error)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _assign() async {
    try {
      final snapshot =
          await FirebaseFirestore.instance.collection('courses').get();
      if (!mounted) return;
      final courses =
          snapshot.docs.where((doc) => doc.data()['deleted'] != true).toList();
      if (courses.isEmpty) {
        throw const AcademyException('Add a course before assigning access.');
      }
      final selected = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Choose a course'),
          children: [
            for (final course in courses)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, course.id),
                child: Text(label(course.data(), 'title', 'Untitled course')),
              ),
          ],
        ),
      );
      if (selected == null || !mounted) return;
      await _expiry(selected);
    } catch (error) {
      if (mounted) {
        showAcademyError(context, AcademyException(adminDiagnostic(error)));
      }
    }
  }

  Future<void> _expiry(String courseId) async {
    final timed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Course access expiry'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('No expiry')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Choose date')),
        ],
      ),
    );
    if (timed == null || !mounted) return;
    DateTime? expires;
    if (timed) {
      final today = DateTime.now();
      final date = await showDatePicker(
        context: context,
        firstDate: today,
        initialDate: today,
        lastDate: DateTime(today.year + 10),
      );
      if (date == null || !mounted) return;
      expires = DateTime(date.year, date.month, date.day + 1);
    }
    await _save('setEnrollment',
        {'courseId': courseId, 'expiresAt': expires?.millisecondsSinceEpoch});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Student profile')),
        body: FutureBuilder<AcademyData>(
          future: _student,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text(adminDiagnostic(snapshot.error)));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snapshot.data!;
            final student = data['student'] as AcademyData;
            final active = student['active'] == true;
            return ListView(padding: const EdgeInsets.all(20), children: [
              if (_saving) const LinearProgressIndicator(),
              Text(label(student, 'name', 'Student'),
                  style: Theme.of(context).textTheme.headlineSmall),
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
                                ? 'This student will regain academy access if their account is enabled.'
                                : 'This student will lose access to the academy.')) {
                          await _save('setStudentActive', {'active': value});
                        }
                      },
              ),
              FilledButton.icon(
                  onPressed: _saving ? null : _assign,
                  icon: const Icon(Icons.add),
                  label: const Text('Assign course')),
              const SizedBox(height: 14),
              Text('Enrolments', style: Theme.of(context).textTheme.titleLarge),
              if (records(data, 'enrollments').isEmpty)
                const Text('No courses assigned.'),
              for (final enrollment in records(data, 'enrollments'))
                ListTile(
                  title: Text(label(enrollment, 'title', 'Unavailable course')),
                  subtitle: Text(enrollment['inactive'] == true
                      ? 'Inactive ? tap to reassign'
                      : enrollment['invalidExpiry'] == true
                          ? 'Invalid expiry. Set a new date.'
                          : enrollment['expiresAt'] is int
                              ? 'Expires ${MaterialLocalizations.of(context).formatShortDate(DateTime.fromMillisecondsSinceEpoch(enrollment['expiresAt'] as int).subtract(const Duration(milliseconds: 1)))}'
                              : 'No expiry'),
                  onTap: _saving
                      ? null
                      : () => _expiry(label(enrollment, 'courseId')),
                  trailing: IconButton(
                    tooltip: 'Remove course access',
                    onPressed: _saving
                        ? null
                        : () async {
                            if (await confirmAcademyAction(
                                context,
                                'Remove course access?',
                                'The student will lose access to protected course material.')) {
                              await _save('setEnrollment', {
                                'courseId': enrollment['courseId'],
                                'remove': true
                              });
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
