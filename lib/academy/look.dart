part of '../main.dart';

// Look & feel: colour palette, light / dark / black themes, the theme picker,
// brand mark and thumbnail helpers.
//
// The palette colours below are getters, not constants: they follow the
// active theme. Code that draws on a fixed dark background (video, hero
// image) keeps using Colors.white / brandNavy directly.

const appName = 'RK Home Appliances Training Institute';
const appShortName = 'RK Home Appliances';
const brandNavy = Color(0xFF123B67);

/// Which palette is active. Set by [AcademyApp] before every build.
class Palette {
  static bool dark = false;
  static bool black = false;
}

Color get navy => Palette.dark ? const Color(0xFFD5E5F7) : brandNavy;
Color get blue => Palette.dark ? const Color(0xFF6AB7FF) : const Color(0xFF1976D2);
Color get paleBlue => Palette.black
    ? const Color(0xFF0F1A28)
    : Palette.dark
        ? const Color(0xFF1B2B3E)
        : const Color(0xFFEAF4FF);
Color get ink => Palette.dark ? const Color(0xFFE7EDF3) : const Color(0xFF182B3D);
Color get blueGrey => Palette.dark ? const Color(0xFF9AABBC) : const Color(0xFF66788A);
Color get surface => Palette.black
    ? const Color(0xFF0E0F12)
    : Palette.dark
        ? const Color(0xFF172230)
        : Colors.white;
Color get pageBg => Palette.black
    ? Colors.black
    : Palette.dark
        ? const Color(0xFF0E1620)
        : const Color(0xFFF7FAFE);
Color get line => Palette.black
    ? const Color(0xFF22262D)
    : Palette.dark
        ? const Color(0xFF283748)
        : const Color(0xFFE3ECF5);
Color get okBg => Palette.dark ? const Color(0xFF15301F) : const Color(0xFFE6F4EA);
Color get okFg => Palette.dark ? const Color(0xFF7FD49A) : const Color(0xFF2E7D32);
Color get warnBg => Palette.dark ? const Color(0xFF33270F) : const Color(0xFFFFF4E0);
Color get warnFg => Palette.dark ? const Color(0xFFFFC069) : const Color(0xFFE65100);
Color get errBg => Palette.dark ? const Color(0xFF3A1A1A) : const Color(0xFFFDECEA);

/// The user's theme choice: system (default), light, dark or black (AMOLED).
class ThemeController {
  static const _storage = FlutterSecureStorage();
  static const _key = 'theme_mode';
  static const modes = ['system', 'light', 'dark', 'black'];
  static final mode = ValueNotifier<String>('system');

  static Future<void> load() async {
    try {
      final v = await _storage.read(key: _key);
      if (v != null && modes.contains(v)) mode.value = v;
    } catch (_) {/* keep the default */}
  }

  static Future<void> set(String v) async {
    mode.value = v;
    try {
      await _storage.write(key: _key, value: v);
    } catch (_) {}
  }

  static String label(String m) => switch (m) {
        'light' => 'Light',
        'dark' => 'Dark',
        'black' => 'Black (AMOLED)',
        _ => 'System default',
      };

  static IconData icon(String m) => switch (m) {
        'light' => Icons.light_mode_outlined,
        'dark' => Icons.dark_mode_outlined,
        'black' => Icons.contrast,
        _ => Icons.brightness_auto_outlined,
      };
}

ThemeData buildTheme({required bool dark, bool black = false}) {
  // Palette getters read these flags, so set them while building the theme.
  final wasDark = Palette.dark, wasBlack = Palette.black;
  Palette.dark = dark;
  Palette.black = black;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF1976D2),
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: blue,
    surface: surface,
  );
  final border = OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: line));
  final theme = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: pageBg,
    canvasColor: pageBg,
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: line)),
    ),
    appBarTheme: AppBarTheme(backgroundColor: pageBg, foregroundColor: ink, surfaceTintColor: Colors.transparent),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: surface, indicatorColor: paleBlue),
    navigationRailTheme: NavigationRailThemeData(backgroundColor: surface, indicatorColor: paleBlue),
    drawerTheme: DrawerThemeData(backgroundColor: surface),
    dividerTheme: DividerThemeData(color: line),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: BorderSide(color: blue, width: 1.5)),
    ),
  );
  Palette.dark = wasDark;
  Palette.black = wasBlack;
  return theme;
}

