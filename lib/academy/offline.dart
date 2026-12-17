part of '../main.dart';

// Offline (classroom) training: home banner, information page (intro, centre
// video tour, photos, programme, courses + batches, fees, stay and food),
// admission form, UPI payment with proof, admission status and receipt.
// Everything comes from GET /api/v1/offline and is managed in the web portal
// (Offline training / Admissions). Any signed-in user can apply; no online
// course is needed.

class OfflineData {
  static Future<AcademyData>? _cache;
  static Future<AcademyData> load({bool fresh = false}) {
    if (fresh || _cache == null) {
      _cache = Api.instance.call('GET', '/api/v1/offline');
      _cache!.catchError((_) {
        _cache = null;
        return <String, dynamic>{};
      });
    }
    return _cache!;
  }
}

String admissionStatusText(String s) => switch (s) {
      'awaiting_payment' => 'Payment pending',
      'verifying' => 'Payment being verified',
      'submitted' => 'Application received',
      'confirmed' => 'Admission confirmed',
      'rejected' => 'Not approved',
      'cancelled' => 'Cancelled',
      _ => s,
    };

(Color, Color) _admissionColors(String s) => switch (s) {
      'confirmed' => (okBg, okFg),
      'rejected' || 'cancelled' => (errBg, Colors.red),
      _ => (warnBg, warnFg),
    };

/// "Want to Join Offline Classes?" card on the home page (hidden when the
/// academy has switched offline admissions off).
class OfflineBanner extends StatefulWidget {
  const OfflineBanner({super.key});
  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  late Future<AcademyData> _data = OfflineData.load();

  void _reload() => setState(() => _data = OfflineData.load(fresh: true));

  @override
  void initState() {
    super.initState();
    Api.instance.contentVersion.addListener(_reload);
  }

  @override
  void dispose() {
    Api.instance.contentVersion.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AcademyData>(
        future: _data,
        builder: (context, snap) {
          final info = snap.data?['info'];
          if (info is! Map || info['enabled'] != true) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Material(
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OfflineTrainingScreen()));
                  if (mounted) _reload();
                },
                child: Ink(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [Color(0xFFE65100), Color(0xFFFF8F00)]),
                  ),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Want to Join Offline Classes?',
                            style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        const Text('Explore Offline Training, Batches, Fees & Facilities.',
                            style: TextStyle(color: Colors.white, fontSize: 13)),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)),
                          child: const Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('Join Offline Training',
                                style: TextStyle(color: Color(0xFFE65100), fontWeight: FontWeight.w800)),
                            SizedBox(width: 4),
                            Icon(Icons.arrow_forward, size: 18, color: Color(0xFFE65100)),
                          ]),
                        ),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    const Icon(Icons.school, color: Colors.white, size: 58),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}

class OfflineTrainingScreen extends StatefulWidget {
  const OfflineTrainingScreen({super.key});
  @override
  State<OfflineTrainingScreen> createState() => _OfflineTrainingScreenState();
}

