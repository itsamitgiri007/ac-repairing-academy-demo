part of '../main.dart';

const _supportEmail = String.fromEnvironment('ACADEMY_SUPPORT_EMAIL');

int _byOrder(AcademyData a, AcademyData b) {
  final order = (int.tryParse(label(a, 'order')) ?? 0).compareTo(int.tryParse(label(b, 'order')) ?? 0);
  return order == 0 ? label(a, 'title').compareTo(label(b, 'title')) : order;
}

/// A run of lessons shown under one heading: [chapter] null = lessons placed
/// directly in the course (no chapter).
typedef LessonGroup = ({AcademyData? chapter, int start, int count});

/// Puts [lessons] in display order (course-level lessons first, then each
/// chapter by its order) and returns the groups as index ranges into that
/// list, so numbering and "next lesson" in the player follow what is shown.
(List<AcademyData>, List<LessonGroup>) groupByChapter(List<AcademyData> chapters, List<AcademyData> lessons) {
  final chs = chapters.toList()..sort(_byOrder);
  final known = {for (final c in chs) label(c, 'id')};
  String cid(AcademyData l) => known.contains(label(l, 'chapterId')) ? label(l, 'chapterId') : '';
  final out = <AcademyData>[];
  final groups = <LessonGroup>[];
  final direct = lessons.where((l) => cid(l).isEmpty).toList();
  if (direct.isNotEmpty) {
    groups.add((chapter: null, start: 0, count: direct.length));
    out.addAll(direct);
  }
  for (final c in chs) {
    final ls = lessons.where((l) => cid(l) == label(c, 'id')).toList();
    groups.add((chapter: c, start: out.length, count: ls.length));
    out.addAll(ls);
  }
  return (out, groups);
}

/// Chapter heading: folder icon, title, lesson count and description.
class ChapterHeader extends StatelessWidget {
  final AcademyData chapter;
  final int lessons;
  const ChapterHeader({super.key, required this.chapter, required this.lessons});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: paleBlue, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.folder_outlined, color: blue, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label(chapter, 'title', 'Chapter'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink)),
              Text('$lessons lesson${lessons == 1 ? '' : 's'}', style: TextStyle(color: blue, fontSize: 12, fontWeight: FontWeight.w700)),
              if (label(chapter, 'description').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(label(chapter, 'description'), style: TextStyle(color: blueGrey, fontSize: 13)),
                ),
            ]),
          ),
        ]),
      );
}

/// Notes tab (notesOnly) and "My learning": the student's courses.
class StudentLibraryScreen extends StatelessWidget {
  final bool notesOnly, isAdmin;
  final Stream<List<Course>> coursesStream;
  final VoidCallback onRetry;
  const StudentLibraryScreen({
    super.key,
    required this.coursesStream,
    required this.onRetry,
    required this.isAdmin,
    this.notesOnly = false,
  });

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Course>>(
        stream: coursesStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: _RetryNotice(error: snapshot.error, onRetry: onRetry));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final courses = snapshot.data!;
          return ListView(padding: const EdgeInsets.all(18), children: [
            readable(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(notesOnly ? 'Study notes' : 'My Courses', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: navy)),
              const SizedBox(height: 4),
              Text(notesOnly ? 'PDF notes for each course, arranged by chapter.' : 'Choose a course and learn at your own pace.',
                  style: TextStyle(color: blueGrey)),
              const SizedBox(height: 16),
              if (courses.isEmpty) Text(isAdmin ? 'No courses available.' : _noAssignedCourses),
              CourseGrid(
                courses: courses,
                onCourse: (course) => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => StudentCourseScreen(course: course, notesOnly: notesOnly),
                )),
              ),
            ])),
          ]);
        },
      );
}

class _RetryNotice extends StatelessWidget {
  final Object? error;
  final VoidCallback onRetry;
  const _RetryNotice({this.error, required this.onRetry});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(error is AcademyException ? error.toString() : 'Could not load this content.'),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ]),
      );
}

/// A PDF note row, used under lessons, in the player and in the notes tab.
class _NoteRow extends StatelessWidget {
  final AcademyData note;
  final VoidCallback onTap;
  const _NoteRow({required this.note, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(color: errBg, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.picture_as_pdf, color: Color(0xFFD93025), size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label(note, 'title', 'PDF notes'), style: TextStyle(fontWeight: FontWeight.w700, color: ink)),
                if (label(note, 'description').isNotEmpty)
                  Text(label(note, 'description'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: blueGrey)),
              ]),
            ),
            Icon(Icons.chevron_right, color: blueGrey),
          ]),
        ),
      );
}

class StudentCourseScreen extends StatefulWidget {
  final Course course;
  final bool notesOnly;
  const StudentCourseScreen({super.key, required this.course, this.notesOnly = false});
  @override
  State<StudentCourseScreen> createState() => _StudentCourseScreenState();
}

