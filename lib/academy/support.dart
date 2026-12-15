part of '../main.dart';

// Help & support: conversations with the academy (text + up to 3 images/PDFs).
// Messages are deleted by the server after the retention period (30 days).
// The same screens serve admins (admin: true) for the in-app support inbox.

const _maxAttachments = 3;
const _maxAttachmentBytes = 5 * 1024 * 1024;

String timeLabel(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final now = DateTime.now();
  final hm = '${d.hour % 12 == 0 ? 12 : d.hour % 12}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'am' : 'pm'}';
  if (d.year == now.year && d.month == now.month && d.day == now.day) return hm;
  return '${shortDate(ms).replaceFirst(' ${d.year}', d.year == now.year ? '' : ' ${d.year}')}, $hm';
}

Future<List<File>> pickAttachments(BuildContext context, int already) async {
  final res = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf']);
  final out = <File>[];
  for (final f in res) {
    if (f.path == null) continue;
    if (already + out.length >= _maxAttachments) break;
    final file = File(f.path!);
    if (await file.length() > _maxAttachmentBytes) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${f.name} is larger than 5 MB and was skipped.')));
      }
      continue;
    }
    out.add(file);
  }
  return out;
}

Future<List<String>> uploadAttachments(List<File> files, void Function(double) onProgress) async {
  final ids = <String>[];
  for (var i = 0; i < files.length; i++) {
    ids.add(await Api.instance.upload(files[i], 'attachment', contentTypeFor(files[i].path),
        onProgress: (p) => onProgress((i + p) / files.length)));
  }
  return ids;
}

class _AttachmentChips extends StatelessWidget {
  final List<File> files;
  final ValueChanged<File> onRemove;
  const _AttachmentChips({required this.files, required this.onRemove});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 4, children: [
        for (final f in files)
          InputChip(
            avatar: Icon(f.path.toLowerCase().endsWith('.pdf') ? Icons.picture_as_pdf : Icons.image_outlined, size: 18),
            label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(f.uri.pathSegments.last, overflow: TextOverflow.ellipsis)),
            onDeleted: () => onRemove(f),
          ),
      ]);
}

// ---------------------------------------------------------------------------
class SupportScreen extends StatefulWidget {
  final bool admin;
  const SupportScreen({super.key, this.admin = false});
  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  String _status = 'open';
  late Future<AcademyData> _data = _load();
  Future<AcademyData> _load() => Api.instance.call(
      'GET', widget.admin ? '/api/v1/admin/support/tickets?status=$_status' : '/api/v1/support/tickets');
  void _reload() => setState(() => _data = _load());

  Future<void> _open(String id) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TicketScreen(ticketId: id, admin: widget.admin)));
    _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.admin ? 'Support inbox' : 'Help & support')),
        floatingActionButton: widget.admin
            ? null
            : FloatingActionButton.extended(
                onPressed: () async {
                  final id = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const NewTicketScreen()));
                  if (id != null) {
                    _reload();
                    await _open(id);
                  }
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('New question'),
              ),
        body: FutureBuilder<AcademyData>(
          future: _data,
          builder: (context, snap) {
            if (snap.hasError) return Center(child: _RetryNotice(error: snap.error, onRetry: _reload));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final tickets = records(snap.data!, 'tickets');
            final days = _catalogueNumber(snap.data!['retentionDays']);
            return RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 90), children: [
                if (widget.admin)
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'open', label: Text('Open')),
                      ButtonSegment(value: 'closed', label: Text('Closed')),
                      ButtonSegment(value: '', label: Text('All')),
                    ],
                    selected: {_status},
                    onSelectionChanged: (s) {
                      _status = s.first;
                      _reload();
                    },
                  )
                else ...[
                  const _ContactCard(),
                  const SizedBox(height: 8),
                  Text(
                      'Ask about courses, payments or the app. You can attach up to 3 screenshots or PDFs (5 MB each). '
                      'Messages are deleted after ${days > 0 ? days : 30} days.',
                      style: const TextStyle(color: blueGrey, fontSize: 12)),
                ],
                const SizedBox(height: 10),
                if (tickets.isEmpty)
                  const Padding(
                      padding: EdgeInsets.all(30),
                      child: Center(child: Text('No conversations yet.', style: TextStyle(color: blueGrey)))),
                for (final t in tickets)
                  Card(
                    elevation: 0,
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: t['unread'] == true ? Colors.orange : const Color(0xFFE3ECF5))),
                    child: ListTile(
                      onTap: () => _open(label(t, 'id')),
                      leading: CircleAvatar(
                        backgroundColor: t['status'] == 'open' ? paleBlue : const Color(0xFFEEEEEE),
                        child: Icon(t['status'] == 'open' ? Icons.forum_outlined : Icons.check, color: blue),
                      ),
                      title: Text(label(t, 'subject'),
                          style: TextStyle(fontWeight: t['unread'] == true ? FontWeight.w800 : FontWeight.w500)),
                      subtitle: Text([
                        if (t['student'] is AcademyData) '${(t['student'] as AcademyData)['name']}',
                        timeLabel(t['lastMessageAt'] as int),
                        if (t['status'] == 'closed') 'closed',
                      ].join(' · ')),
                      trailing: t['unread'] == true
                          ? const Badge(label: Text('New'), backgroundColor: Colors.orange)
                          : const Icon(Icons.chevron_right),
                    ),
                  ),
              ]),
            );
          },
        ),
      );
}