class _OfflineTrainingScreenState extends State<OfflineTrainingScreen> {
  late Future<AcademyData> _data = OfflineData.load(fresh: true);
  void _reload() => setState(() => _data = OfflineData.load(fresh: true));

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _reload();
  }

  void _playTour(AcademyData info) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _LessonPlayer(
          course: Course.fromData('offline', {'title': label(info, 'title', 'Offline training')}),
          lessons: const [
            {'id': 'intro', 'title': 'Training centre tour'}
          ],
          start: 0,
          source: (_) => Api.instance.call('GET', '/api/v1/offline/video'),
        ),
      ));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Offline training')),
        body: FutureBuilder<AcademyData>(
          future: _data,
          builder: (context, snap) {
            if (snap.hasError) return Center(child: _RetryNotice(error: snap.error, onRetry: _reload));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final info = (snap.data!['info'] as AcademyData?) ?? const {};
            final courses = records(snap.data!, 'courses');
            final mine = records(snap.data!, 'admissions');
            final images = records(info, 'images');
            final enabled = info['enabled'] == true;
            final open = mine.where((a) => const ['awaiting_payment', 'verifying', 'submitted'].contains(a['status'])).toList();
            return RefreshIndicator(
              onRefresh: () async {
                _reload();
                await _data.catchError((_) => <String, dynamic>{});
              },
              child: ListView(padding: const EdgeInsets.fromLTRB(18, 14, 18, 30), children: [
                readable(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (mine.isNotEmpty) ...[
                    _heading('My admissions'),
                    for (final a in mine) _AdmissionTile(admission: a, onTap: () => _open(AdmissionScreen(admission: a))),
                    const SizedBox(height: 14),
                  ],
                  Text(label(info, 'title', 'Offline training'),
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: navy)),
                  const SizedBox(height: 4),
                  Text('RK Home Appliances Training Institute, Meerut', style: TextStyle(color: blueGrey)),
                  if (!enabled) ...[
                    const SizedBox(height: 12),
                    _note(Icons.info_outline, 'Admissions are closed at the moment. Contact the academy for the next batch.'),
                  ],
                  if (label(info, 'intro').isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(label(info, 'intro'), style: const TextStyle(height: 1.45)),
                  ],
                  if (info['hasVideo'] == true) ...[
                    const SizedBox(height: 14),
                    Material(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _playTour(info),
                        child: const SizedBox(
                          height: 150,
                          child: Center(
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.play_circle_fill, color: Colors.white, size: 56),
                              SizedBox(height: 4),
                              Text('Watch the training centre tour',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (images.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 120,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: images.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, i) => GestureDetector(
                          onTap: () => _showImages(context, images, i),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: netImage(images[i]['url'] as String?, width: 160, height: 120),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (label(info, 'overview').isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _heading('Training programme'),
                    Text(label(info, 'overview'), style: const TextStyle(height: 1.45)),
                  ],
                  const SizedBox(height: 18),
                  _heading('Courses & batches'),
                  if (courses.isEmpty) Text('Courses will be announced soon.', style: TextStyle(color: blueGrey)),
                  for (final c in courses) _OfflineCourseCard(course: c),
                  const SizedBox(height: 10),
                  _heading('Fees'),
                  _FeeTable(info: info),
                  if (label(info, 'accommodation').isNotEmpty || label(info, 'food').isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _heading('Stay & food'),
                    if (label(info, 'accommodation').isNotEmpty)
                      _infoRow(Icons.hotel_outlined, 'Accommodation', label(info, 'accommodation')),
                    if (label(info, 'food').isNotEmpty) _infoRow(Icons.restaurant_outlined, 'Food', label(info, 'food')),
                  ],
                  if (label(info, 'terms').isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _heading('Admission terms'),
                    Text(label(info, 'terms'), style: TextStyle(height: 1.45, color: ink)),
                  ],
                  const SizedBox(height: 22),
                  if (open.isNotEmpty)
                    _note(Icons.hourglass_top, 'You have an admission in progress (${label(open.first, 'code')}). Open it above.')
                  else
                    FilledButton.icon(
                      onPressed: enabled && courses.isNotEmpty
                          ? () => _open(AdmissionFormScreen(info: info, courses: courses))
                          : null,
                      style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                      icon: const Icon(Icons.how_to_reg),
                      label: const Text('Apply for admission', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => const NewTicketScreen(subject: 'Question about offline training'))),
                    icon: const Icon(Icons.support_agent),
                    label: const Text('Ask a question'),
                  ),
                ])),
              ]),
            );
          },
        ),
      );

  static void _showImages(BuildContext context, List<AcademyData> images, int index) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
          body: PageView(
            controller: PageController(initialPage: index),
            children: [
              for (final g in images)
                InteractiveViewer(maxScale: 5, child: Center(child: netImage(g['url'] as String?, fit: BoxFit.contain))),
            ],
          ),
        ),
      ));

  Widget _infoRow(IconData icon, String title, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: blue),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
              Text(text, style: const TextStyle(height: 1.4)),
            ]),
          ),
        ]),
      );
}

Widget _heading(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(t, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink)),
    );