class _StudentCourseScreenState extends State<StudentCourseScreen> {
  AcademyData get _course => {'courseId': widget.course.id};
  late Future<AcademyData> _content = _load();

  Future<AcademyData> _load() => AcademyService.request('courseContent', _course);

  Future<void> _play(List<AcademyData> lessons, List<AcademyData> notes, int index) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _LessonPlayer(course: widget.course, lessons: lessons, notes: notes, start: index),
    ));
    if (mounted) setState(() => _content = _load());
  }

  void _openNote(AcademyData note) => openNote(context, widget.course, note);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.notesOnly ? 'Notes · ${widget.course.title}' : widget.course.title)),
        body: FutureBuilder<AcademyData>(
          future: _content,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: _RetryNotice(error: snapshot.error, onRetry: () => setState(() => _content = _load())));
            }
            if (!snapshot.hasData) return const LinearProgressIndicator();
            final data = snapshot.data!;
            final (lessons, groups) = groupByChapter(records(data, 'chapters'), records(data, 'lessons').toList()..sort(_byOrder));
            final notes = records(data, 'notes').toList()..sort(_byOrder);
            final enrolled = data['enrolled'] == true;
            final lessonIds = {for (final l in lessons) l['id']};
            final general = notes.where((n) => n['lessonId'] == null || !lessonIds.contains(n['lessonId'])).toList();
            List<AcademyData> notesOf(AcademyData l) => notes.where((n) => n['lessonId'] == l['id']).toList();

            return ListView(padding: const EdgeInsets.all(18), children: [
              readable(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (!widget.notesOnly) ...[
                  Thumb(url: widget.course.thumbnailUrl, title: widget.course.title, radius: 18),
                  const SizedBox(height: 12),
                  if (widget.course.subtitle.isNotEmpty) Text(widget.course.subtitle, style: TextStyle(color: blueGrey, fontSize: 15)),
                  const SizedBox(height: 6),
                  Text('${lessons.length} lesson${lessons.length == 1 ? '' : 's'} · ${notes.length} PDF note${notes.length == 1 ? '' : 's'}',
                      style: TextStyle(color: blue, fontWeight: FontWeight.w700)),
                  if (enrolled && lessons.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ProgressLine(done: lessons.where((l) => l['completed'] == true).length, total: lessons.length),
                  ],
                  if (enrolled &&
                      (data['certificate'] is Map ||
                          (lessons.isNotEmpty && lessons.every((l) => l['completed'] == true)))) ...[
                    const SizedBox(height: 12),
                    CertificateCard(courseId: widget.course.id ?? '', issued: data['certificate'] is Map),
                  ],
                  const SizedBox(height: 14),
                ],
                if (!enrolled)
                  Container(
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(color: warnBg, borderRadius: BorderRadius.circular(14)),
                    child: Text('You no longer have access to this course. Open Explore to renew, or contact the academy.',
                        style: TextStyle(color: warnFg, fontWeight: FontWeight.w600)),
                  ),
                if (widget.notesOnly) ..._notesView(lessons, notes, general, notesOf) else ..._lessonsView(lessons, groups, notes, general, notesOf, enrolled),
              ])),
            ]);
          },
        ),
      );

  List<Widget> _lessonsView(List<AcademyData> lessons, List<LessonGroup> groups, List<AcademyData> notes, List<AcademyData> general,
          List<AcademyData> Function(AcademyData) notesOf, bool enrolled) =>
      [
        Text('Lessons', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: ink)),
        const SizedBox(height: 8),
        if (lessons.isEmpty) Text('No lessons are available yet.', style: TextStyle(color: blueGrey)),
        for (final g in groups) ...[
          if (g.chapter != null) ChapterHeader(chapter: g.chapter!, lessons: g.count),
          for (var i = g.start; i < g.start + g.count; i++)
            _LessonCard(
              index: i + 1,
              lesson: lessons[i],
              notes: enrolled ? notesOf(lessons[i]) : const [],
              onPlay: () => _play(lessons, notes, i),
              onNote: _openNote,
            ),
        ],
        if (enrolled && general.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Course notes', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 6),
          Card(child: Column(children: [for (final n in general) _NoteRow(note: n, onTap: () => _openNote(n))])),
        ],
      ];

  List<Widget> _notesView(List<AcademyData> lessons, List<AcademyData> notes, List<AcademyData> general,
      List<AcademyData> Function(AcademyData) notesOf) {
    if (notes.isEmpty) return [Text('No notes are available yet.', style: TextStyle(color: blueGrey))];
    return [
      if (general.isNotEmpty) ...[
        Text('Whole course', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink)),
        const SizedBox(height: 6),
        Card(child: Column(children: [for (final n in general) _NoteRow(note: n, onTap: () => _openNote(n))])),
        const SizedBox(height: 14),
      ],
      for (var i = 0; i < lessons.length; i++)
        if (notesOf(lessons[i]).isNotEmpty) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  SizedBox(width: 96, child: Thumb(url: lessons[i]['thumbnailUrl'] as String?, title: '${i + 1}', radius: 10)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Lesson ${i + 1}', style: TextStyle(fontSize: 11, color: blueGrey, fontWeight: FontWeight.w700)),
                      Text(label(lessons[i], 'title', 'Lesson'), maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
                    ]),
                  ),
                  if (lessons[i]['hasVideo'] == true)
                    IconButton(tooltip: 'Watch this lesson', icon: Icon(Icons.play_circle, color: blue), onPressed: () => _play(lessons, notes, i)),
                ]),
                const Divider(height: 16),
                for (final n in notesOf(lessons[i])) _NoteRow(note: n, onTap: () => _openNote(n)),
              ]),
            ),
          ),
          const SizedBox(height: 10),
        ],
    ];
  }
}

