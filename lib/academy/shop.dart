part of '../main.dart';

// Course shop: browse/search every live course, course details (intro video,
// demo images, description, policy, curriculum, free previews, price plans),
// pay by UPI (QR / UPI app) and send proof, track payments.
// Razorpay can replace the manual proof step later (see backend CLAUDE.md).

String rupees(Object? n) {
  final v = n is num ? n.round() : int.tryParse('$n') ?? 0;
  final s = v.toString();
  if (s.length <= 3) return '₹$s';
  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final groups = <String>[];
  while (rest.length > 2) {
    groups.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) groups.insert(0, rest);
  return '₹${groups.join(',')},$last3';
}

String planLength(int days) {
  if (days == 0) return 'Lifetime access';
  if (days % 365 == 0) return '${days ~/ 365} year${days > 365 ? 's' : ''}';
  if (days % 30 == 0) return '${days ~/ 30} month${days > 30 ? 's' : ''}';
  return '$days days';
}

/// " + GST" (or " + 6% GST") after a price when the course charges GST on top.
String gstNote(AcademyData course) {
  final g = (course['gstPercent'] as num?)?.toDouble() ?? 0;
  if (g <= 0) return '';
  return ' + ${g == g.roundToDouble() ? g.toStringAsFixed(0) : g}% GST';
}

String shortDate(int ms) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

/// Academy settings (UPI, QR, WhatsApp, support). Reloaded at most every 5 min.
class AcademySettings {
  static AcademyData? _cache;
  static DateTime _at = DateTime.fromMillisecondsSinceEpoch(0);
  static Future<AcademyData> load({bool fresh = false}) async {
    if (!fresh && _cache != null && DateTime.now().difference(_at) < const Duration(minutes: 5)) {
      return _cache!;
    }
    _cache = await Api.instance.call('GET', '/api/v1/settings');
    _at = DateTime.now();
    return _cache!;
  }
}

Widget netImage(String? url, {double? height, double? width, BoxFit fit = BoxFit.cover, IconData icon = Icons.ac_unit}) {
  final fallback = Container(
    height: height,
    width: width,
    color: paleBlue,
    alignment: Alignment.center,
    child: Icon(icon, color: blue, size: 34),
  );
  if (url == null || !validMediaUrl(url)) return fallback;
  return Image.network(url, height: height, width: width, fit: fit, errorBuilder: (_, __, ___) => fallback);
}

// ---------------------------------------------------------------------------
// Explore tab
// ---------------------------------------------------------------------------
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  late Future<List<AcademyData>> _courses = _load();

  Future<List<AcademyData>> _load() async {
    final q = _search.text.trim();
    final out = await Api.instance.call('GET', '/api/v1/catalog${q.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(q)}'}');
    return records(out, 'courses');
  }

  void _reload() => setState(() => _courses = _load());

  @override
  void initState() {
    super.initState();
    Api.instance.contentVersion.addListener(_reload);
  }

  @override
  void dispose() {
    Api.instance.contentVersion.removeListener(_reload);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
          onRefresh: () async {
            _reload();
            await _courses.catchError((_) => <AcademyData>[]);
          },
          child: ListView(padding: const EdgeInsets.all(18), children: [
            Text('Online courses', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: navy)),
            const SizedBox(height: 4),
            Text('Watch the intro and free lessons, then buy the plan that suits you.',
                style: TextStyle(color: blueGrey)),
            const SizedBox(height: 14),
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), _reload);
              },
              onSubmitted: (_) => _reload(),
              decoration: InputDecoration(
                hintText: 'Search courses (e.g. split AC, gas filling)',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          _reload();
                        }),
              ),
            ),
            const SizedBox(height: 16),
            FutureBuilder<List<AcademyData>>(
              future: _courses,
              builder: (context, snap) {
                if (snap.hasError) return _RetryNotice(error: snap.error, onRetry: _reload);
                if (!snap.hasData) {
                  return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
                }
                final list = snap.data!;
                if (list.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_search.text.isEmpty ? 'No courses are available yet.' : 'No course matches “${_search.text}”.',
                        textAlign: TextAlign.center, style: TextStyle(color: blueGrey)),
                  );
                }
                return LayoutBuilder(builder: (context, box) {
                  final cols = box.maxWidth >= 900 ? 3 : (box.maxWidth >= 560 ? 2 : 1);
                  final w = (box.maxWidth - 14 * (cols - 1)) / cols;
                  return Wrap(spacing: 14, runSpacing: 14, children: [
                    for (final c in list) SizedBox(width: w, child: ShopTile(course: c, onChanged: _reload)),
                  ]);
                });
              },
            ),
          ]),
      );
}

