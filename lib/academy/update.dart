part of '../main.dart';

// In-app updates while the app is distributed as an APK (UPDATE_CHANNEL=r2 on
// the backend). When the app is approved on Google Play, set the backend's
// UPDATE_CHANNEL=playstore: this code then opens the store listing instead of
// downloading an APK (Play policy forbids self-updating). See CLAUDE.md.

const _updateChannel = MethodChannel('ac_repairing_academy/update');

Future<int> installedVersionCode() async =>
    await _updateChannel.invokeMethod<int>('versionCode') ?? 0;

bool _updateDialogOpen = false;

/// Asks the backend for a newer release. [silent] = launched automatically:
/// no "up to date" message and no error toasts.
Future<void> checkForUpdate(BuildContext context, {bool silent = false}) async {
  if (_updateDialogOpen) return;
  AcademyData info;
  try {
    final code = await installedVersionCode();
    info = await Api.instance.publicGet('/api/v1/app/update?versionCode=$code');
  } catch (error) {
    if (!silent && context.mounted) showAcademyError(context, error);
    return;
  }
  if (!context.mounted) return;
  if (info['updateAvailable'] != true) {
    if (!silent) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You have the latest version.')));
    }
    return;
  }
  final latest = info['latest'] as AcademyData;
  final mandatory = info['mandatory'] == true;
  _updateDialogOpen = true;
  try {
    await showDialog<void>(
      context: context,
      barrierDismissible: !mandatory,
      builder: (_) => PopScope(
        canPop: !mandatory,
        child: _UpdateDialog(info: info, latest: latest, mandatory: mandatory),
      ),
    );
  } finally {
    _updateDialogOpen = false;
  }
}

class _UpdateDialog extends StatefulWidget {
  final AcademyData info, latest;
  final bool mandatory;
  const _UpdateDialog({required this.info, required this.latest, required this.mandatory});
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  double? _progress;
  String? _error;

  Future<void> _install() async {
    if (widget.info['channel'] == 'playstore') {
      final url = label(widget.info, 'storeUrl');
      if (url.isNotEmpty) await _updateChannel.invokeMethod<void>('openUrl', url);
      return;
    }
    setState(() {
      _progress = 0;
      _error = null;
    });
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final dir = await _updateChannel.invokeMethod<String>('cacheDir');
      final file = File('$dir/update.apk');
      final res = await (await client.getUrl(Uri.parse(label(widget.info, 'downloadUrl')))).close();
      if (res.statusCode != 200) throw const HttpException('download');
      final total = res.contentLength;
      var got = 0;
      final sink = file.openWrite();
      await for (final chunk in res) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0 && mounted) setState(() => _progress = got / total);
      }
      await sink.close();
      // Android shows its own "Install update?" screen. The APK must be
      // signed with the same key as the installed app.
      await _updateChannel.invokeMethod<void>('install', file.path);
      if (mounted) setState(() => _progress = null);
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() {
          _progress = null;
          _error = e.code == 'permission'
              ? 'Allow "Install unknown apps" for this app, then tap Update again.'
              : 'Could not start the installer.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _progress = null;
          _error = 'Download failed. Check your connection and try again.';
        });
      }
    } finally {
      client.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = (widget.latest['sizeBytes'] as int? ?? 0) / (1 << 20);
    return AlertDialog(
      title: Text(widget.mandatory ? 'Update required' : 'Update available'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Version ${label(widget.latest, 'versionName')}'
            '${size > 0 ? ' · ${size.toStringAsFixed(1)} MB' : ''}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        if (label(widget.latest, 'notes').isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(label(widget.latest, 'notes')),
        ],
        if (widget.mandatory) ...[
          const SizedBox(height: 8),
          const Text('This version is required to keep using the app.',
              style: TextStyle(color: blueGrey)),
        ],
        if (_progress != null) ...[
          const SizedBox(height: 14),
          LinearProgressIndicator(value: _progress == 0 ? null : _progress),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: const TextStyle(color: Colors.red)),
        ],
      ]),
      actions: [
        if (!widget.mandatory)
          TextButton(
              onPressed: _progress != null ? null : () => Navigator.pop(context),
              child: const Text('Later')),
        FilledButton(
            onPressed: _progress != null ? null : _install,
            child: const Text('Update')),
      ],
    );
  }
}