void openNote(BuildContext context, Course course, AcademyData note) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _PdfScreen(title: label(note, 'title', 'PDF notes'), payload: {'courseId': course.id, 'itemId': note['id']}),
    ));

class _LessonCard extends StatelessWidget {
  final int index;
  final AcademyData lesson;
  final List<AcademyData> notes;
  final VoidCallback onPlay;
  final ValueChanged<AcademyData> onNote;
  const _LessonCard({required this.index, required this.lesson, required this.notes, required this.onPlay, required this.onNote});

  @override
  Widget build(BuildContext context) {
    final meta = [label(lesson, 'duration'), if (notes.isNotEmpty) '${notes.length} PDF${notes.length == 1 ? '' : 's'}']
        .where((e) => e.isNotEmpty)
        .join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: onPlay,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              SizedBox(
                width: 120,
                child: Stack(children: [
                  Thumb(url: lesson['thumbnailUrl'] as String?, title: '$index', radius: 10),
                  const Positioned.fill(child: Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 34))),
                  if (lesson['completed'] == true)
                    Positioned(
                      right: 4,
                      top: 4,
                      child: CircleAvatar(radius: 11, backgroundColor: okFg, child: const Icon(Icons.check, size: 15, color: Colors.white)),
                    ),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(lesson['completed'] == true ? 'Lesson $index · Completed' : 'Lesson $index',
                      style: TextStyle(fontSize: 11, color: lesson['completed'] == true ? okFg : blueGrey, fontWeight: FontWeight.w700)),
                  Text(label(lesson, 'title', 'Lesson'),
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
                  if (label(lesson, 'description').isNotEmpty)
                    Text(label(lesson, 'description'), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: blueGrey)),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(meta, style: TextStyle(fontSize: 11, color: blue, fontWeight: FontWeight.w600)),
                  ],
                ]),
              ),
            ]),
          ),
        ),
        if (notes.isNotEmpty)
          Container(
            color: paleBlue,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Column(children: [for (final n in notes) _NoteRow(note: n, onTap: () => onNote(n))]),
          ),
      ]),
    );
  }
}

/// Player preferences, kept on the device.
class PlayerPrefs {
  static const _storage = FlutterSecureStorage();
  static double speed = 1;
  static int seekStep = 10;
  static bool autoRotate = true;
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final all = await _storage.readAll();
      speed = double.tryParse(all['player_speed'] ?? '') ?? speed;
      seekStep = int.tryParse(all['player_seek'] ?? '') ?? seekStep;
      autoRotate = (all['player_autorotate'] ?? 'true') == 'true';
    } catch (_) {}
  }

  static Future<void> save() async {
    try {
      await _storage.write(key: 'player_speed', value: '$speed');
      await _storage.write(key: 'player_seek', value: '$seekStep');
      await _storage.write(key: 'player_autorotate', value: '$autoRotate');
    } catch (_) {}
  }
}