/// A course in the shop: thumbnail, title, lessons, price or "coming soon".
class ShopTile extends StatelessWidget {
  final AcademyData course;
  final VoidCallback onChanged;
  const ShopTile({super.key, required this.course, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final enrolled = course['enrolled'] == true;
    final pending = course['pendingPayment'] == true;
    final priceFrom = course['priceFrom'];
    final plans = records(course, 'plans');
    final orig = plans.isEmpty ? 0 : plans.map((p) => _catalogueNumber(p['originalPrice'])).reduce(max);
    final lessons = _catalogueNumber(course['lessons']);
    final soon = _catalogueNumber(course['comingSoon']);
    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CourseDetailScreen(courseId: label(course, 'id'))));
          onChanged();
        },
        child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Stack(children: [
              Thumb(url: course['thumbnailUrl'] as String?, title: label(course, 'title'), radius: 0),
              if (course['hasIntro'] == true)
                Positioned(left: 8, bottom: 8, child: _badge(Icons.play_circle_fill, 'Intro', Colors.black54, Colors.white)),
              if (enrolled || pending)
                Positioned(
                  right: 8,
                  top: 8,
                  child: _badge(enrolled ? Icons.check_circle : Icons.hourglass_top, enrolled ? 'Enrolled' : 'In review',
                      enrolled ? okBg : warnBg, enrolled ? okFg : warnFg),
                )
              else if (lessons == 0 && soon > 0)
                Positioned(right: 8, top: 8, child: _badge(Icons.schedule, 'Coming soon', warnBg, warnFg)),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label(course, 'title'),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: ink)),
                const SizedBox(height: 6),
                if (enrolled && course['completedLessons'] is num && lessons > 0)
                  ProgressLine(done: (course['completedLessons'] as num).toInt(), total: lessons, compact: true)
                else
                Row(children: [
                  Icon(Icons.play_circle_outline, size: 15, color: blue),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                        soon > 0 ? '$lessons ready · $soon coming' : '$lessons lesson${lessons == 1 ? '' : 's'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: blueGrey, fontSize: 12)),
                  ),
                  const SizedBox(width: 6),
                  if (priceFrom != null) ...[
                    if (orig > _catalogueNumber(priceFrom))
                      Text(rupees(orig), style: TextStyle(color: blueGrey, decoration: TextDecoration.lineThrough, fontSize: 11)),
                    const SizedBox(width: 5),
                    Text('${plans.length > 1 ? 'from ' : ''}${rupees(priceFrom)}${gstNote(course)}',
                        style: TextStyle(fontWeight: FontWeight.w800, color: okFg, fontSize: 14)),
                  ],
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  static Widget _badge(IconData icon, String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700)),
        ]),
      );
}