class _ContactCard extends StatelessWidget {
  const _ContactCard();
  @override
  Widget build(BuildContext context) => FutureBuilder<AcademyData>(
        future: AcademySettings.load(),
        builder: (context, snap) {
          final s = snap.data;
          if (s == null) return const SizedBox.shrink();
          final wa = label(s, 'whatsapp'), email = label(s, 'supportEmail'), hours = label(s, 'supportHours');
          if (wa.isEmpty && email.isEmpty) return const SizedBox.shrink();
          return Card(
            elevation: 0,
            color: paleBlue,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Contact the academy', style: TextStyle(fontWeight: FontWeight.w800, color: navy)),
                if (hours.isNotEmpty) Text(hours, style: const TextStyle(color: blueGrey, fontSize: 12)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, children: [
                  if (wa.isNotEmpty)
                    FilledButton.tonalIcon(
                      onPressed: () => openExternal(whatsappUri(wa, 'Hello AC Repairing Academy, ')),
                      icon: const Icon(Icons.chat_outlined, color: Color(0xFF128C7E)),
                      label: const Text('WhatsApp'),
                    ),
                  if (email.isNotEmpty)
                    FilledButton.tonalIcon(
                      onPressed: () => openExternal(Uri(scheme: 'mailto', path: email)),
                      icon: const Icon(Icons.email_outlined),
                      label: const Text('Email'),
                    ),
                ]),
              ]),
            ),
          );
        },
      );
}

// ---------------------------------------------------------------------------
class NewTicketScreen extends StatefulWidget {
  final String subject;
  const NewTicketScreen({super.key, this.subject = ''});
  @override
  State<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends State<NewTicketScreen> {
  late final _subject = TextEditingController(text: widget.subject);
  final _body = TextEditingController();
  final _files = <File>[];
  double? _progress;

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_subject.text.trim().isEmpty || _body.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Write a subject and your question.')));
      return;
    }
    setState(() => _progress = 0);
    try {
      final ids = await uploadAttachments(_files, (p) => mounted ? setState(() => _progress = p) : null);
      final t = await Api.instance.call('POST', '/api/v1/support/tickets',
          body: {'subject': _subject.text.trim(), 'body': _body.text.trim(), 'attachmentUploadIds': ids});
      Analytics.event('support_ticket');
      if (mounted) Navigator.of(context).pop(label(t, 'id'));
    } catch (e) {
      if (mounted) {
        setState(() => _progress = null);
        showAcademyError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('New question')),
        body: ListView(padding: const EdgeInsets.all(18), children: [
          TextField(
            controller: _subject,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Subject', hintText: 'e.g. Payment done, course not unlocked'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _body,
            minLines: 5,
            maxLines: 12,
            maxLength: 4000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Your question', alignLabelWithHint: true),
          ),
          _AttachmentChips(files: _files, onRemove: (f) => setState(() => _files.remove(f))),
          if (_files.length < _maxAttachments)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _progress != null
                    ? null
                    : () async {
                        final more = await pickAttachments(context, _files.length);
                        setState(() => _files.addAll(more));
                      },
                icon: const Icon(Icons.attach_file),
                label: Text('Attach screenshot or PDF (${_files.length}/$_maxAttachments)'),
              ),
            ),
          const SizedBox(height: 10),
          if (_progress != null) LinearProgressIndicator(value: _progress),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _progress != null ? null : _send,
            icon: const Icon(Icons.send),
            label: const Text('Send'),
          ),
        ]),
      );
}