Widget _note(IconData icon, String text) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: warnBg, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Icon(icon, color: warnFg),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: warnFg, fontWeight: FontWeight.w600))),
      ]),
    );

class _OfflineCourseCard extends StatelessWidget {
  final AcademyData course;
  const _OfflineCourseCard({required this.course});
  @override
  Widget build(BuildContext context) {
    final batches = records(course, 'batches');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label(course, 'title'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: ink))),
          Text(rupees(course['fee']), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: okFg)),
        ]),
        if (label(course, 'duration').isNotEmpty)
          Text(label(course, 'duration'), style: TextStyle(color: blueGrey, fontSize: 12)),
        if (label(course, 'description').isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(label(course, 'description'), style: const TextStyle(height: 1.4)),
        ],
        if (batches.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final b in batches)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                Icon(Icons.event_outlined, size: 16, color: blue),
                const SizedBox(width: 6),
                Expanded(child: Text(_batchLine(b), style: TextStyle(fontSize: 13, color: ink))),
              ]),
            ),
        ],
      ]),
    );
  }
}

String _batchLine(AcademyData b) => [
      label(b, 'name'),
      if (label(b, 'startDate').isNotEmpty) 'starts ${label(b, 'startDate')}',
      if (label(b, 'timing').isNotEmpty) label(b, 'timing'),
      if ((b['seats'] as num? ?? 0) > 0) '${b['seats']} seats',
    ].join(' · ');

class _FeeTable extends StatelessWidget {
  final AcademyData info;
  const _FeeTable({required this.info});
  @override
  Widget build(BuildContext context) {
    final reg = _catalogueNumber(info['registrationFee']);
    final adm = _catalogueNumber(info['admissionFee']);
    final acc = _catalogueNumber(info['accommodationFee']);
    final food = _catalogueNumber(info['foodFee']);
    Widget row(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(child: Text(a)),
            Text(b, style: TextStyle(fontWeight: FontWeight.w700, color: ink)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (reg > 0) row('Registration fee', rupees(reg)),
        if (adm > 0) row('Admission fee', rupees(adm)),
        row('Course fee', 'as per the course above'),
        if (acc > 0) row('Accommodation (optional)', '${rupees(acc)} ${label(info, 'accommodationUnit')}'.trim()),
        if (food > 0) row('Food (optional)', '${rupees(food)} ${label(info, 'foodUnit')}'.trim()),
        const Divider(height: 18),
        Text(
          info['collectFull'] == true
              ? 'The full fee is paid online when you apply.'
              : reg + adm > 0
                  ? 'Pay ${rupees(reg + adm)} (registration + admission) online to book your seat. The rest is paid at the institute.'
                  : 'Fees are paid at the institute.',
          style: TextStyle(color: blueGrey, fontSize: 12),
        ),
      ]),
    );
  }
}