String _clock(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

class _LessonPlayer extends StatefulWidget {
  final Course course;
  final List<AcademyData> lessons;
  final List<AcademyData> notes;
  final int start;

  /// Where the signed video URL comes from. Default: the lesson video
  /// endpoint (enrolled students, or free-preview lessons for anyone).
  final Future<AcademyData> Function(AcademyData lesson)? source;
  const _LessonPlayer({required this.course, required this.lessons, required this.start, this.notes = const [], this.source});
  @override
  State<_LessonPlayer> createState() => _LessonPlayerState();
}

class _LessonPlayerState extends State<_LessonPlayer> {
  late int _index = widget.start;
  VideoPlayerController? _controller;
  Object? _error;
  Timer? _mediaExpiry;
  Route<void>? _fullscreenRoute;
  int _generation = 0;
  static const _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0];
  static const _steps = [5, 10, 15, 30];
  bool _switching = false;
  bool _autoFullscreenBlocked = false;
  String? _flash; // "+10 s" bubble after a double tap
  late final Set<String> _done = {for (final l in widget.lessons) if (l['completed'] == true) '${l['id']}'};
  bool _saving = false;
  String? _autoMarked; // lesson id already auto-completed in this session
  Timer? _flashTimer;
  AcademyData get _lesson => widget.lessons[_index];

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    await PlayerPrefs.load();
    await _applyOrientation();
    await _load();
  }

  /// Auto-rotate on: the page follows the phone, and turning it sideways
  /// opens full screen. Off: the page stays upright.
  Future<void> _applyOrientation() => SystemChrome.setPreferredOrientations(
      PlayerPrefs.autoRotate ? const [] : const [DeviceOrientation.portraitUp]);

  Future<void> _load() async {
    final request = ++_generation;
    _mediaExpiry?.cancel();
    final old = _controller;
    setState(() {
      _controller = null;
      _error = null;
    });
    await old?.dispose();
    VideoPlayerController? next;
    try {
      final result = widget.source != null
          ? await widget.source!(_lesson)
          : await AcademyService.request('video', {'courseId': widget.course.id, 'itemId': _lesson['id']});
      final source = label(result, 'url');
      if (!validMediaUrl(source)) {
        throw const AcademyException('The video address is invalid.');
      }
      if (!mounted || request != _generation) return;
      next = VideoPlayerController.networkUrl(Uri.parse(source));
      await next.initialize();
      try {
        await next.setPlaybackSpeed(PlayerPrefs.speed);
      } catch (_) {
        PlayerPrefs.speed = 1;
      }
      if (!mounted || request != _generation) return;
      unawaited(next.play());
      Analytics.event('video_play', {'course': widget.course.title, 'lesson': label(_lesson, 'title')});
      final expiresAt = result['expiresAt'] as int?;
      if (expiresAt == null) {
        setState(() => _controller = next);
        _controller?.addListener(_watchForEnd);
        next = null;
        return;
      }
      final timeLeft = DateTime.fromMillisecondsSinceEpoch(expiresAt).difference(DateTime.now());
      if (timeLeft <= Duration.zero) {
        throw const AcademyException('This video link has expired. Retry to continue.');
      }
      setState(() => _controller = next);
      _controller?.addListener(_watchForEnd);
      next = null;
      _mediaExpiry = Timer(timeLeft, () async {
        if (!mounted || request != _generation) return;
        await _controller?.pause();
        final fullscreen = _fullscreenRoute;
        if (fullscreen != null && fullscreen.isActive) {
          fullscreen.navigator?.removeRoute(fullscreen);
        }
        if (mounted && request == _generation) unawaited(_load());
      });
    } catch (error) {
      if (mounted && request == _generation) setState(() => _error = error);
    } finally {
      await next?.dispose();
    }
  }

  bool get _canTrack => widget.source == null || widget.lessons.every((l) => l['id'] != 'intro');

  Future<void> _setDone(String id, bool done, {bool quiet = false}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await Api.instance.setProgress(id, done);
      if (!mounted) return;
      setState(() => done ? _done.add(id) : _done.remove(id));
      final allDone = done && widget.lessons.every((l) => _done.contains('${l['id']}'));
      if (allDone) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('🎓 You finished the course! Your certificate is ready.'),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: 'CERTIFICATE',
            onPressed: () async {
              try {
                final cert = await Api.instance.certificate(widget.course.id ?? '');
                final url = Uri.tryParse('${cert['url'] ?? ''}');
                if (url != null) await openExternal(url);
              } catch (error) {
                if (mounted) showAcademyError(context, error);
              }
            },
          ),
        ));
      } else if (!quiet) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(done ? 'Marked as completed ✓' : 'Marked as not completed'), duration: const Duration(seconds: 2)));
      }
    } catch (error) {
      if (mounted && !quiet) showAcademyError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Watching to (nearly) the end marks the lesson completed automatically.
  void _watchForEnd() {
    final c = _controller;
    if (c == null || !_canTrack) return;
    final v = c.value;
    final id = '${_lesson['id']}';
    if (v.duration.inSeconds < 5 || _done.contains(id) || _autoMarked == id) return;
    if (v.position.inMilliseconds >= v.duration.inMilliseconds * .95) {
      _autoMarked = id;
      unawaited(_setDone(id, true));
    }
  }

  Future<void> _navigate(int index) async {
    if (_switching) return;
    setState(() => _switching = true);
    await _controller?.pause();
    if (!mounted) return;
    setState(() => _index = index);
    await _load();
    if (mounted) setState(() => _switching = false);
  }

  @override
  void dispose() {
    _generation++;
    _mediaExpiry?.cancel();
    _flashTimer?.cancel();
    unawaited(_controller?.dispose());
    unawaited(SystemChrome.setPreferredOrientations(const []));
    super.dispose();
  }

  IconData _seekIcon(bool forward) => switch (PlayerPrefs.seekStep) {
        5 => forward ? Icons.forward_5 : Icons.replay_5,
        10 => forward ? Icons.forward_10 : Icons.replay_10,
        30 => forward ? Icons.forward_30 : Icons.replay_30,
        _ => forward ? Icons.fast_forward : Icons.fast_rewind,
      };

  void _doubleTapSeek(VideoPlayerController controller, bool forward) {
    unawaited(_seek(controller, forward ? PlayerPrefs.seekStep : -PlayerPrefs.seekStep));
    _flashTimer?.cancel();
    setState(() => _flash = '${forward ? '+' : '−'}${PlayerPrefs.seekStep} s');
    _flashTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  Widget _video(VideoPlayerController controller, VideoPlayerValue value) => LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTapDown: (d) => _doubleTapSeek(controller, d.localPosition.dx > box.maxWidth / 2),
          onDoubleTap: () {},
          child: Stack(alignment: Alignment.center, children: [
            Center(
              child: AspectRatio(
                aspectRatio: value.aspectRatio,
                child: Stack(fit: StackFit.expand, children: [VideoPlayer(controller), const VideoWatermark()]),
              ),
            ),
            if (value.isBuffering) const CircularProgressIndicator(color: Colors.white),
            if (_flash != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(24)),
                child: Text(_flash!, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              ),
          ]),
        ),
      );

  Widget _controls(VideoPlayerController controller, {bool fullscreen = false}) => ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          if (value.hasError) {
            return _RetryNotice(
              error: const AcademyException('Playback ended or the video link expired.'),
              onRetry: () {
                if (fullscreen) Navigator.of(context).pop();
                unawaited(_load());
              },
            );
          }
          final completed = value.isCompleted;
          final fg = fullscreen ? Colors.white : ink;
          return Column(mainAxisSize: MainAxisSize.min, children: [
            if (fullscreen)
              Flexible(child: Container(color: Colors.black, child: _video(controller, value)))
            else
              AspectRatio(aspectRatio: 16 / 9, child: Container(color: Colors.black, child: _video(controller, value))),
            VideoProgressIndicator(controller,
                allowScrubbing: true,
                padding: const EdgeInsets.only(top: 6, bottom: 2),
                colors: VideoProgressColors(playedColor: blue, bufferedColor: blue.withValues(alpha: .3), backgroundColor: line)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Text(_clock(value.position), style: TextStyle(fontSize: 12, color: fullscreen ? Colors.white70 : blueGrey)),
                const Spacer(),
                Text(_clock(value.duration), style: TextStyle(fontSize: 12, color: fullscreen ? Colors.white70 : blueGrey)),
              ]),
            ),
            IconTheme(
              data: IconThemeData(color: fg),
              child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                IconButton(
                    tooltip: 'Back ${PlayerPrefs.seekStep} seconds',
                    onPressed: () => _seek(controller, -PlayerPrefs.seekStep),
                    icon: Icon(_seekIcon(false))),
                IconButton(
                  tooltip: value.isPlaying ? 'Pause' : 'Play',
                  iconSize: 44,
                  icon: Icon(value.isPlaying ? Icons.pause_circle : Icons.play_circle, color: blue),
                  onPressed: () async {
                    if (value.isPlaying) {
                      await controller.pause();
                    } else {
                      if (completed) await controller.seekTo(Duration.zero);
                      await controller.play();
                    }
                  },
                ),
                IconButton(
                    tooltip: 'Forward ${PlayerPrefs.seekStep} seconds',
                    onPressed: () => _seek(controller, PlayerPrefs.seekStep),
                    icon: Icon(_seekIcon(true))),
                PopupMenuButton<double>(
                  tooltip: 'Playback speed',
                  child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text('${_fmtSpeed(PlayerPrefs.speed)}×', style: TextStyle(fontWeight: FontWeight.w800, color: fg))),
                  itemBuilder: (_) => [
                    for (final speed in _speeds)
                      CheckedPopupMenuItem(
                          value: speed,
                          checked: speed == PlayerPrefs.speed,
                          child: Text(speed == 1 ? 'Normal (1×)' : '${_fmtSpeed(speed)}×')),
                    const PopupMenuDivider(),
                    const PopupMenuItem(value: -1, child: Text('Custom…')),
                  ],
                  onSelected: (speed) async {
                    if (speed < 0) speed = await _customSpeed(context) ?? PlayerPrefs.speed;
                    await _setSpeed(controller, speed);
                  },
                ),
                IconButton(tooltip: 'Player settings', icon: const Icon(Icons.tune), onPressed: () => _settings(context, controller)),
                IconButton(
                  tooltip: fullscreen ? 'Exit full screen' : 'Full screen',
                  icon: Icon(fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
                  onPressed: () => fullscreen ? Navigator.of(context).pop() : unawaited(_fullscreen(controller)),
                ),
              ]),
            ),
          ]);
        },
      );

  Future<void> _settings(BuildContext context, VideoPlayerController controller) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => StatefulBuilder(
          builder: (context, set) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Player settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink)),
                const SizedBox(height: 14),
                Text('Skip back / forward by', style: TextStyle(fontWeight: FontWeight.w700, color: ink)),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: [for (final s in _steps) ButtonSegment(value: s, label: Text('$s s'))],
                  selected: {PlayerPrefs.seekStep},
                  onSelectionChanged: (v) {
                    set(() => PlayerPrefs.seekStep = v.first);
                    setState(() {});
                    unawaited(PlayerPrefs.save());
                  },
                ),
                const SizedBox(height: 6),
                Text('Tip: double-tap the left or right side of the video to skip.', style: TextStyle(fontSize: 12, color: blueGrey)),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-rotate'),
                  subtitle: const Text('Turn the phone sideways for full screen'),
                  value: PlayerPrefs.autoRotate,
                  onChanged: (v) {
                    set(() => PlayerPrefs.autoRotate = v);
                    unawaited(PlayerPrefs.save());
                    unawaited(_applyOrientation());
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.speed, color: blue),
                  title: const Text('Playback speed'),
                  trailing: Text('${_fmtSpeed(PlayerPrefs.speed)}×', style: const TextStyle(fontWeight: FontWeight.w800)),
                  onTap: () async {
                    final v = await _customSpeed(context);
                    if (v != null) {
                      await _setSpeed(controller, v);
                      set(() {});
                    }
                  },
                ),
              ]),
            ),
          ),
        ),
      );

  static String _fmtSpeed(double s) =>
      s == s.roundToDouble() ? s.toStringAsFixed(0) : s.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');

  Future<void> _setSpeed(VideoPlayerController controller, double speed) async {
    speed = (speed * 20).round() / 20; // 0.05 steps
    speed = speed.clamp(0.25, 3.0).toDouble();
    try {
      await controller.setPlaybackSpeed(speed);
      if (mounted) setState(() => PlayerPrefs.speed = speed);
      unawaited(PlayerPrefs.save());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This speed is not supported on this phone.')));
      }
    }
  }

  Future<double?> _customSpeed(BuildContext context) {
    var value = PlayerPrefs.speed;
    return showDialog<double>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: const Text('Playback speed'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${_fmtSpeed(value)}×', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: navy)),
            Slider(
              value: value,
              min: 0.25,
              max: 3,
              divisions: 55,
              label: '${_fmtSpeed(value)}×',
              onChanged: (v) => set(() => value = (v * 20).round() / 20),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('0.25×', style: TextStyle(color: blueGrey, fontSize: 12)),
              Text('3×', style: TextStyle(color: blueGrey, fontSize: 12)),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => set(() => value = 1), child: const Text('Reset')),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, value), child: const Text('Apply')),
          ],
        ),
      ),
    );
  }

  Future<void> _seek(VideoPlayerController controller, int seconds) async {
    final value = controller.value;
    final target = (value.position.inMilliseconds + seconds * 1000).clamp(0, value.duration.inMilliseconds).toInt();
    await controller.seekTo(Duration(milliseconds: target));
  }

  Future<void> _fullscreen(VideoPlayerController controller) async {
    if (_fullscreenRoute != null) return;
    final landscape = controller.value.aspectRatio >= 1;
    final route = MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Theme(
            data: ThemeData.dark(useMaterial3: true),
            child: Center(child: StatefulBuilder(builder: (context, _) => _controls(controller, fullscreen: true))),
          ),
        ),
      ),
    );
    _fullscreenRoute = route;
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations(landscape
        ? const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : const [DeviceOrientation.portraitUp]);
    try {
      if (!mounted || _controller != controller) return;
      await Navigator.of(context).push(route);
    } finally {
      _fullscreenRoute = null;
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      // Back to upright; with auto-rotate on, follow the sensor again shortly
      // (so holding the phone sideways does not bounce straight back).
      _autoFullscreenBlocked = true;
      await SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
      Timer(const Duration(seconds: 2), () {
        if (!mounted) return;
        _autoFullscreenBlocked = false;
        unawaited(_applyOrientation());
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final landscapeNow = MediaQuery.orientationOf(context) == Orientation.landscape;
    if (landscapeNow && PlayerPrefs.autoRotate && controller != null && _fullscreenRoute == null && !_autoFullscreenBlocked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _fullscreenRoute == null && _controller == controller) unawaited(_fullscreen(controller));
      });
    }
    final lessonNotes = widget.notes.where((n) => n['lessonId'] == _lesson['id']).toList();
    final player = _error != null
        ? AspectRatio(aspectRatio: 16 / 9, child: Center(child: _RetryNotice(error: _error, onRetry: _load)))
        : controller == null
            ? AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(color: Colors.black, child: const Center(child: CircularProgressIndicator(color: Colors.white))))
            : _controls(controller);
    return Scaffold(
      appBar: AppBar(title: Text(label(_lesson, 'title', 'Lesson'))),
      body: SafeArea(
        top: false,
        child: ListView(children: [
          readable(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            player,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(widget.course.title, style: TextStyle(color: blue, fontWeight: FontWeight.w700, fontSize: 12)),
                Text(label(_lesson, 'title', 'Lesson'), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: ink)),
                if (label(_lesson, 'description').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(label(_lesson, 'description'), style: TextStyle(color: blueGrey, height: 1.4)),
                ],
                if (_canTrack) ...[
                  const SizedBox(height: 10),
                  _done.contains('${_lesson['id']}')
                      ? FilledButton.tonalIcon(
                          onPressed: _saving ? null : () => _setDone('${_lesson['id']}', false),
                          style: FilledButton.styleFrom(backgroundColor: okBg, foregroundColor: okFg),
                          icon: const Icon(Icons.check_circle),
                          label: const Text('Completed · tap to undo'),
                        )
                      : OutlinedButton.icon(
                          onPressed: _saving ? null : () => _setDone('${_lesson['id']}', true),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Mark as completed'),
                        ),
                ],
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _switching || _index == 0 ? null : () => _navigate(_index - 1),
                      icon: const Icon(Icons.skip_previous),
                      label: const Text('Previous'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _switching || _index + 1 >= widget.lessons.length ? null : () => _navigate(_index + 1),
                      icon: const Icon(Icons.skip_next),
                      label: const Text('Next lesson'),
                    ),
                  ),
                ]),
                if (lessonNotes.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text('Notes for this lesson', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
                  const SizedBox(height: 6),
                  Card(child: Column(children: [
                    for (final n in lessonNotes) _NoteRow(note: n, onTap: () {
                      unawaited(_controller?.pause());
                      openNote(context, widget.course, n);
                    }),
                  ])),
                ],
                if (widget.lessons.length > 1) ...[
                  const SizedBox(height: 18),
                  Text('All lessons', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
                  const SizedBox(height: 6),
                  for (var i = 0; i < widget.lessons.length; i++)
                    Material(
                      color: i == _index ? paleBlue : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: i == _index || _switching ? null : () => _navigate(i),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Row(children: [
                            SizedBox(
                                width: 96,
                                child: Thumb(url: widget.lessons[i]['thumbnailUrl'] as String?, title: '${i + 1}', radius: 8)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(label(widget.lessons[i], 'title', 'Lesson'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontWeight: i == _index ? FontWeight.w800 : FontWeight.w600, color: ink)),
                            ),
                            if (i == _index)
                              Icon(Icons.equalizer, color: blue)
                            else if (_done.contains('${widget.lessons[i]['id']}'))
                              Icon(Icons.check_circle, color: okFg, size: 20),
                          ]),
                        ),
                      ),
                    ),
                ],
              ]),
            ),
          ])),
        ]),
      ),
    );
  }
}