/// Bottom sheet to pick the theme.
Future<void> pickTheme(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ValueListenableBuilder<String>(
          valueListenable: ThemeController.mode,
          builder: (context, current, _) => Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Appearance', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink)),
            ),
            for (final m in ThemeController.modes)
              ListTile(
                leading: Icon(ThemeController.icon(m), color: blue),
                title: Text(ThemeController.label(m)),
                subtitle: m == 'system'
                    ? const Text('Follows your phone’s light / dark setting')
                    : m == 'black'
                        ? const Text('Pure black: easy on the eyes, saves battery on AMOLED screens')
                        : null,
                trailing: current == m ? Icon(Icons.check_circle, color: blue) : null,
                onTap: () {
                  unawaited(ThemeController.set(m));
                  Navigator.pop(context);
                },
              ),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );

/// The square logo used on the login screen, app bar and drawer.
class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 40});
  @override
  // Small sizes: the "RK" monogram (readable at 30 px); large: the full badge.
  Widget build(BuildContext context) => Image.asset(
        size < 64 ? 'assets/images/logo_mark.png' : 'assets/images/logo_badge.webp',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        semanticLabel: appName,
      );
}

/// "ISO 9001:2015 certified" chip; tap to see the certificate.
class IsoBadge extends StatelessWidget {
  final bool onBrand;
  const IsoBadge({super.key, this.onBrand = false});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => showIsoCertificate(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: onBrand ? Colors.white.withValues(alpha: .14) : okBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: onBrand ? Colors.white38 : okFg.withValues(alpha: .35)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.verified, size: 16, color: onBrand ? Colors.white : okFg),
            const SizedBox(width: 5),
            Flexible(
              child: Text('ISO 9001:2015 certified',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: onBrand ? Colors.white : okFg)),
            ),
          ]),
        ),
      );
}

/// Full-screen, zoomable view of the institute's ISO 9001:2015 certificate.
void showIsoCertificate(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: const Text('ISO 9001:2015 certificate'),
        ),
        body: SafeArea(
          child: InteractiveViewer(
            maxScale: 5,
            child: Center(child: Image.asset('assets/images/iso_9001_certificate.jpg', fit: BoxFit.contain)),
          ),
        ),
      ),
    ));

/// A 16:9 thumbnail with a branded placeholder when there is no image.
class Thumb extends StatelessWidget {
  final String? url;
  final String title;
  final double radius;
  final IconData icon;
  const Thumb({super.key, this.url, this.title = '', this.radius = 14, this.icon = Icons.ac_unit});

  static const _gradients = [
    [Color(0xFF0E3264), Color(0xFF1976D2)],
    [Color(0xFF0A5A64), Color(0xFF14AAA0)],
    [Color(0xFF461E1E), Color(0xFFC86428)],
    [Color(0xFF283278), Color(0xFF5A6EDC)],
    [Color(0xFF781E28), Color(0xFFE65A32)],
  ];

  @override
  Widget build(BuildContext context) {
    final g = _gradients[title.hashCode.abs() % _gradients.length];
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: LayoutBuilder(
        builder: (context, box) => Stack(children: [
          Positioned(
            right: -box.maxWidth * .08,
            bottom: -box.maxWidth * .08,
            child: Icon(icon, color: Colors.white24, size: box.maxWidth * .5),
          ),
          if (title.isNotEmpty && box.maxWidth > 120)
            Padding(
              padding: EdgeInsets.all(box.maxWidth * .06),
              child: Text(title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: max(11, box.maxWidth * .075))),
            ),
        ]),
      ),
    );
    final u = url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: u == null || !validMediaUrl(u)
            ? placeholder
            : Image.network(u,
                fit: BoxFit.cover,
                frameBuilder: (context, child, frame, sync) => frame == null && !sync ? placeholder : child,
                errorBuilder: (_, __, ___) => placeholder),
      ),
    );
  }
}