class _AdmissionTile extends StatelessWidget {
  final AcademyData admission;
  final VoidCallback onTap;
  const _AdmissionTile({required this.admission, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final status = label(admission, 'status');
    final (bg, fg) = _admissionColors(status);
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: Icon(status == 'confirmed' ? Icons.verified : Icons.assignment_outlined, color: fg),
        title: Text('${label(admission, 'courseTitle')} · ${label(admission, 'code')}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
              child: Text(admissionStatusText(status), style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

// ---------------------------------------------------------------- form ----

class AdmissionFormScreen extends StatefulWidget {
  final AcademyData info;
  final List<AcademyData> courses;
  const AdmissionFormScreen({super.key, required this.info, required this.courses});
  @override
  State<AdmissionFormScreen> createState() => _AdmissionFormScreenState();
}

class _AdmissionFormScreenState extends State<AdmissionFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _user = Api.instance.session.value;
  late final _name = TextEditingController(text: _user?.name ?? '');
  late final _phone = TextEditingController(text: _localDigits(_user?.phone ?? ''));
  late final _email = TextEditingController(text: _user?.email ?? '');
  late final _city = TextEditingController(text: _user?.city ?? '');
  late final _state = TextEditingController(text: _user?.state ?? '');
  late String? _courseId = widget.courses.length == 1 ? label(widget.courses.first, 'id') : null;
  String? _batchId;
  bool _accommodation = false, _food = false, _busy = false;

  static String _localDigits(String p) {
    final d = p.replaceAll(RegExp(r'\D'), '');
    return d.length == 12 && d.startsWith('91') ? d.substring(2) : d;
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _city, _state]) {
      c.dispose();
    }
    super.dispose();
  }

  AcademyData? get _course => widget.courses.where((c) => label(c, 'id') == _courseId).firstOrNull;
  List<AcademyData> get _batches => _course == null ? const [] : records(_course!, 'batches');

  int get _total {
    final i = widget.info;
    return _catalogueNumber(i['registrationFee']) +
        _catalogueNumber(i['admissionFee']) +
        _catalogueNumber(_course?['fee']) +
        (_accommodation ? _catalogueNumber(i['accommodationFee']) : 0) +
        (_food ? _catalogueNumber(i['foodFee']) : 0);
  }

  int get _payNow => widget.info['collectFull'] == true
      ? _total
      : _catalogueNumber(widget.info['registrationFee']) + _catalogueNumber(widget.info['admissionFee']);

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_course == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Choose a course.')));
      return;
    }
    if (_batches.isNotEmpty && _batchId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Choose a batch.')));
      return;
    }
    setState(() => _busy = true);
    try {
      final out = await Api.instance.call('POST', '/api/v1/offline/admissions', body: {
        'name': _name.text.trim(),
        'phone': _phone.text.replaceAll(RegExp(r'\D'), ''),
        'email': _email.text.trim(),
        'city': _city.text.trim(),
        'state': _state.text.trim(),
        'courseId': _courseId,
        'batchId': _batchId ?? '',
        'accommodation': _accommodation,
        'food': _food,
      });
      Analytics.event('offline_admission', {'course': label(_course!, 'title')});
      if (!mounted) return;
      final a = (out['admission'] as AcademyData?) ?? out;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => AdmissionScreen(admission: a)));
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showAcademyError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final acc = _catalogueNumber(info['accommodationFee']);
    final food = _catalogueNumber(info['foodFee']);
    String? req(String? v) => (v ?? '').trim().isEmpty ? 'Required' : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Admission form')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(18), children: [
          readable(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Student name', prefixIcon: Icon(Icons.person_outline)),
              validator: req,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Mobile number', prefixIcon: Icon(Icons.phone_outlined)),
              validator: (v) {
                final d = (v ?? '').replaceAll(RegExp(r'\D'), '');
                return d.length == 10 || (d.length == 12 && d.startsWith('91')) ? null : 'Enter a 10-digit mobile number';
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email (optional)', prefixIcon: Icon(Icons.email_outlined)),
              validator: (v) => (v ?? '').trim().isEmpty || (v ?? '').contains('@') ? null : 'Enter a valid email',
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _city,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'City'),
                  validator: req,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _state,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'State'),
                  validator: req,
                ),
              ),
            ]),
            const SizedBox(height: 18),
            _heading('Course'),
            for (final c in widget.courses)
              RadioListTile<String>(
                value: label(c, 'id'),
                groupValue: _courseId,
                contentPadding: EdgeInsets.zero,
                onChanged: (v) => setState(() {
                  _courseId = v;
                  _batchId = null;
                }),
                title: Text(label(c, 'title'), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text([rupees(c['fee']), if (label(c, 'duration').isNotEmpty) label(c, 'duration')].join(' · ')),
              ),
            if (_batches.isNotEmpty) ...[
              const SizedBox(height: 8),
              _heading('Batch'),
              for (final b in _batches)
                RadioListTile<String>(
                  value: label(b, 'id'),
                  groupValue: _batchId,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (v) => setState(() => _batchId = v),
                  title: Text(_batchLine(b)),
                ),
            ],
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _accommodation,
              onChanged: (v) => setState(() => _accommodation = v),
              title: const Text('I need accommodation'),
              subtitle: acc > 0 ? Text('${rupees(acc)} ${label(info, 'accommodationUnit')}'.trim()) : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _food,
              onChanged: (v) => setState(() => _food = v),
              title: const Text('I need food'),
              subtitle: food > 0 ? Text('${rupees(food)} ${label(info, 'foodUnit')}'.trim()) : null,
            ),
            const SizedBox(height: 12),
            if (_course != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: paleBlue, borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    const Expanded(child: Text('Estimated total fee')),
                    Text(rupees(_total), style: TextStyle(fontWeight: FontWeight.w800, color: navy)),
                  ]),
                  const SizedBox(height: 4),
                  Row(children: [
                    const Expanded(child: Text('Pay now to book your seat', style: TextStyle(fontWeight: FontWeight.w700))),
                    Text(rupees(_payNow), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: navy)),
                  ]),
                  if (acc > 0 || food > 0)
                    Text('Stay and food are shown for one ${label(info, 'accommodationUnit', 'month').replaceFirst('per ', '')}.',
                        style: TextStyle(color: blueGrey, fontSize: 12)),
                ]),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Submit admission form', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 8),
            Text('Your admission is confirmed after the academy verifies your payment.',
                textAlign: TextAlign.center, style: TextStyle(color: blueGrey, fontSize: 12)),
          ])),
        ]),
      ),
    );
  }
}