class _PdfScreen extends StatefulWidget {
  final String title;
  final AcademyData payload;
  const _PdfScreen({required this.title, required this.payload});
  @override
  State<_PdfScreen> createState() => _PdfScreenState();
}

class _PdfScreenState extends State<_PdfScreen> {
  static const _pdf = MethodChannel('ac_repairing_academy/pdf');
  static const _maxBytes = 25 * 1024 * 1024;
  late Future<void> _opening = _open();
  Future<MemoryImage?>? _image;
  MemoryImage? _rendered;
  int? _handle;
  int _pages = 0;
  int _page = 0;

  Future<void> _open() async {
    final media = await AcademyService.request('pdf', widget.payload);
    final source = label(media, 'url');
    final uri = Uri.parse(source);
    if (uri.scheme != 'https') {
      throw const AcademyException('The PDF address is invalid.');
    }
    if (!mounted) return;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      final response =
          await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200 || response.contentLength > _maxBytes) {
        throw const AcademyException(
            'This PDF could not be opened or exceeds 25 MB.');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final block in response.timeout(const Duration(seconds: 15))) {
        if (!mounted) return;
        if (bytes.length + block.length > _maxBytes) {
          throw const AcademyException('This PDF exceeds 25 MB.');
        }
        bytes.add(block);
      }
      if (mounted) await _openBytes(bytes.takeBytes());
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _openBytes(Uint8List bytes) async {
    final result = await _pdf.invokeMapMethod<String, int>('open', bytes);
    final handle = result?['id'];
    if (handle == null) {
      throw const AcademyException('Could not open this PDF.');
    }
    if (!mounted) {
      await _pdf.invokeMethod<void>('close', handle);
      return;
    }
    _handle = handle;
    _pages = result!['pages'] ?? 0;
    if (_pages == 0) throw const AcademyException('This PDF has no pages.');
    _showPage(0);
  }