// ---------------------------------------------------------------------------
// Course detail
// ---------------------------------------------------------------------------
class CourseDetailScreen extends StatefulWidget {
  final String courseId;
  const CourseDetailScreen({super.key, required this.courseId});
  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen> {
  late Future<AcademyData> _data = _load();
  Future<AcademyData> _load() => Api.instance.call('GET', '/api/v1/catalog/${widget.courseId}');
  void _reload() => setState(() => _data = _load());

  Course _asCourse(AcademyData c) => Course.fromData(label(c, 'id'), c);

  Future<void> _playIntro(AcademyData c) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _LessonPlayer(
          course: _asCourse(c),
          lessons: [
            {'id': 'intro', 'title': 'Intro: ${label(c, 'title')}'}
          ],
          start: 0,
          source: (_) => Api.instance.call('GET', '/api/v1/catalog/${widget.courseId}/intro'),
        ),
      ));

  Future<void> _playPreview(AcademyData c, List<AcademyData> previews, int index) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _LessonPlayer(course: _asCourse(c), lessons: previews, start: index),
      ));

  void _showImage(List<AcademyData> gallery, int index) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
          body: PageView(
            controller: PageController(initialPage: index),
            children: [
              for (final g in gallery)
                InteractiveViewer(maxScale: 5, child: Center(child: netImage(g['url'] as String?, fit: BoxFit.contain))),
            ],
          ),
        ),
      ));

  Future<void> _buy(AcademyData c, AcademyData plan) async {
    Analytics.event('begin_checkout', {'course': label(c, 'title'), 'plan': label(plan, 'name'), 'value': _catalogueNumber(plan['price'])});
    final sent = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PayScreen(course: c, plan: plan)));
    if (sent == true) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Course details')),
        body: FutureBuilder<AcademyData>(
          future: _data,
          builder: (context, snap) {
            if (snap.hasError) return Center(child: _RetryNotice(error: snap.error, onRetry: _reload));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final c = snap.data!['course'] as AcademyData;
            final (curriculum, groups) = groupByChapter(records(snap.data!, 'chapters'), records(snap.data!, 'curriculum'));
            final previews = curriculum.where((l) => l['preview'] == true && l['hasVideo'] == true).toList();
            final gallery = records(c, 'gallery');
            final plans = records(c, 'plans');
            final enrolled = c['enrolled'] == true;
            final pending = c['pendingPayment'] == true;
            final notes = _catalogueNumber(snap.data!['notes']);
            return ListView(padding: const EdgeInsets.only(bottom: 30), children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(fit: StackFit.expand, children: [
                  netImage(c['thumbnailUrl'] as String?),
                  if (c['hasIntro'] == true)
                    Material(
                      color: Colors.black26,
                      child: InkWell(
                        onTap: () => _playIntro(c),
                        child: const Center(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.play_circle_fill, color: Colors.white, size: 64),
                            Text('Watch intro', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label(c, 'title'), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: navy)),
                  if (label(c, 'subtitle').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(label(c, 'subtitle'), style: TextStyle(color: blueGrey, fontSize: 15)),
                  ],
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    _pill(Icons.play_circle_outline, '${curriculum.where((l) => l['comingSoon'] != true).length} lessons'),
                    if (curriculum.any((l) => l['comingSoon'] == true))
                      _pill(Icons.schedule, '${curriculum.where((l) => l['comingSoon'] == true).length} coming soon'),
                    if (notes > 0) _pill(Icons.picture_as_pdf_outlined, '$notes PDF notes'),
                    if (label(c, 'duration').isNotEmpty) _pill(Icons.schedule, label(c, 'duration')),
                    if (previews.isNotEmpty) _pill(Icons.visibility_outlined, '${previews.length} free preview${previews.length > 1 ? 's' : ''}'),
                  ]),
                  const SizedBox(height: 18),
                  if (enrolled)
                    _banner(Icons.check_circle, okFg, okBg,
                        c['accessExpiresAt'] is int
                            ? 'You are enrolled until ${shortDate((c['accessExpiresAt'] as int) - 1)}.'
                            : 'You are enrolled (lifetime access).',
                        action: TextButton(
                            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                                builder: (_) => StudentCourseScreen(course: _asCourse(c)))),
                            child: const Text('Open course')))
                  else if (pending)
                    _banner(Icons.hourglass_top, warnFg, warnBg,
                        'Your payment is being verified. You will get access as soon as the academy approves it.',
                        action: TextButton(
                            onPressed: () => Navigator.of(context)
                                .push(MaterialPageRoute<void>(builder: (_) => const MyPaymentsScreen())),
                            child: const Text('View'))),
                  if (gallery.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _heading('Inside the course'),
                    SizedBox(
                      height: 120,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: gallery.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, i) => GestureDetector(
                          onTap: () => _showImage(gallery, i),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: netImage(gallery[i]['url'] as String?, width: 160, height: 120)),
                        ),
                      ),
                    ),
                  ],
                  if (label(c, 'description').isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _heading('About this course'),
                    Text(label(c, 'description'), style: const TextStyle(height: 1.45)),
                  ],
                  if (!enrolled && plans.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _heading('Choose your plan'),
                    for (final p in plans) _PlanTile(plan: p, disabled: pending, onBuy: () => _buy(c, p), gst: gstNote(c)),
                  ],
                  if (!enrolled && plans.isEmpty) ...[
                    const SizedBox(height: 18),
                    Text('This course is not on sale yet. Contact the academy for details.',
                        style: TextStyle(color: blueGrey)),
                  ],
                  const SizedBox(height: 20),
                  _heading('Curriculum'),
                  if (curriculum.isEmpty) Text('Lessons are being added.', style: TextStyle(color: blueGrey)),
                  for (final g in groups) ...[
                    if (g.chapter != null) ChapterHeader(chapter: g.chapter!, lessons: g.count),
                  for (var i = g.start; i < g.start + g.count; i++)
                    _CurriculumTile(
                      index: i + 1,
                      lesson: curriculum[i],
                      onPlay: enrolled
                          ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StudentCourseScreen(course: _asCourse(c))))
                          : curriculum[i]['preview'] == true && curriculum[i]['hasVideo'] == true
                              ? () => _playPreview(c, previews, previews.indexOf(curriculum[i]))
                              : null,
                      locked: !enrolled && curriculum[i]['preview'] != true && curriculum[i]['comingSoon'] != true,
                    ),
                  ],
                  if (label(c, 'policy').isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _heading('Policy'),
                    Text(label(c, 'policy'), style: TextStyle(height: 1.45, color: ink)),
                  ],
                  const SizedBox(height: 20),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => NewTicketScreen(subject: 'Question about ${label(c, 'title')}'))),
                    icon: const Icon(Icons.support_agent),
                    label: const Text('Ask a question about this course'),
                  ),
                ]),
              ),
            ]);
          },
        ),
      );

  Widget _pill(IconData icon, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: paleBlue, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: blue),
          const SizedBox(width: 5),
          Text(text, style: TextStyle(fontSize: 12, color: navy, fontWeight: FontWeight.w600)),
        ]),
      );

  Widget _heading(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink)),
      );

  Widget _banner(IconData icon, Color fg, Color bg, String text, {Widget? action}) => Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(icon, color: fg),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w600))),
          if (action != null) action,
        ]),
      );
}