// ------------------------------------------------- status / pay / receipt ----

class AdmissionScreen extends StatefulWidget {
  final AcademyData admission;
  const AdmissionScreen({super.key, required this.admission});
  @override
  State<AdmissionScreen> createState() => _AdmissionScreenState();
}

class _AdmissionScreenState extends State<AdmissionScreen> {
  late AcademyData _a = widget.admission;
  late final Future<AcademyData> _settings = AcademySettings.load(fresh: true);
  final _ref = TextEditingController();
  File? _proof;
  double? _progress;

  String get _id => label(_a, 'id');
  AcademyData get _fees => (_a['fees'] as AcademyData?) ?? const {};
  int get _payNow => _catalogueNumber(_fees['payNow']);

  @override
  void dispose() {
    _ref.dispose();
    super.dispose();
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

  Future<void> _send() async {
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
      final out = await Api.instance.call('POST', '/api/v1/offline/admissions/$_id/payment',
          body: {'upiRef': ref, 'proofUploadId': uploadId});
      if (!mounted) return;
      setState(() {
        _a = out;
        _progress = null;
        _proof = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Payment sent. The academy will verify it and confirm your admission.')));
    } catch (e) {
      if (mounted) {
        setState(() => _progress = null);
        showAcademyError(context, e);
      }
    }
  }

  Future<void> _cancel() async {
    if (!await confirmAcademyAction(context, 'Cancel this admission?', 'You can apply again later.')) return;
    try {
      final out = await Api.instance.call('POST', '/api/v1/offline/admissions/$_id/cancel');
      if (mounted) setState(() => _a = out);
    } catch (e) {
      if (mounted) showAcademyError(context, e);
    }
  }

  Future<void> _openUpi(AcademyData s) async {
    final uri = Uri(scheme: 'upi', host: 'pay', queryParameters: {
      'pa': label(s, 'upiId'),
      if (label(s, 'payeeName').isNotEmpty) 'pn': label(s, 'payeeName'),
      'am': '$_payNow.00',
      'cu': 'INR',
      'tn': 'Admission ${label(_a, 'code')}',
    });
    if (!await openExternal(uri) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No UPI app found. Scan the QR from another phone, or pay to the UPI ID.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = label(_a, 'status');
    final (bg, fg) = _admissionColors(status);
    final fees = _fees;
    Widget row(String a, Object? v, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(a, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.normal))),
            Text(v is String ? v : rupees(v), style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: ink)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: Text(status == 'confirmed' ? 'Admission receipt' : 'My admission')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        readable(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Icon(status == 'confirmed' ? Icons.verified : Icons.info_outline, color: fg, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(admissionStatusText(status), style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 16)),
                  Text(
                    switch (status) {
                      'awaiting_payment' => 'Pay ${rupees(_payNow)} below to book your seat.',
                      'verifying' => 'We are checking your payment. You will see the confirmation here.',
                      'submitted' => 'The academy will contact you to confirm your admission.',
                      'confirmed' => 'Welcome! Show this receipt at the institute.',
                      'rejected' => label(_a, 'reason', 'Contact the academy for details.'),
                      _ => '',
                    },
                    style: TextStyle(color: fg),
                  ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('RK Home Appliances Training Institute', style: TextStyle(fontWeight: FontWeight.w800, color: navy)),
              Text('Admission no. ${label(_a, 'code')}', style: TextStyle(color: blueGrey)),
              const Divider(height: 20),
              row('Student', label(_a, 'name')),
              row('Mobile', label(_a, 'phone')),
              if (label(_a, 'email').isNotEmpty) row('Email', label(_a, 'email')),
              row('City', [label(_a, 'city'), label(_a, 'state')].where((s) => s.isNotEmpty).join(', ')),
              row('Course', label(_a, 'courseTitle')),
              if (label(_a, 'batchName').isNotEmpty) row('Batch', label(_a, 'batchName')),
              row('Accommodation', _a['accommodation'] == true ? 'Yes' : 'No'),
              row('Food', _a['food'] == true ? 'Yes' : 'No'),
              if (_a['createdAt'] is int) row('Applied on', shortDate(_a['createdAt'] as int)),
              const Divider(height: 20),
              if (_catalogueNumber(fees['registration']) > 0) row('Registration fee', fees['registration']),
              if (_catalogueNumber(fees['admission']) > 0) row('Admission fee', fees['admission']),
              row('Course fee', fees['course']),
              if (_catalogueNumber(fees['accommodation']) > 0) row('Accommodation', fees['accommodation']),
              if (_catalogueNumber(fees['food']) > 0) row('Food', fees['food']),
              row('Total fee', fees['total'], bold: true),
              row(status == 'confirmed' || status == 'verifying' ? 'Paid online' : 'To pay online now', fees['payNow'], bold: true),
              if (label(_a, 'upiRef').isNotEmpty) row('UPI reference', label(_a, 'upiRef')),
              if (_a['decidedAt'] is int && status == 'confirmed') row('Confirmed on', shortDate(_a['decidedAt'] as int)),
            ]),
          ),
          if (status == 'awaiting_payment' && _payNow > 0) ..._payBlock(),
          if (const ['awaiting_payment', 'submitted'].contains(status)) ...[
            const SizedBox(height: 10),
            TextButton(onPressed: _progress != null ? null : _cancel, child: const Text('Cancel this admission')),
          ],
        ])),
      ]),
    );
  }

  List<Widget> _payBlock() => [
        const SizedBox(height: 18),
        _heading('Pay ${rupees(_payNow)} by UPI'),
        FutureBuilder<AcademyData>(
          future: _settings,
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final s = snap.data!;
            final upi = label(s, 'upiId');
            if (upi.isEmpty && s['qrUrl'] == null) {
              return const Text('Online payment is not set up yet. Contact the academy on WhatsApp.',
                  style: TextStyle(color: Colors.red));
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (s['qrUrl'] is String)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
                    child: netImage(s['qrUrl'] as String, width: 220, height: 220, fit: BoxFit.contain, icon: Icons.qr_code_2),
                  ),
                ),
              if (upi.isNotEmpty) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => _openUpi(s),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: Text('Pay ${rupees(_payNow)} with a UPI app'),
                ),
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
            ]);
          },
        ),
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
          icon: Icon(_proof == null ? Icons.add_photo_alternate_outlined : Icons.check_circle,
              color: _proof == null ? null : Colors.green),
          label: Text(_proof == null ? 'Attach payment screenshot' : _proof!.uri.pathSegments.last, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(height: 12),
        if (_progress != null) ...[LinearProgressIndicator(value: _progress), const SizedBox(height: 8)],
        FilledButton(
          onPressed: _progress != null ? null : _send,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          child: const Text('I have paid – send for verification', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ];
}