  void _showPage(int page) {
    final previous = _rendered;
    _rendered = null;
    unawaited(previous?.evict());
    setState(() {
      _page = page;
      _image = _renderPage(page);
    });
  }

  Future<MemoryImage?> _renderPage(int page) async {
    final bytes = await _pdf
        .invokeMethod<Uint8List>('page', {'id': _handle, 'page': page});
    if (!mounted || _page != page || bytes == null) return null;
    return _rendered = MemoryImage(bytes);
  }

  @override
  void dispose() {
    unawaited(_rendered?.evict());
    if (_handle != null) unawaited(_pdf.invokeMethod<void>('close', _handle));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: FutureBuilder<void>(
          future: _opening,
          builder: (context, opening) {
            if (opening.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (opening.hasError) {
              return Center(
                  child: _RetryNotice(
                error: opening.error,
                onRetry: () => setState(() => _opening = _open()),
              ));
            }
            return Column(children: [
              Expanded(
                  child: FutureBuilder<MemoryImage?>(
                key: ValueKey(_page),
                future: _image,
                builder: (context, page) {
                  if (page.hasError) {
                    return Center(
                        child: _RetryNotice(
                            error: page.error,
                            onRetry: () => _showPage(_page)));
                  }
                  final image = page.data;
                  if (image == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return InteractiveViewer(
                    minScale: 1,
                    maxScale: 5,
                    child:
                        Center(child: Image(image: image, fit: BoxFit.contain)),
                  );
                },
              )),
              SafeArea(
                  top: false,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                          tooltip: 'Previous page',
                          onPressed:
                              _page > 0 ? () => _showPage(_page - 1) : null,
                          icon: const Icon(Icons.chevron_left)),
                      Text('${_page + 1} / $_pages'),
                      IconButton(
                          tooltip: 'Next page',
                          onPressed: _page + 1 < _pages
                              ? () => _showPage(_page + 1)
                              : null,
                          icon: const Icon(Icons.chevron_right)),
                    ],
                  )),
            ]);
          },
        ),
      );
}

