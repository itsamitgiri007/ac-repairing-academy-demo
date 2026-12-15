part of '../main.dart';

const _supportEmail = String.fromEnvironment('ACADEMY_SUPPORT_EMAIL');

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
  Widget build(BuildContext context) => SafeArea(
        child: StreamBuilder<List<Course>>(
          stream: coursesStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                  child: _RetryNotice(error: snapshot.error, onRetry: onRetry));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final courses = snapshot.data!;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(notesOnly ? 'Study notes' : 'My Courses',
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(color: navy, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                if (courses.isEmpty)
                  Text(isAdmin ? 'No courses available.' : _noAssignedCourses),
                for (final course in courses)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: CourseCard(
                      course: course,
                      horizontal: true,
                      onTap: () =>
                          Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => StudentCourseScreen(
                            course: course, notesOnly: notesOnly),
                      )),
                    ),
                  ),
              ],
            );
          },
        ),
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
          Text(error is AcademyException
              ? error.toString()
              : 'Could not load this content.'),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ]),
      );
}

class StudentCourseScreen extends StatefulWidget {
  final Course course;
  final bool notesOnly;
  const StudentCourseScreen(
      {super.key, required this.course, this.notesOnly = false});
  @override
  State<StudentCourseScreen> createState() => _StudentCourseScreenState();
}

class _StudentCourseScreenState extends State<StudentCourseScreen> {
  AcademyData get _course => {'courseId': widget.course.id};
  late Future<AcademyData> _content = _load();

  Future<AcademyData> _load() =>
      AcademyService.request('courseContent', _course);

  Future<void> _play(List<AcademyData> lessons, int index) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _LessonPlayer(
        course: widget.course,
        lessons: lessons,
        start: index,
      ),
    ));
    if (mounted) setState(() => _content = _load());
  }

  void _openNote(AcademyData note) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _PdfScreen(
            title: label(note, 'title', 'PDF notes'),
            payload: {..._course, 'itemId': note['id']}),
      ));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.course.title)),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          if (widget.course.thumbnailUrl?.isNotEmpty == true)
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.network(widget.course.thumbnailUrl!,
                  height: 170,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            ),
          const SizedBox(height: 10),
          Text(widget.course.subtitle,
              style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 6),
          const SizedBox(height: 14),
          FutureBuilder<AcademyData>(
            future: _content,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _RetryNotice(
                    error: snapshot.error,
                    onRetry: () => setState(() => _content = _load()));
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final data = snapshot.data!;
              final lessons = records(data, 'lessons').toList()
                ..sort((a, b) {
                  final order = (int.tryParse(label(a, 'order')) ?? 0)
                      .compareTo(int.tryParse(label(b, 'order')) ?? 0);
                  return order == 0
                      ? label(a, 'title').compareTo(label(b, 'title'))
                      : order;
                });
              final notes = records(data, 'notes');
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!widget.notesOnly && data['enrolled'] == true)
                      Text(
                          '${widget.course.duration} / ${lessons.length} lessons'),
                    if (data['enrolled'] != true)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                            'You no longer have access to this course. Contact the academy if you expected access.'),
                      ),
                    if (!widget.notesOnly) ...[
                      Text('Lessons',
                          style: Theme.of(context).textTheme.titleLarge),
                      if (lessons.isEmpty)
                        const Text('No lessons are available yet.'),
                      for (var index = 0; index < lessons.length; index++)
                        Card(
                            child: ListTile(
                          leading: const Icon(Icons.play_circle_outline,
                              color: blue),
                          title: Text(label(lessons[index], 'title', 'Lesson')),
                          subtitle: Text([
                            label(lessons[index], 'description'),
                            label(lessons[index], 'duration'),
                          ].where((part) => part.isNotEmpty).join(' · ')),
                          onTap: () => _play(lessons, index),
                        )),
                    ],
                    if (data['enrolled'] == true) ...[
                      const SizedBox(height: 12),
                      Text('PDF notes',
                          style: Theme.of(context).textTheme.titleLarge),
                      if (notes.isEmpty)
                        const Text('No notes are available yet.'),
                      for (final note in notes)
                        Card(
                            child: ListTile(
                          leading: const Icon(Icons.picture_as_pdf_outlined,
                              color: blue),
                          title: Text(label(note, 'title', 'PDF notes')),
                          subtitle: Text([
                            label(note, 'description'),
                            for (final lesson in lessons)
                              if (lesson['id'] == note['lessonId'])
                                label(lesson, 'title'),
                          ].where((part) => part.isNotEmpty).join(' · ')),
                          onTap: () => _openNote(note),
                        )),
                    ],
                  ]);
            },
          ),
        ]),
      );
}

class _LessonPlayer extends StatefulWidget {
  final Course course;
  final List<AcademyData> lessons;
  final int start;