class _PlanTile extends StatelessWidget {
  final AcademyData plan;
  final bool disabled;
  final VoidCallback onBuy;
  final String gst;
  const _PlanTile({required this.plan, required this.disabled, required this.onBuy, this.gst = ''});
  @override
  Widget build(BuildContext context) {
    final price = _catalogueNumber(plan['price']);
    final orig = _catalogueNumber(plan['originalPrice']);
    final days = _catalogueNumber(plan['days']);
    final name = label(plan, 'name');
    final length = planLength(days);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: days == 0 ? blue : line, width: days == 0 ? 1.5 : 1)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ink)),
            if (name.toLowerCase() != length.toLowerCase() && !(days == 0 && name.toLowerCase() == 'lifetime'))
              Text(length, style: TextStyle(color: blueGrey, fontSize: 12)),
            const SizedBox(height: 4),
            Row(children: [
              Text(rupees(price), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: okFg)),
              if (gst.isNotEmpty) Text(gst, style: TextStyle(color: blueGrey, fontSize: 12)),
              if (orig > price) ...[
                const SizedBox(width: 8),
                Text(rupees(orig), style: TextStyle(color: blueGrey, decoration: TextDecoration.lineThrough)),
                const SizedBox(width: 6),
                Text('${((orig - price) * 100 / orig).round()}% off',
                    style: TextStyle(color: blue, fontWeight: FontWeight.w700, fontSize: 12)),
              ],
            ]),
          ]),
        ),
        FilledButton(onPressed: disabled ? null : onBuy, child: const Text('Buy')),
      ]),
    );
  }
}

class _CurriculumTile extends StatelessWidget {
  final int index;
  final AcademyData lesson;
  final VoidCallback? onPlay;
  final bool locked;
  const _CurriculumTile({required this.index, required this.lesson, this.onPlay, required this.locked});
  @override
  Widget build(BuildContext context) {
    final soon = lesson['comingSoon'] == true;
    final free = lesson['preview'] == true && onPlay != null && !soon;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Opacity(
      opacity: soon ? .65 : 1,
      child: Material(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: soon ? null : onPlay,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: line)),
            child: Row(children: [
              SizedBox(
                width: 104,
                child: Stack(children: [
                  Thumb(url: lesson['thumbnailUrl'] as String?, title: '$index', radius: 10),
                  if (!soon && !locked)
                    const Positioned.fill(child: Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 30))),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label(lesson, 'title'), maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: ink)),
                  if (label(lesson, 'duration').isNotEmpty)
                    Text(label(lesson, 'duration'), style: TextStyle(color: blueGrey, fontSize: 12)),
                  const SizedBox(height: 4),
                  if (soon)
                    Text('Coming soon', style: TextStyle(color: warnFg, fontSize: 12, fontWeight: FontWeight.w700))
                  else if (free)
                    Text('Free preview · tap to watch', style: TextStyle(color: okFg, fontSize: 12, fontWeight: FontWeight.w700)),
                ]),
              ),
              Icon(soon ? Icons.schedule : locked ? Icons.lock_outline : Icons.play_circle_outline,
                  color: soon || locked ? blueGrey : blue, size: 22),
            ]),
          ),
        ),
      ),
    ));
  }
}