/// The signed-in user's photo (or initial). Updates when the session changes.
class UserAvatar extends StatelessWidget {
  final double radius;
  final bool onBrand; // drawn on the blue drawer header
  const UserAvatar({super.key, this.radius = 20, this.onBrand = false});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SessionUser?>(
        valueListenable: Api.instance.session,
        builder: (context, user, _) {
          final name = (user?.name ?? '').trim();
          final initial = Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: TextStyle(color: onBrand ? Colors.white : blue, fontWeight: FontWeight.w800, fontSize: radius * .8));
          final url = user?.avatarUrl ?? '';
          return CircleAvatar(
            radius: radius,
            backgroundColor: onBrand ? Colors.white24 : paleBlue,
            foregroundImage: validMediaUrl(url) ? NetworkImage(url) : null,
            onForegroundImageError: validMediaUrl(url) ? (_, __) {} : null,
            child: initial,
          );
        },
      );
}

/// Shrinks a photo to a 256 × 256 centre-cropped JPEG (about 15–30 KB) so
/// profile pictures cost almost no storage. Runs off the UI thread.
Future<Uint8List> compressAvatar(Uint8List bytes) => Isolate.run(() => _compressAvatar(bytes));

Uint8List _compressAvatar(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const AcademyException('This file is not a photo we can read. Use a JPG or PNG.');
  final oriented = img.bakeOrientation(decoded);
  final side = min(oriented.width, oriented.height);
  final square = img.copyCrop(oriented,
      x: (oriented.width - side) ~/ 2, y: (oriented.height - side) ~/ 2, width: side, height: side);
  final small = img.copyResize(square, width: 256, height: 256, interpolation: img.Interpolation.average);
  return Uint8List.fromList(img.encodeJpg(small, quality: 78));
}

/// Lets the user pick, replace or remove their profile photo.
Future<void> changeAvatar(BuildContext context) async {
  final hasPhoto = (Api.instance.session.value?.avatarUrl ?? '').isNotEmpty;
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: Icon(Icons.photo_library_outlined, color: blue),
          title: Text(hasPhoto ? 'Change photo' : 'Add a photo'),
          onTap: () => Navigator.pop(context, 'pick'),
        ),
        if (hasPhoto)
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Color(0xFFD93025)),
            title: const Text('Remove photo'),
            onTap: () => Navigator.pop(context, 'remove'),
          ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (choice == 'remove') {
      await Api.instance.updateMe({'avatarUploadId': ''});
      messenger.showSnackBar(const SnackBar(content: Text('Photo removed.')));
      return;
    }
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked == null || picked.path == null) return;
    final raw = await File(picked.path!).readAsBytes();
    if (raw.length > 25 * 1024 * 1024) throw const AcademyException('This photo is too large (max 25 MB).');
    messenger.showSnackBar(const SnackBar(content: Text('Uploading photo…'), duration: Duration(seconds: 20)));
    final small = await compressAvatar(raw);
    final tmp = File('${Directory.systemTemp.path}/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await tmp.writeAsBytes(small, flush: true);
    try {
      final id = await Api.instance.upload(tmp, 'avatar', 'image/jpeg');
      await Api.instance.updateMe({'avatarUploadId': id});
    } finally {
      unawaited(tmp.delete().catchError((_) => tmp));
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Photo updated (${(small.length / 1024).ceil()} KB).')));
  } catch (error) {
    messenger.hideCurrentSnackBar();
    if (context.mounted) showAcademyError(context, error);
  }
}

/// Thin progress bar with a label, e.g. "3 of 12 lessons · 25%".
class ProgressLine extends StatelessWidget {
  final int done, total;
  final bool compact;
  const ProgressLine({super.key, required this.done, required this.total, this.compact = false});
  @override
  Widget build(BuildContext context) {
    final p = total == 0 ? 0.0 : (done / total).clamp(0, 1).toDouble();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(value: p, minHeight: compact ? 5 : 8, backgroundColor: line, color: p >= 1 ? okFg : blue),
      ),
      const SizedBox(height: 4),
      Text(
        p >= 1 ? 'Completed · $total of $total lessons' : '$done of $total lessons done · ${(p * 100).round()}%',
        style: TextStyle(fontSize: compact ? 11 : 12, color: p >= 1 ? okFg : blueGrey, fontWeight: FontWeight.w600),
      ),
    ]);
  }
}