  /// Where the signed video URL comes from. Default: the lesson video
  /// endpoint (enrolled students, or free-preview lessons for anyone).
  final Future<AcademyData> Function(AcademyData lesson)? source;
  const _LessonPlayer(
      {required this.course,
      required this.lessons,
      required this.start,
      this.source});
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
  static double _speed = 1; // kept for the whole app session
  static const _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0];
  bool _switching = false;
  AcademyData get _lesson => widget.lessons[_index];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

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
          : await AcademyService.request('video',
              {'courseId': widget.course.id, 'itemId': _lesson['id']});
      final source = label(result, 'url');
      if (!validMediaUrl(source)) {
        throw const AcademyException('The video address is invalid.');
      }
      if (!mounted || request != _generation) return;
      next = VideoPlayerController.networkUrl(Uri.parse(source));
      await next.initialize();
      await next.setPlaybackSpeed(_speed);
      if (!mounted || request != _generation) return;
      unawaited(next.play());
      Analytics.event('video_play', {
        'course': widget.course.title,
        'lesson': label(_lesson, 'title'),
      });
      final expiresAt = result['expiresAt'] as int?;
      if (expiresAt == null) {
        setState(() => _controller = next);
        next = null;
        return;
      }
      final timeLeft = DateTime.fromMillisecondsSinceEpoch(expiresAt)
          .difference(DateTime.now());
      if (timeLeft <= Duration.zero) {
        throw const AcademyException(
            'This video link has expired. Retry to continue.');
      }
      setState(() => _controller = next);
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
    unawaited(_controller?.dispose());
    super.dispose();
  }

  Widget _controls(VideoPlayerController controller,
          {bool fullscreen = false}) =>
      ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          if (value.hasError) {
            return _RetryNotice(
              error: const AcademyException(
                  'Playback ended or the video link expired.'),
              onRetry: () {
                if (fullscreen) Navigator.of(context).pop();
                unawaited(_load());
              },
            );
          }
          final completed = value.isCompleted;
          return Column(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: Center(
                  child: AspectRatio(
                      aspectRatio: value.aspectRatio,
                      child: VideoPlayer(controller))),
            ),
            if (value.isBuffering) const LinearProgressIndicator(),
            VideoProgressIndicator(controller, allowScrubbing: true),
            Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IconButton(
                      tooltip: 'Rewind 10 seconds',
                      onPressed: () => _seek(controller, -10),
                      icon: const Icon(Icons.replay_10)),
                  IconButton(
                    tooltip: value.isPlaying ? 'Pause' : 'Play',
                    icon: Icon(
                        value.isPlaying
                            ? Icons.pause_circle
                            : Icons.play_circle,
                        color: blue),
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
                      tooltip: 'Forward 10 seconds',
                      onPressed: () => _seek(controller, 10),
                      icon: const Icon(Icons.forward_10)),
                  PopupMenuButton<double>(
                    tooltip: 'Playback speed',
                    child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text('${_fmtSpeed(_speed)}×',
                            style: const TextStyle(fontWeight: FontWeight.w700))),
                    itemBuilder: (_) => [
                      for (final speed in _speeds)
                        CheckedPopupMenuItem(
                            value: speed,
                            checked: speed == _speed,
                            child: Text(speed == 1 ? 'Normal (1×)' : '${_fmtSpeed(speed)}×')),
                      const PopupMenuDivider(),
                      const PopupMenuItem(value: -1, child: Text('Custom…')),
                    ],
                    onSelected: (speed) async {
                      if (speed < 0) speed = await _customSpeed(context) ?? _speed;
                      await _setSpeed(controller, speed);
                    },
                  ),
                  IconButton(
                    tooltip: fullscreen ? 'Exit full screen' : 'Full screen',
                    icon: Icon(
                        fullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
                    onPressed: () => fullscreen
                        ? Navigator.of(context).pop()
                        : unawaited(_fullscreen(controller)),
                  ),
                ]),
          ]);
        },
      );

  static String _fmtSpeed(double s) =>
      s == s.roundToDouble() ? s.toStringAsFixed(0) : s.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');

  Future<void> _setSpeed(VideoPlayerController controller, double speed) async {
    speed = (speed * 20).round() / 20; // 0.05 steps
    speed = speed.clamp(0.25, 3.0).toDouble();
    try {
      await controller.setPlaybackSpeed(speed);
      if (mounted) setState(() => _speed = speed);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('This speed is not supported on this phone.')));
      }
    }
  }

  Future<double?> _customSpeed(BuildContext context) {
    var value = _speed;
    return showDialog<double>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: const Text('Playback speed'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${_fmtSpeed(value)}×',
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: navy)),
            Slider(
              value: value,
              min: 0.25,
              max: 3,
              divisions: 55,
              label: '${_fmtSpeed(value)}×',
              onChanged: (v) => set(() => value = (v * 20).round() / 20),
            ),
            const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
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
    final target = (value.position.inMilliseconds + seconds * 1000)
        .clamp(0, value.duration.inMilliseconds)
        .toInt();
    await controller.seekTo(Duration(milliseconds: target));
  }

  Future<void> _fullscreen(VideoPlayerController controller) async {
    if (_fullscreenRoute != null) return;
    final route = MaterialPageRoute<void>(
      builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Theme(
                data: ThemeData.dark(),
                child: Center(child: _controls(controller, fullscreen: true))),
          )),
    );
    _fullscreenRoute = route;
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    try {
      if (!mounted || _controller != controller) return;
      await Navigator.of(context).push(route);
    } finally {
      _fullscreenRoute = null;
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      appBar: AppBar(title: Text(label(_lesson, 'title', 'Lesson'))),
      body: Column(children: [
        Expanded(
            child: _error != null
                ? Center(child: _RetryNotice(error: _error, onRetry: _load))
                : controller == null
                    ? const Center(child: CircularProgressIndicator())
                    : _controls(controller)),
        SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      onPressed: _switching || _index == 0
                          ? null
                          : () => _navigate(_index - 1),
                      icon: const Icon(Icons.skip_previous),
                      label: const Text('Previous'),
                    ),
                    TextButton.icon(
                      onPressed:
                          _switching || _index + 1 >= widget.lessons.length
                              ? null
                              : () => _navigate(_index + 1),
                      icon: const Icon(Icons.skip_next),
                      label: const Text('Next'),
                    ),
                  ]),
            )),
      ]),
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
