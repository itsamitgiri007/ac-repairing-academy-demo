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
  Widget build(BuildContext context) => Container(
        height: size,
        width: size,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [brandNavy, Color(0xFF1976D2)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(size * .28),
        ),
        child: Icon(Icons.ac_unit, color: Colors.white, size: size * .58),
      );
}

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