// ---------------------------------------------------------------------------
// Pay by UPI and send proof
// ---------------------------------------------------------------------------
class PayScreen extends StatefulWidget {
  final AcademyData course, plan;
  const PayScreen({super.key, required this.course, required this.plan});
  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  late final Future<AcademyData> _settings = AcademySettings.load(fresh: true);
  final _ref = TextEditingController();
  final _note = TextEditingController();
  final _couponCtl = TextEditingController();
  late final Future<List<AcademyData>> _offers = Api.instance
      .call('GET', '/api/v1/coupons')
      .then((o) => records(o, 'coupons'))
      .catchError((_) => <AcademyData>[]);
  AcademyData? _quote;
  String _coupon = '';
  bool _checking = false;
  File? _proof;
  double? _progress;

  int get _price => _catalogueNumber(widget.plan['price']);
  double get _gstPct => (widget.course['gstPercent'] as num?)?.toDouble() ?? 0;

  /// What the student pays: the server's quote, or price + GST until it arrives.
  int get _amount => _quote != null ? _catalogueNumber(_quote!['total']) : _price + (_price * _gstPct / 100).round();

  @override
  void initState() {
    super.initState();
    _loadQuote('');
  }

  Future<void> _loadQuote(String code) async {
    setState(() => _checking = true);
    try {
      final q = await Api.instance.call('POST', '/api/v1/payments/quote', body: {
        'courseId': label(widget.course, 'id'),
        'planId': label(widget.plan, 'id'),
        if (code.isNotEmpty) 'coupon': code,
      });
      if (!mounted) return;
      setState(() {
        _quote = q;
        _coupon = code;
      });
      if (code.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Coupon $code applied: ${q['couponPercent']}% off')));
      }
    } catch (e) {
      if (mounted && code.isNotEmpty) showAcademyError(context, e);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _applyCoupon([String? code]) {
    final c = (code ?? _couponCtl.text).trim().toUpperCase();
    if (code != null) _couponCtl.text = c;
    FocusScope.of(context).unfocus();
    if (c.isEmpty) return;
    _loadQuote(c);
  }

  void _removeCoupon() {
    _couponCtl.clear();
    _loadQuote('');
  }

  Widget _couponBox() => FutureBuilder<List<AcademyData>>(
        future: _offers,
        builder: (context, snap) {
          final offers = snap.data ?? const <AcademyData>[];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_coupon.isEmpty)
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _couponCtl,
                    textCapitalization: TextCapitalization.characters,
                    onSubmitted: (_) => _applyCoupon(),
                    decoration: const InputDecoration(labelText: 'Coupon code', prefixIcon: Icon(Icons.local_offer_outlined)),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(onPressed: _checking ? null : () => _applyCoupon(), child: const Text('Apply')),
              ])
            else
              Container(
                padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                decoration: BoxDecoration(color: okBg, borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Icon(Icons.check_circle, color: okFg),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('$_coupon applied · ${_quote?['couponPercent'] ?? ''}% off',
                        style: TextStyle(color: okFg, fontWeight: FontWeight.w700)),
                  ),
                  TextButton(onPressed: _checking ? null : _removeCoupon, child: const Text('Remove')),
                ]),
              ),
            if (_coupon.isEmpty && offers.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (final o in offers)
                  ActionChip(
                    avatar: const Icon(Icons.local_offer, size: 16),
                    label: Text('${label(o, 'code')} · ${o['percent']}% off'),
                    onPressed: _checking ? null : () => _applyCoupon(label(o, 'code')),
                  ),
              ]),
            ],
          ]);
        },
      );

  Widget _breakdown() {
    final q = _quote;
    final discount = _catalogueNumber(q?['discount']);
    final gst = q != null ? _catalogueNumber(q['gst']) : (_price * _gstPct / 100).round();
    final pct = q != null ? (q['gstPercent'] as num?)?.toDouble() ?? 0 : _gstPct;
    String pctText(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
    Widget row(String a, String b, {bool bold = false, Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(a, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.normal))),
            Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: bold ? 18 : 14, color: color ?? ink)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
      child: Column(children: [
        row('Course price', rupees(_price)),
        if (discount > 0) row('Coupon discount ($_coupon)', '− ${rupees(discount)}', color: okFg),
        if (gst > 0) row('GST (${pctText(pct)}%)', '+ ${rupees(gst)}'),
        const Divider(height: 14),
        row('Total to pay', rupees(_amount), bold: true, color: navy),
        if (_checking) const LinearProgressIndicator(minHeight: 2),
      ]),
    );
  }
  String get _title => label(widget.course, 'title');

  @override
  void dispose() {
    _ref.dispose();
    _note.dispose();
    _couponCtl.dispose();
    super.dispose();
  }

  Future<void> _openUpi(AcademyData s) async {
    final uri = Uri(scheme: 'upi', host: 'pay', queryParameters: {
      'pa': label(s, 'upiId'),
      if (label(s, 'payeeName').isNotEmpty) 'pn': label(s, 'payeeName'),
      'am': '$_amount.00',
      'cu': 'INR',
      'tn': 'Course: $_title'.substring(0, min(60, 'Course: $_title'.length)),
    });
    if (!await openExternal(uri) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No UPI app found. Scan the QR from another phone, or pay to the UPI ID.')));
    }
  }

  Future<void> _pickProof() async {
    final res = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf']);
    final path = res?.path;
    if (path == null) return;
    final f = File(path);
    if (await f.length() > 5 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The screenshot must be smaller than 5 MB.')));
      }
      return;
    }
    setState(() => _proof = f);
  }

  Future<void> _submit() async {
    final ref = _ref.text.trim().replaceAll(' ', '');
    if (!RegExp(r'^[A-Za-z0-9\-]{6,40}$').hasMatch(ref)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enter the UPI reference / UTR number (12 digits in most UPI apps).')));
      return;
    }
    if (_proof == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Attach the payment screenshot.')));
      return;
    }
    setState(() => _progress = 0);
    try {
      final uploadId = await Api.instance.upload(_proof!, 'attachment', contentTypeFor(_proof!.path),
          onProgress: (p) => mounted ? setState(() => _progress = p) : null);
      await Api.instance.call('POST', '/api/v1/payments', body: {
        'courseId': label(widget.course, 'id'),
        'planId': label(widget.plan, 'id'),
        'upiRef': ref,
        'note': _note.text.trim(),
        'proofUploadId': uploadId,
        if (_coupon.isNotEmpty) 'coupon': _coupon,
      });
      Analytics.event('payment_proof_sent', {'course': _title, 'value': _amount});
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: Colors.green, size: 48),
          title: const Text('Payment sent for verification'),
          content: const Text('The academy will check the payment and unlock the course, usually within a few hours. '
              'You can see the status in Profile → My payments.'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _progress = null);
        showAcademyError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Pay by UPI')),
        body: FutureBuilder<AcademyData>(
          future: _settings,
          builder: (context, snap) {
            if (snap.hasError) return Center(child: _RetryNotice(error: snap.error, onRetry: () => setState(() {})));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final s = snap.data!;
            final upi = label(s, 'upiId');
            final wa = label(s, 'whatsapp');
            return ListView(padding: const EdgeInsets.all(18), children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: paleBlue, borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_title, style: TextStyle(fontWeight: FontWeight.w800, color: navy)),
                      Text('${label(widget.plan, 'name')} · ${planLength(_catalogueNumber(widget.plan['days']))}',
                          style: TextStyle(color: blueGrey, fontSize: 12)),
                    ]),
                  ),
                  Text(rupees(_amount), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: navy)),
                ]),
              ),
              const SizedBox(height: 12),
              _couponBox(),
              const SizedBox(height: 12),
              _breakdown(),
              const SizedBox(height: 12),
              const ComingSoonTile(
                icon: Icons.credit_card,
                title: 'Instant online payment (Razorpay)',
                text: 'Cards, net banking and UPI apps with instant course access. Coming soon. For now, pay by UPI below.',
              ),
              const SizedBox(height: 18),
              Text('1. Pay the exact amount', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink)),
              const SizedBox(height: 10),
              if (upi.isEmpty && s['qrUrl'] == null)
                const Text('Online payment is not set up yet. Contact the academy on WhatsApp.', style: TextStyle(color: Colors.red))
              else ...[
                if (s['qrUrl'] is String)
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
                      child: netImage(s['qrUrl'] as String, width: 230, height: 230, fit: BoxFit.contain, icon: Icons.qr_code_2),
                    ),
                  ),
                const SizedBox(height: 6),
                Center(child: Text('Scan with GPay, PhonePe, Paytm or any UPI app', style: TextStyle(color: blueGrey, fontSize: 12))),
                if (upi.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _openUpi(s),
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                    label: Text('Pay ${rupees(_amount)} with a UPI app'),
                  ),
                  const SizedBox(height: 6),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: SelectableText(upi, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(label(s, 'payeeName').isEmpty ? 'UPI ID' : 'UPI ID · ${label(s, 'payeeName')}'),
                    trailing: IconButton(
                      tooltip: 'Copy UPI ID',
                      icon: const Icon(Icons.copy),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: upi));
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('UPI ID copied')));
                      },
                    ),
                  ),
                ],
                if (label(s, 'paymentNote').isNotEmpty)
                  Text(label(s, 'paymentNote'), style: TextStyle(color: blueGrey)),
              ],
              const SizedBox(height: 18),
              Text('2. Send the payment details', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink)),
              const SizedBox(height: 10),
              TextField(
                controller: _ref,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                    labelText: 'UPI reference / UTR number',
                    helperText: 'Shown in your UPI app after paying (usually 12 digits)',
                    prefixIcon: Icon(Icons.tag)),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _progress != null ? null : _pickProof,
                icon: Icon(_proof == null ? Icons.add_photo_alternate_outlined : Icons.check_circle, color: _proof == null ? null : Colors.green),
                label: Text(_proof == null ? 'Attach payment screenshot' : _proof!.uri.pathSegments.last, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                maxLength: 500,
                decoration: const InputDecoration(labelText: 'Note (optional)', hintText: 'e.g. paid from my father’s account'),
              ),
              if (_progress != null) ...[
                LinearProgressIndicator(value: _progress),
                const SizedBox(height: 8),
              ],
              FilledButton(
                onPressed: _progress != null || _checking ? null : _submit,
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                child: const Text('I have paid – send for verification', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              if (wa.isNotEmpty) ...[
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () {
                    final u = Api.instance.session.value;
                    openExternal(whatsappUri(wa,
                        'Hello, I paid ${rupees(_amount)} for "$_title" (${label(widget.plan, 'name')}).\n'
                        'Name: ${u?.name ?? ''}\nEmail: ${u?.email ?? ''}\nUPI ref: ${_ref.text.trim()}\n'
                        'I am attaching the screenshot.'));
                  },
                  icon: const Icon(Icons.chat_outlined, color: Color(0xFF25D366)),
                  label: const Text('Or send the screenshot on WhatsApp'),
                ),
              ],
              const SizedBox(height: 8),
              Text('Access is given after the academy confirms the payment. If anything goes wrong, use Help & support.',
                  textAlign: TextAlign.center, style: TextStyle(color: blueGrey, fontSize: 12)),
            ]);
          },
        ),
      );
}