/// "Course completed" banner: gets the certificate and opens its page
/// (printable, shareable, and the link itself proves it is genuine).
class CertificateCard extends StatefulWidget {
  final String courseId;
  final bool issued;
  const CertificateCard({super.key, required this.courseId, required this.issued});
  @override
  State<CertificateCard> createState() => _CertificateCardState();
}

class _CertificateCardState extends State<CertificateCard> {
  bool _busy = false;

  Future<void> _open() async {
    setState(() => _busy = true);
    try {
      final cert = await Api.instance.certificate(widget.courseId);
      final url = Uri.tryParse('${cert['url'] ?? ''}');
      if (url == null || !url.hasScheme) throw const AcademyException('Could not open the certificate.');
      if (!await openExternal(url) && mounted) {
        await Clipboard.setData(ClipboardData(text: url.toString()));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Certificate link copied.')));
        }
      }
    } catch (error) {
      if (mounted) showAcademyError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFFFF4D6), Color(0xFFFCE7A8)]),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFC9A227)),
        ),
        child: Row(children: [
          const Text('🎓', style: TextStyle(fontSize: 34)),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Course completed!', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF5C4300))),
              Text('Your certificate is ready. Open it to save as PDF or share the link.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF6B5410))),
            ]),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _busy ? null : _open,
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF8A6A00)),
            child: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(widget.issued ? 'View' : 'Get it'),
          ),
        ]),
      );
}