// ---------------------------------------------------------------------------
class TicketScreen extends StatefulWidget {
  final String ticketId;
  final bool admin;
  const TicketScreen({super.key, required this.ticketId, this.admin = false});
  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  final _reply = TextEditingController();
  final _files = <File>[];
  double? _progress;
  late Future<AcademyData> _data = _load();
  String get _base => widget.admin ? '/api/v1/admin/support/tickets' : '/api/v1/support/tickets';
  Future<AcademyData> _load() => Api.instance.call('GET', '$_base/${widget.ticketId}');
  void _reload() => setState(() => _data = _load());

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_reply.text.trim().isEmpty && _files.isEmpty) return;
    setState(() => _progress = 0);
    try {
      final ids = await uploadAttachments(_files, (p) => mounted ? setState(() => _progress = p) : null);
      await Api.instance.call('POST', '$_base/${widget.ticketId}/messages',
          body: {'body': _reply.text.trim(), 'attachmentUploadIds': ids});
      _reply.clear();
      _files.clear();
      _reload();
    } catch (e) {
      if (mounted) showAcademyError(context, e);
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _toggle(AcademyData t) async {
    try {
      await Api.instance.call('PATCH', '/api/v1/admin/support/tickets/${widget.ticketId}',
          body: {'status': t['status'] == 'open' ? 'closed' : 'open'});
      _reload();
    } catch (e) {
      if (mounted) showAcademyError(context, e);
    }
  }

  void _openAttachment(AcademyData a) {
    final url = label(a, 'url');
    if (!validMediaUrl(url)) return;
    if (label(a, 'contentType').startsWith('image/')) {
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text(label(a, 'fileName'))),
              body: InteractiveViewer(maxScale: 6, child: Center(child: Image.network(url))))));
    } else {
      openExternal(Uri.parse(url));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AcademyData>(
        future: _data,
        builder: (context, snap) {
          final t = snap.data?['ticket'] as AcademyData?;
          final messages = snap.data == null ? const <AcademyData>[] : records(snap.data!, 'messages');
          final student = t?['student'] as AcademyData?;
          return Scaffold(
            appBar: AppBar(
              title: Text(t == null ? 'Conversation' : label(t, 'subject'), maxLines: 1, overflow: TextOverflow.ellipsis),
              actions: [
                if (widget.admin && student != null && '${student['phone'] ?? ''}'.isNotEmpty)
                  IconButton(
                      tooltip: 'WhatsApp',
                      onPressed: () => openExternal(whatsappUri('${student['phone']}', 'Hello ${student['name']}, ')),
                      icon: const Icon(Icons.chat_outlined)),
                if (widget.admin && t != null)
                  TextButton(onPressed: () => _toggle(t), child: Text(t['status'] == 'open' ? 'Close' : 'Reopen')),
              ],
            ),
            body: Column(children: [
              if (widget.admin && student != null)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.person_outline),
                  title: Text('${student['name']}'),
                  subtitle: Text('${student['email']}${'${student['phone'] ?? ''}'.isEmpty ? '' : ' · +${student['phone']}'}'),
                ),
              Expanded(
                child: snap.hasError
                    ? Center(child: _RetryNotice(error: snap.error, onRetry: _reload))
                    : !snap.hasData
                        ? const Center(child: CircularProgressIndicator())
                        : ListView(reverse: true, padding: const EdgeInsets.all(12), children: [
                            for (final m in messages.reversed) _bubble(m, student),
                          ]),
              ),
              if (t?['status'] == 'closed' && !widget.admin)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text('This conversation is closed. Replying reopens it.', style: TextStyle(color: blueGrey, fontSize: 12)),
                ),
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  color: Colors.white,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (_files.isNotEmpty) _AttachmentChips(files: _files, onRemove: (f) => setState(() => _files.remove(f))),
                    if (_progress != null) LinearProgressIndicator(value: _progress),
                    Row(children: [
                      IconButton(
                        tooltip: 'Attach',
                        onPressed: _progress != null || _files.length >= _maxAttachments
                            ? null
                            : () async {
                                final more = await pickAttachments(context, _files.length);
                                setState(() => _files.addAll(more));
                              },
                        icon: const Icon(Icons.attach_file),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _reply,
                          minLines: 1,
                          maxLines: 5,
                          maxLength: 4000,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(hintText: 'Write a message', counterText: '', isDense: true),
                        ),
                      ),
                      IconButton(
                          tooltip: 'Send',
                          onPressed: _progress != null ? null : _send,
                          icon: const Icon(Icons.send, color: blue)),
                    ]),
                  ]),
                ),
              ),
            ]),
          );
        },
      );

  Widget _bubble(AcademyData m, AcademyData? student) {
    final mine = (m['fromAdmin'] == true) == widget.admin;
    final who = m['fromAdmin'] == true ? 'Academy' : (widget.admin ? '${student?['name'] ?? 'Student'}' : 'You');
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: mine ? paleBlue : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFDCE7F2)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$who · ${timeLabel(m['createdAt'] as int)}', style: const TextStyle(color: blueGrey, fontSize: 11)),
          if (label(m, 'body').isNotEmpty) ...[const SizedBox(height: 3), SelectableText(label(m, 'body'))],
          for (final a in records(m, 'attachments'))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: InkWell(
                onTap: () => _openAttachment(a),
                child: label(a, 'contentType').startsWith('image/') && validMediaUrl(label(a, 'url'))
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(label(a, 'url'), height: 140, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Text(label(a, 'fileName'))))
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.picture_as_pdf, color: Colors.red),
                        const SizedBox(width: 6),
                        Flexible(child: Text(label(a, 'fileName'), style: const TextStyle(decoration: TextDecoration.underline))),
                      ]),
              ),
            ),
        ]),
      ),
    );
  }
}