/// A muted card for a feature that is announced but not live yet.
class ComingSoonTile extends StatelessWidget {
  final IconData icon;
  final String title, text;
  const ComingSoonTile({super.key, required this.icon, required this.title, required this.text});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: line),
        ),
        child: Row(children: [
          Icon(icon, color: blueGrey),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: ink))),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: warnBg, borderRadius: BorderRadius.circular(20)),
                  child: Text('SOON', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: warnFg)),
                ),
              ]),
              const SizedBox(height: 2),
              Text(text, style: TextStyle(fontSize: 12, color: blueGrey, height: 1.35)),
            ]),
          ),
        ]),
      );
}

/// Opens one of the public legal pages (/privacy, /terms, /refund-policy, /delete-account).
Future<void> openLegal(String page) => openExternal(Uri.parse('$apiBaseUrl/$page'));

/// "By continuing you agree to the Terms of Use and Privacy Policy" with links.
class LegalConsent extends StatelessWidget {
  const LegalConsent({super.key});
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: blueGrey, fontSize: 12);
    Widget link(String text, String page) => InkWell(
          onTap: () => openLegal(page),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(text, style: style.copyWith(color: blue, fontWeight: FontWeight.w700, decoration: TextDecoration.underline)),
          ),
        );
    return Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text('By continuing you agree to our ', style: style),
      link('Terms of Use', 'terms'),
      Text(' and ', style: style),
      link('Privacy Policy', 'privacy'),
      Text('.', style: style),
    ]);
  }
}

/// Developer credit: the agency that built the app. Tapping opens its contact page.
const agencyName = 'Six Sigma Digital';
const agencyContactUrl = 'https://sixsigmadigital.in/contact/';
const agencyPhone = '+91 7900723050';

class AgencyCredit extends StatelessWidget {
  final bool detailed;
  const AgencyCredit({super.key, this.detailed = false});
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: blueGrey, fontSize: 12);
    return InkWell(
      onTap: () => openExternal(Uri.parse(agencyContactUrl)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text.rich(
            TextSpan(style: style, children: [
              const TextSpan(text: 'Designed & developed by '),
              TextSpan(text: agencyName, style: TextStyle(color: blue, fontWeight: FontWeight.w700, decoration: TextDecoration.underline)),
            ]),
            textAlign: TextAlign.center,
          ),
          if (detailed) Text('Want an app or website like this? Call $agencyPhone', style: style, textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}

/// Permanently deletes the student's account after a clear confirmation.
Future<void> deleteMyAccount(BuildContext context) async {
  final user = Api.instance.session.value;
  if (user == null) return;
  final password = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded, color: Color(0xFFD93025), size: 36),
      title: const Text('Delete your account?'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('This permanently deletes your profile, photo, course access, progress, certificates and support '
              'messages. It cannot be undone, and remaining course access ends without a refund.\n\n'
              'Payment records (amount, date, UPI reference) are kept for accounting as the law requires.'),
          const SizedBox(height: 14),
          TextField(
            controller: password,
            obscureText: user.hasPassword,
            autofocus: true,
            decoration: InputDecoration(
              labelText: user.hasPassword ? 'Your password' : 'Type DELETE to confirm',
              border: const OutlineInputBorder(),
            ),
          ),
          TextButton(onPressed: () => openLegal('delete-account'), child: const Text('What gets deleted?')),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD93025)),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete forever'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  try {
    await Api.instance.deleteAccount(
      password: user.hasPassword ? password.text : '',
      confirm: user.hasPassword ? '' : password.text,
    );
    navigator.popUntil((route) => route.isFirst);
    messenger.showSnackBar(const SnackBar(content: Text('Your account has been deleted.')));
  } catch (error) {
    if (context.mounted) showAcademyError(context, error);
  }
}