/// Anti-piracy watermark drawn over every lesson video: the viewer's email,
/// phone and the current date/time, faint, jumping to a random spot every few
/// seconds. A phone recording of the screen then shows who leaked it.
/// (Screenshots and screen recording on the device itself are blocked by FLAG_SECURE.)
class VideoWatermark extends StatefulWidget {
  const VideoWatermark({super.key});
  @override
  State<VideoWatermark> createState() => _VideoWatermarkState();
}

class _VideoWatermarkState extends State<VideoWatermark> {
  final _random = Random();
  Timer? _timer;
  Alignment _at = const Alignment(-.6, -.5);
  bool _visible = true;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    // Every 4–10 s: move somewhere new; now and then blink out briefly so it
    // cannot be cropped or covered at one fixed place.
    _timer = Timer(Duration(milliseconds: 4000 + _random.nextInt(6000)), () {
      if (!mounted) return;
      setState(() {
        _now = DateTime.now();
        _visible = _random.nextInt(6) != 0;
        _at = Alignment(_random.nextDouble() * 1.7 - .85, _random.nextDouble() * 1.6 - .8);
      });
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final user = Api.instance.session.value;
    if (user == null) return const SizedBox.shrink();
    final id = user.id.length > 6 ? user.id.substring(user.id.length - 6) : user.id;
    final phone = user.phone.isEmpty ? '' : ' · +${user.phone}';
    final t = _now;
    final when = '${_two(t.day)}/${_two(t.month)}/${t.year} ${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) {
          final size = (box.maxWidth / 42).clamp(8.0, 15.0);
          final style = TextStyle(
            color: Colors.white.withValues(alpha: .38),
            fontSize: size,
            fontWeight: FontWeight.w700,
            height: 1.25,
            shadows: const [Shadow(color: Color(0x66000000), blurRadius: 2, offset: Offset(.5, .5))],
          );
          return AnimatedAlign(
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeInOut,
            alignment: _at,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 500),
              opacity: _visible ? 1 : 0,
              child: Text('${user.email}$phone\n$when · ID $id', textAlign: TextAlign.center, style: style),
            ),
          );
        },
      ),
    );
  }
}