String contentTypeFor(String path) {
  final ext = path.split('.').last.toLowerCase();
  return switch (ext) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'pdf' => 'application/pdf',
    'mp4' => 'video/mp4',
    'webm' => 'video/webm',
    'mov' => 'video/quicktime',
    'mkv' => 'video/x-matroska',
    'apk' => 'application/vnd.android.package-archive',
    _ => 'application/octet-stream',
  };
}

// ---------------------------------------------------------------------------
// Payments list. Students see their own; admins (admin: true) verify them.
// ---------------------------------------------------------------------------
class MyPaymentsScreen extends StatefulWidget {
  final bool admin;
  const MyPaymentsScreen({super.key, this.admin = false});
  @override
  State<MyPaymentsScreen> createState() => _MyPaymentsScreenState();
}

class _MyPaymentsScreenState extends State<MyPaymentsScreen> {
  String _status = 'pending';
  late Future<List<AcademyData>> _list = _load();

  Future<List<AcademyData>> _load() async {
    final out = await Api.instance.call(
        'GET', widget.admin ? '/api/v1/admin/payments?status=$_status' : '/api/v1/payments');
    return records(out, 'payments');
  }

  void _reload() => setState(() => _list = _load());

  Future<void> _approve(AcademyData p) async {
    final ok = await confirmAcademyAction(context, 'Approve payment?',
        'Check that ${rupees(p['amount'])} with UPI ref ${p['upiRef']} reached your account. '
        'The student then gets “${p['courseTitle']}” for ${planLength(_catalogueNumber((p['plan'] as AcademyData)['days'])).toLowerCase()}.');
    if (!ok || !mounted) return;
    try {
      await _admin('POST', '/api/v1/admin/payments/${p['id']}/approve');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Approved: access granted')));
    } catch (e) {
      if (mounted) showAcademyError(context, e);
    }
    _reload();
  }

  Future<void> _reject(AcademyData p) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject payment'),
        content: TextField(
            controller: reason,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Reason (the student sees this)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Reject')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _admin('POST', '/api/v1/admin/payments/${p['id']}/reject', {'reason': reason.text.trim()});
    } catch (e) {
      if (mounted) showAcademyError(context, e);
    }
    _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.admin ? 'Payments to verify' : 'My payments')),
        body: Column(children: [
          if (widget.admin)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'pending', label: Text('To verify')),
                  ButtonSegment(value: 'approved', label: Text('Approved')),
                  ButtonSegment(value: 'rejected', label: Text('Rejected')),
                ],
                selected: {_status},
                onSelectionChanged: (s) {
                  _status = s.first;
                  _reload();
                },
              ),
            ),
          Expanded(
            child: FutureBuilder<List<AcademyData>>(
              future: _list,
              builder: (context, snap) {
                if (snap.hasError) return Center(child: _RetryNotice(error: snap.error, onRetry: _reload));
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final list = snap.data!;
                if (list.isEmpty) {
                  return Center(
                      child: Text(widget.admin ? 'Nothing here.' : 'You have not sent any payments yet.',
                          style: TextStyle(color: blueGrey)));
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView(padding: const EdgeInsets.all(14), children: [for (final p in list) _paymentCard(p)]),
                );
              },
            ),
          ),
        ]),
      );

  Widget _paymentCard(AcademyData p) {
    final plan = p['plan'] as AcademyData? ?? const {};
    final status = label(p, 'status');
    final (text, fg, bg) = switch (status) {
      'approved' => ('Approved', okFg, okBg),
      'rejected' => ('Rejected', Colors.red.shade800, errBg),
      _ => (widget.admin ? 'To verify' : 'Being verified', warnFg, warnBg),
    };
    final student = p['student'] as AcademyData?;
    final proof = p['proofUrl'] as String?;
    return Card(
      elevation: 0,
      color: surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: line)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(rupees(p['amount']), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: navy)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
              child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ]),
          const SizedBox(height: 4),
          Text('${p['courseTitle']} · ${label(plan, 'name')}', style: const TextStyle(fontWeight: FontWeight.w600)),
          if (_catalogueNumber(p['discount']) > 0 || _catalogueNumber(p['gst']) > 0)
            Text(
                [
                  'Price ${rupees(p['price'])}',
                  if (_catalogueNumber(p['discount']) > 0) '− ${rupees(p['discount'])} (${p['coupon']})',
                  if (_catalogueNumber(p['gst']) > 0) '+ GST ${rupees(p['gst'])}',
                ].join(' '),
                style: TextStyle(color: blueGrey, fontSize: 12)),
          if (student != null)
            Text('${student['name']} · ${student['email']}${'${student['phone'] ?? ''}'.isEmpty ? '' : ' · +${student['phone']}'}',
                style: TextStyle(color: blueGrey, fontSize: 12)),
          Text('UPI ref ${p['upiRef']} · ${shortDate(p['createdAt'] as int)}', style: TextStyle(color: blueGrey, fontSize: 12)),
          if (label(p, 'note').isNotEmpty) Text('“${p['note']}”', style: TextStyle(color: blueGrey, fontSize: 12)),
          if (status == 'rejected' && label(p, 'reason').isNotEmpty)
            Text('Reason: ${p['reason']}', style: TextStyle(color: Colors.red.shade800)),
          if (status == 'approved')
            Text(p['accessTill'] is int ? 'Access until ${shortDate(p['accessTill'] as int)}' : 'Lifetime access',
                style: TextStyle(color: okFg, fontSize: 12)),
          if (widget.admin && proof != null && validMediaUrl(proof)) ...[
            const SizedBox(height: 8),
            if (Uri.parse(proof).path.toLowerCase().endsWith('.pdf'))
              TextButton.icon(onPressed: () => openExternal(Uri.parse(proof)), icon: const Icon(Icons.picture_as_pdf), label: const Text('Open PDF proof'))
            else
              GestureDetector(
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                        backgroundColor: Colors.black,
                        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
                        body: InteractiveViewer(maxScale: 6, child: Center(child: Image.network(proof)))))),
                child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(proof, height: 160, fit: BoxFit.cover)),
              ),
          ],
          if (widget.admin && status == 'pending') ...[
            const SizedBox(height: 10),
            Row(children: [
              FilledButton(onPressed: () => _approve(p), child: const Text('Approve')),
              const SizedBox(width: 10),
              OutlinedButton(
                  onPressed: () => _reject(p),
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
                  child: const Text('Reject')),
              const Spacer(),
              if (student != null && '${student['phone'] ?? ''}'.isNotEmpty)
                IconButton(
                    tooltip: 'WhatsApp the student',
                    onPressed: () => openExternal(whatsappUri('${student['phone']}', 'Hello ${student['name']}, about your payment for ${p['courseTitle']}: ')),
                    icon: const Icon(Icons.chat_outlined, color: Color(0xFF25D366))),
            ]),
          ],
        ]),
      ),
    );
  }
}
