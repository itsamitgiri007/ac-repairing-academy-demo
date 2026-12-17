import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image/image.dart' as img;
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

part 'academy/admin.dart';
part 'academy/api.dart';
part 'academy/catalogue.dart';
part 'academy/look.dart';
part 'academy/offline.dart';
part 'academy/profile.dart';
part 'academy/service.dart';
part 'academy/shop.dart';
part 'academy/student.dart';
part 'academy/support.dart';
part 'academy/update.dart';


Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.load();
  unawaited(Analytics.init());
  runApp(const AcademyApp());
}

class AcademyApp extends StatelessWidget {
  const AcademyApp({super.key});

  static bool? _lastDark, _lastBlack;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: ThemeController.mode,
        builder: (context, mode, _) => MaterialApp(
          title: appName,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(dark: false),
          darkTheme: buildTheme(dark: true, black: mode == 'black'),
          themeMode: switch (mode) {
            'light' => ThemeMode.light,
            'system' => ThemeMode.system,
            _ => ThemeMode.dark,
          },
          themeAnimationDuration: Duration.zero,
          builder: (context, child) {
            final dark = mode == 'dark' ||
                mode == 'black' ||
                (mode == 'system' && MediaQuery.platformBrightnessOf(context) == Brightness.dark);
            final black = dark && mode == 'black';
            Palette.dark = dark;
            Palette.black = black;
            if (_lastDark != null && (_lastDark != dark || _lastBlack != black)) {
              // Palette colours are read while building: rebuild every widget once.
              WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.reassembleApplication());
            }
            _lastDark = dark;
            _lastBlack = black;
            SystemChrome.setSystemUIOverlayStyle(dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark);
            return child ?? const SizedBox.shrink();
          },
          home: const AcademySession(),
        ),
      );
}


int _catalogueNumber(Object? value) {
  if (value is num && value.isFinite) return value.toInt();
  return int.tryParse(value.toString()) ?? 0;
}

class Course {
  final String title, subtitle, duration;
  final IconData icon;
  final int lessons;
  final String? id;
  final String? thumbnailUrl;
  final int order;

  /// Lessons the student finished (null for admins / unknown).
  final int? completedLessons;

  const Course(
    this.title,
    this.subtitle,
    this.duration,
    this.icon,
    this.lessons, {
    this.id,
    this.thumbnailUrl,
    this.order = 0,
    this.completedLessons,
  });

  /// 0..1 share of finished lessons, or null when unknown.
  double? get progress => completedLessons == null || lessons == 0 ? null : (completedLessons! / lessons).clamp(0, 1).toDouble();

  factory Course.fromData(String id, Map<String, dynamic> data) {
    return Course(
      (data['title'] ?? 'Untitled course').toString(),
      (data['subtitle'] ?? '').toString(),
      (data['duration'] ?? '').toString(),
      Icons.ac_unit,
      _catalogueNumber(data['lessons']),
      id: id,
      thumbnailUrl: data['thumbnailUrl'] is String
          ? data['thumbnailUrl'] as String
          : null,
      order: _catalogueNumber(data['order']),
      completedLessons: data['completedLessons'] is num ? (data['completedLessons'] as num).toInt() : null,
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _nameController = TextEditingController();

  final _phoneController = TextEditingController();
  bool _obscurePassword = true;
  bool _isRegistering = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;
    final phone = _phoneController.text.replaceAll(RegExp(r'\D'), '');

    if (email.isEmpty || password.isEmpty) {
      _showMessage(_isRegistering ? 'Enter your email address and password.' : 'Enter your email or mobile number and password.');
      return;
    }
    if (_isRegistering && !email.contains('@')) {
      _showMessage('Enter a valid email address.');
      return;
    }
    if (_isRegistering && phone.isNotEmpty && !(phone.length == 10 || (phone.length == 12 && phone.startsWith('91')))) {
      _showMessage('Enter a 10-digit mobile number, or leave it empty.');
      return;
    }
    if (_isRegistering && password.length < 8) {
      _showMessage('Password must be at least 8 characters.');
      return;
    }
    if (_isRegistering && password != _confirmPasswordController.text) {
      _showMessage('The passwords do not match.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      if (_isRegistering) {
        await Api.instance
            .register(email, password, _nameController.text.trim(), phone: phone);
      } else {
        await Api.instance.login(email, password);
      }
      Analytics.login('password');
    } on AcademyException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendPasswordReset() async {
    var enabled = false;
    try {
      enabled = (await Api.instance.publicGet('/api/v1/auth/config'))['passwordReset'] == true;
    } catch (_) {}
    if (!mounted) return;
    if (!enabled) return _contactAcademy();
    final done = await Navigator.of(context).push<bool>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ForgotPasswordScreen(email: _emailController.text.trim()),
    ));
    if (done == true) Analytics.login('reset');
  }

  void _contactAcademy() => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Forgot password?'),
          content: Text(_supportEmail.isEmpty
              ? 'Contact the academy. An administrator can set a new password for you.'
              : 'Email $_supportEmail. An administrator can set a new password for you.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'))
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 28),
                    const Center(child: BrandMark(size: 132)),
                    const SizedBox(height: 22),
                    Text(
                      'RK Home Appliances\nTraining Institute',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 30,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                        color: navy,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Learn practical appliance repair skills, one lesson at a time.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: blueGrey, fontSize: 15),
                    ),
                    const SizedBox(height: 12),
                    const Center(child: IsoBadge()),
                    const SizedBox(height: 36),
                    Text(
                      _isRegistering ? 'Create your account' : 'Welcome back',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isRegistering
                          ? 'Register to start your learning journey.'
                          : 'Sign in to continue your learning journey.',
                      style: TextStyle(color: blueGrey),
                    ),
                    const SizedBox(height: 22),
                    GoogleSignInButton(
                      busy: _isLoading,
                      onBusy: (b) {
                        if (mounted) setState(() => _isLoading = b);
                      },
                    ),
                    if (_isRegistering) ...[
                      TextField(
                        controller: _nameController,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.name],
                        decoration: const InputDecoration(
                          labelText: 'Your name',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: _isRegistering ? const [AutofillHints.email] : const [AutofillHints.username],
                      decoration: InputDecoration(
                        labelText: _isRegistering ? 'Email address' : 'Email or mobile number',
                        prefixIcon: Icon(_isRegistering ? Icons.email_outlined : Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_isRegistering) ...[
                      TextField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.telephoneNumber],
                        decoration: const InputDecoration(
                          labelText: 'Mobile number (optional)',
                          helperText: 'Lets you sign in with your mobile number too',
                          prefixIcon: Icon(Icons.phone_outlined),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: _isRegistering
                          ? TextInputAction.next
                          : TextInputAction.done,
                      autofillHints: _isRegistering
                          ? const [AutofillHints.newPassword]
                          : const [AutofillHints.password],
                      onSubmitted: (_) => _isRegistering ? null : _submit(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(_obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                        ),
                      ),
                    ),
                    if (_isRegistering) ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: _confirmPasswordController,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        decoration: const InputDecoration(
                          labelText: 'Confirm password',
                          prefixIcon: Icon(Icons.lock_reset_outlined),
                        ),
                      ),
                    ],
                    if (!_isRegistering)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _isLoading ? null : _sendPasswordReset,
                          child: const Text('Forgot password?'),
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _isLoading ? null : _submit,
                      style: FilledButton.styleFrom(
                                                padding: const EdgeInsets.symmetric(vertical: 17),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              _isRegistering ? 'Create account' : 'Sign in',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _isLoading
                          ? null
                          : () => setState(() {
                                _isRegistering = !_isRegistering;
                                _confirmPasswordController.clear();
                              }),
                      child: Text(
                        _isRegistering
                            ? 'Already have an account? Sign in'
                            : 'New student? Create an account',
                      ),
                    ),
                    const SizedBox(height: 8),
                    const LegalConsent(),
                    const SizedBox(height: 12),
                    const AgencyCredit(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

bool isAdministratorRole(Object? role) =>
    role is String && role.trim().toLowerCase() == 'admin';


/// Opens [child] (a tab-style screen without its own Scaffold) as a page.
Future<void> openPage(BuildContext context, String title, Widget child) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Scaffold(appBar: AppBar(title: Text(title)), body: child),
    ));

class _Dest {
  final IconData icon, selected;
  final String label;
  const _Dest(this.icon, this.selected, this.label);
}

/// The signed-in app: an app bar with the ☰ menu (every section lives in the
/// drawer, so new sections never run out of room), four main tabs at the
/// bottom on phones and a side rail on tablets / landscape.
class MainShell extends StatefulWidget {
  final bool isAdmin;
  const MainShell({super.key, required this.isAdmin});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int selected = 0;
  late Stream<List<Course>> _coursesStream;
  final _scaffold = GlobalKey<ScaffoldState>();

  void _retryCourses() => setState(() {
        _coursesStream = watchCatalogue();
      });

  void _select(int tab) => setState(() => selected = tab);

  @override
  void initState() {
    super.initState();
    _coursesStream = watchCatalogue();
  }

  List<_Dest> get _tabs => [
        const _Dest(Icons.home_outlined, Icons.home, 'Home'),
        _Dest(Icons.menu_book_outlined, Icons.menu_book, widget.isAdmin ? 'Courses' : 'My Courses'),
        widget.isAdmin
            ? const _Dest(Icons.admin_panel_settings_outlined, Icons.admin_panel_settings, 'Admin')
            : const _Dest(Icons.storefront_outlined, Icons.storefront, 'Explore'),
        const _Dest(Icons.person_outline, Icons.person, 'Profile'),
      ];

  void _openNotes(BuildContext context) => openPage(context, 'Study notes',
      StudentLibraryScreen(isAdmin: widget.isAdmin, notesOnly: true, coursesStream: _coursesStream, onRetry: _retryCourses));

  Future<void> _signOut() async {
    Navigator.of(context).popUntil((route) => route.isFirst);
    await Api.instance.logout();
  }

  void _go(VoidCallback action) {
    _scaffold.currentState?.closeDrawer();
    action();
  }

  Widget _drawer(BuildContext context) {
    final isAdmin = widget.isAdmin;
    final user = Api.instance.session.value;
    final name = (user?.name.isNotEmpty ?? false) ? user!.name : (isAdmin ? 'Administrator' : 'Student');
    Widget item(IconData icon, String text, VoidCallback onTap, {bool active = false, String? sub}) => ListTile(
          leading: Icon(icon, color: active ? blue : blueGrey),
          title: Text(text, style: TextStyle(fontWeight: active ? FontWeight.w800 : FontWeight.w600, color: active ? blue : ink)),
          subtitle: sub == null ? null : Text(sub, style: TextStyle(fontSize: 12, color: blueGrey)),
          selected: active,
          selectedTileColor: paleBlue,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          visualDensity: VisualDensity.compact,
          onTap: () => _go(onTap),
        );
    Widget section(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Text(t.toUpperCase(), style: TextStyle(fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w800, color: blueGrey)),
        );
    final tabs = _tabs;
    return Drawer(
      child: SafeArea(
        child: ListView(padding: const EdgeInsets.symmetric(horizontal: 10), children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _go(() => _openProfile(context)),
            child: Container(
              margin: const EdgeInsets.only(top: 8, bottom: 6),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: const LinearGradient(colors: [brandNavy, Color(0xFF1976D2)]),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  UserAvatar(radius: 26, onBrand: true),
                  Spacer(),
                  Icon(Icons.chevron_right, color: Colors.white70),
                ]),
                const SizedBox(height: 10),
                Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
                Text(user?.email ?? '', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 4),
                Text(isAdmin ? 'Administrator' : 'Student', style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
          section('Learn'),
          for (var i = 0; i < tabs.length; i++) item(tabs[i].icon, tabs[i].label, () => _select(i), active: selected == i),
          item(Icons.description_outlined, 'Study notes', () => _openNotes(context), sub: 'PDF notes of your courses'),
          item(Icons.school_outlined, 'Offline training', () => _push(context, const OfflineTrainingScreen()), sub: 'Batches, fees and admission'),
          if (isAdmin) item(Icons.storefront_outlined, 'Explore (student view)', () => openPage(context, 'Online courses', const ExploreScreen())),
          section(isAdmin ? 'Manage' : 'Account'),
          if (isAdmin) ...[
            item(Icons.receipt_long_outlined, 'Payments to verify', () => _push(context, const MyPaymentsScreen(admin: true))),
            item(Icons.support_agent_outlined, 'Support inbox', () => _push(context, const SupportScreen(admin: true))),
          ] else ...[
            item(Icons.receipt_long_outlined, 'My payments', () => _push(context, const MyPaymentsScreen())),
            item(Icons.support_agent_outlined, 'Help & support', () => _push(context, const SupportScreen()), sub: 'Ask a question, send a screenshot'),
          ],
          section('App'),
          ValueListenableBuilder<String>(
            valueListenable: ThemeController.mode,
            builder: (context, m, _) => item(ThemeController.icon(m), 'Appearance', () => pickTheme(context), sub: ThemeController.label(m)),
          ),
          item(Icons.system_update_outlined, 'Check for updates', () => checkForUpdate(context)),
          item(Icons.info_outline, 'About', () => _about(context)),
          item(Icons.logout, 'Sign out', _signOut),
          const SizedBox(height: 16),
        ]),
      ),
    );
  }

  void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  void _openProfile(BuildContext context) => openPage(
      context, 'My profile', ProfileScreen(isAdmin: widget.isAdmin, onLibrary: () {
        Navigator.of(context).popUntil((r) => r.isFirst);
        _select(1);
      }));

  Future<void> _about(BuildContext context) async {
    final build = await installedVersionCode();
    if (!context.mounted) return;
    showAboutDialog(
      context: context,
      applicationName: appName,
      applicationVersion: 'Build $build',
      applicationIcon: const BrandMark(size: 48),
      children: const [
        Text('Practical appliance repair training by RK Home Appliances, Meerut.'),
        SizedBox(height: 10),
        Align(alignment: Alignment.centerLeft, child: IsoBadge()),
        SizedBox(height: 14),
        Text('Coming soon', style: TextStyle(fontWeight: FontWeight.w800)),
        SizedBox(height: 6),
        Text('• Google Play Store app: install and update from the Play Store.'),
        Text('• Instant online payment (Razorpay): cards, net banking, UPI apps.'),
        SizedBox(height: 14),
        AgencyCredit(detailed: true),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.isAdmin;
    final pages = [
      HomeScreen(
        coursesStream: _coursesStream,
        isAdmin: isAdmin,
        onRetry: _retryCourses,
        onCourse: openCourse,
        onNotes: () => _openNotes(context),
        onLibrary: () => _select(1),
        onExplore: () => isAdmin ? openPage(context, 'Online courses', const ExploreScreen()) : _select(2),
      ),
      CoursesScreen(coursesStream: _coursesStream, isAdmin: isAdmin, onRetry: _retryCourses, onCourse: openCourse),
      if (isAdmin) const AdminDashboardScreen() else const ExploreScreen(),
      ProfileScreen(isAdmin: isAdmin, onLibrary: () => _select(1)),
    ];
    final tabs = _tabs;
    final current = selected.clamp(0, pages.length - 1);
    final wide = MediaQuery.sizeOf(context).width >= 840;

    final appBar = AppBar(
      titleSpacing: 0,
      leading: IconButton(
        tooltip: 'Menu',
        icon: const Icon(Icons.menu),
        onPressed: () => _scaffold.currentState?.openDrawer(),
      ),
      title: Row(children: [
        const BrandMark(size: 30),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(appShortName, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: navy)),
            Text('Training Institute', style: TextStyle(fontSize: 11, color: blueGrey)),
          ]),
        ),
      ]),
      actions: [
        IconButton(
          tooltip: isAdmin ? 'Support inbox' : 'Help & support',
          icon: const Icon(Icons.support_agent_outlined),
          onPressed: () => _push(context, SupportScreen(admin: isAdmin)),
        ),
        IconButton(
          tooltip: 'My profile',
          icon: const UserAvatar(radius: 15),
          onPressed: () => _openProfile(context),
        ),
      ],
    );

    final body = IndexedStack(index: current, children: pages);
    return Scaffold(
      key: _scaffold,
      appBar: appBar,
      drawer: _drawer(context),
      body: wide
          ? Row(children: [
              NavigationRail(
                selectedIndex: current,
                onDestinationSelected: _select,
                extended: MediaQuery.sizeOf(context).width >= 1100,
                labelType: MediaQuery.sizeOf(context).width >= 1100 ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                destinations: [
                  for (final t in tabs)
                    NavigationRailDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selected), label: Text(t.label)),
                ],
              ),
              VerticalDivider(width: 1, color: line),
              Expanded(child: body),
            ])
          : body,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: current,
              onDestinationSelected: _select,
              destinations: [
                for (final t in tabs) NavigationDestination(icon: Icon(t.icon), selectedIcon: Icon(t.selected), label: t.label),
              ],
            ),
    );
  }

  void openCourse(Course course) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => StudentCourseScreen(course: course)),
      );
}

/// Max content width so pages stay readable on tablets.
Widget readable(Widget child) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 900), child: child),
    );

class HomeScreen extends StatefulWidget {
  final Stream<List<Course>> coursesStream;
  final bool isAdmin;
  final VoidCallback onRetry;
  final ValueChanged<Course> onCourse;
  final VoidCallback onNotes;
  final VoidCallback onLibrary;
  final VoidCallback onExplore;

  const HomeScreen({
    super.key,
    required this.coursesStream,
    required this.isAdmin,
    required this.onRetry,
    required this.onCourse,
    required this.onNotes,
    required this.onLibrary,
    required this.onExplore,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<AcademyData>> _catalog = _loadCatalog();

  Future<List<AcademyData>> _loadCatalog() async =>
      records(await Api.instance.call('GET', '/api/v1/catalog'), 'courses');

  void _reloadCatalog() => setState(() => _catalog = _loadCatalog());

  @override
  void initState() {
    super.initState();
    Api.instance.contentVersion.addListener(_reloadCatalog);
  }

  @override
  void dispose() {
    Api.instance.contentVersion.removeListener(_reloadCatalog);
    super.dispose();
  }

  Widget _sectionTitle(String title, {String? action, VoidCallback? onAction}) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 12),
        child: Row(children: [
          Expanded(child: Text(title, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: ink))),
          if (action != null) TextButton(onPressed: onAction, child: Text(action)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.isAdmin;
    final user = Api.instance.session.value;
    final first = (user?.name ?? '').trim().split(' ').first;
    return StreamBuilder<List<Course>>(
      stream: widget.coursesStream,
      builder: (context, snapshot) {
        final mine = snapshot.data ?? const <Course>[];
        final firstCourse = mine.isNotEmpty ? mine.first : null;
        return RefreshIndicator(
          onRefresh: () async {
            widget.onRetry();
            _reloadCatalog();
            await _catalog.catchError((_) => <AcademyData>[]);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              readable(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(first.isEmpty ? 'Namaste 👋' : 'Namaste, $first 👋',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: navy)),
                const SizedBox(height: 2),
                Text(isAdmin ? 'Here is what students see today.' : 'Learn practical repair skills, one chapter at a time.',
                    style: TextStyle(color: blueGrey)),
                const SizedBox(height: 14),
                _hero(firstCourse, isAdmin),
                const OfflineBanner(),
                _sectionTitle(isAdmin ? 'Online courses' : 'Continue learning',
                    action: mine.isEmpty ? null : 'See all', onAction: widget.onLibrary),
                if (snapshot.hasError)
                  _RetryNotice(error: snapshot.error, onRetry: widget.onRetry)
                else if (!snapshot.hasData)
                  const SizedBox(height: 100, child: Center(child: CircularProgressIndicator()))
                else if (mine.isEmpty)
                  _emptyCourses(isAdmin)
                else
                  SizedBox(
                    height: 244,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: mine.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (_, i) => SizedBox(width: 250, child: CourseCard(course: mine[i], onTap: () => widget.onCourse(mine[i]))),
                    ),
                  ),
                _sectionTitle(isAdmin ? 'Online courses (student view)' : 'Online courses', action: 'See all', onAction: widget.onExplore),
                FutureBuilder<List<AcademyData>>(
                  future: _catalog,
                  builder: (context, snap) {
                    if (snap.hasError) return _RetryNotice(error: snap.error, onRetry: _reloadCatalog);
                    if (!snap.hasData) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
                    final list = snap.data!;
                    if (list.isEmpty) return Text('New courses are coming soon.', style: TextStyle(color: blueGrey));
                    return SizedBox(
                      height: 222,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (_, i) => SizedBox(width: 250, child: ShopTile(course: list[i], onChanged: _reloadCatalog)),
                      ),
                    );
                  },
                ),
                _sectionTitle('Quick links'),
                _quickLinks(context, isAdmin),
                _sectionTitle('Learn with practical visuals'),
                SizedBox(
                  height: 176,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: const [
                      _HomePhotoCard(
                        image: 'assets/images/ac_outdoor_service_demo.jpg',
                        title: 'AC servicing',
                        subtitle: 'Outdoor unit and gauges',
                      ),
                      SizedBox(width: 12),
                      _HomePhotoCard(
                        image: 'assets/images/ac_outdoor_repair_demo.jpg',
                        title: 'Practical repair',
                        subtitle: 'Tools and troubleshooting',
                      ),
                    ],
                  ),
                ),
              ])),
            ],
          ),
        );
      },
    );
  }

  Widget _emptyCourses(bool isAdmin) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
        child: isAdmin
            ? const Text('No courses yet.')
            : Row(children: [
                Icon(Icons.school_outlined, color: blue, size: 34),
                const SizedBox(width: 12),
                const Expanded(child: Text('You have not joined a course yet. Pick one below: watch the intro and free lessons first.')),
              ]),
      );

  Widget _quickLinks(BuildContext context, bool isAdmin) {
    final links = <(IconData, String, String, VoidCallback)>[
      (Icons.description_outlined, 'Study notes', 'PDFs by chapter', widget.onNotes),
      if (isAdmin)
        (Icons.receipt_long_outlined, 'Payments', 'Verify UPI payments',
            () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyPaymentsScreen(admin: true))))
      else
        (Icons.receipt_long_outlined, 'My payments', 'Status and receipts',
            () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyPaymentsScreen()))),
      (Icons.support_agent_outlined, isAdmin ? 'Support inbox' : 'Help & support', isAdmin ? 'Reply to students' : 'We reply on chat',
          () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SupportScreen(admin: isAdmin)))),
      (ThemeController.icon(ThemeController.mode.value), 'Appearance', ThemeController.label(ThemeController.mode.value),
          () => pickTheme(context)),
    ];
    return LayoutBuilder(builder: (context, box) {
      final cols = box.maxWidth >= 600 ? 4 : 2;
      final w = (box.maxWidth - 10 * (cols - 1)) / cols;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (icon, title, sub, onTap) in links)
          SizedBox(
            width: w,
            child: Material(
              color: surface,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: paleBlue, borderRadius: BorderRadius.circular(12)),
                      child: Icon(icon, color: blue, size: 22),
                    ),
                    const SizedBox(height: 10),
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: ink)),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: blueGrey)),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }

  Widget _hero(Course? firstCourse, bool isAdmin) => Container(
        height: 250,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: brandNavy, borderRadius: BorderRadius.circular(24)),
        child: Stack(fit: StackFit.expand, children: [
          Image.asset(
            'assets/images/ac_technician_demo.jpg',
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(color: brandNavy, child: const Icon(Icons.ac_unit, color: Colors.white24, size: 120)),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xE6123B67), Color(0xB3123B67), Color(0x10123B67)],
                stops: [0, .58, 1],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .18), borderRadius: BorderRadius.circular(30)),
                child: const Text('AC · FRIDGE · WASHER · RO · GEYSER · CHIMNEY',
                    style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold, letterSpacing: .6)),
              ),
              const SizedBox(height: 8),
              const IsoBadge(onBrand: true),
              const Spacer(),
              const Text('Become a skilled\nappliance technician.',
                  style: TextStyle(color: Colors.white, fontSize: 23, height: 1.12, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('Hindi video lessons · PDF notes · support', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: firstCourse == null ? widget.onExplore : () => widget.onCourse(firstCourse),
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: brandNavy, visualDensity: VisualDensity.compact),
                icon: const Icon(Icons.play_arrow_rounded, size: 19),
                label: Text(firstCourse == null ? 'Browse online courses' : 'Continue learning'),
              ),
            ]),
          ),
        ]),
      );
}

class _HomePhotoCard extends StatelessWidget {
  final String image;
  final String title;
  final String subtitle;

  const _HomePhotoCard({required this.image, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 250,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(fit: StackFit.expand, children: [
            Image.asset(image,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(color: paleBlue, child: Icon(Icons.ac_unit, color: blue, size: 48))),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xCC102A43)],
                  stops: [.35, 1],
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 12,
              bottom: 13,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 3),
                Text(subtitle, style: const TextStyle(color: Colors.white70, fontSize: 11)),
              ]),
            ),
          ]),
        ),
      );
}

class CoursesScreen extends StatelessWidget {
  final Stream<List<Course>> coursesStream;
  final bool isAdmin;
  final VoidCallback onRetry;
  final ValueChanged<Course> onCourse;

  const CoursesScreen({
    super.key,
    required this.coursesStream,
    required this.isAdmin,
    required this.onRetry,
    required this.onCourse,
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
              Text(isAdmin ? 'All courses' : 'My Courses', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: navy)),
              const SizedBox(height: 4),
              Text('Choose a course and learn at your own pace.', style: TextStyle(color: blueGrey)),
              const SizedBox(height: 16),
              if (courses.isEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
                  child: Text(isAdmin ? 'No courses yet.' : _noAssignedCourses),
                )
              else
                CourseGrid(courses: courses, onCourse: onCourse),
            ])),
          ]);
        },
      );
}

/// One column of wide cards on phones, a grid of thumbnail cards on tablets.
class CourseGrid extends StatelessWidget {
  final List<Course> courses;
  final ValueChanged<Course> onCourse;
  const CourseGrid({super.key, required this.courses, required this.onCourse});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth >= 700 ? 3 : (box.maxWidth >= 460 ? 2 : 1);
        if (cols == 1) {
          return Column(children: [
            for (final c in courses)
              Padding(padding: const EdgeInsets.only(bottom: 12), child: CourseCard(course: c, horizontal: true, onTap: () => onCourse(c))),
          ]);
        }
        final w = (box.maxWidth - 12 * (cols - 1)) / cols;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (final c in courses) SizedBox(width: w, height: w * 9 / 16 + 96, child: CourseCard(course: c, onTap: () => onCourse(c))),
        ]);
      });
}

class CourseCard extends StatelessWidget {
  final Course course;
  final VoidCallback onTap;
  final bool horizontal;
  const CourseCard({super.key, required this.course, required this.onTap, this.horizontal = false});

  @override
  Widget build(BuildContext context) {
    final thumb = Thumb(url: course.thumbnailUrl, title: course.title, radius: horizontal ? 12 : 0);
    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: line)),
          child: horizontal
              ? Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(children: [
                    SizedBox(width: 128, child: thumb),
                    const SizedBox(width: 12),
                    Expanded(child: _courseText()),
                    Icon(Icons.chevron_right, color: blue),
                  ]),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  thumb,
                  Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 12), child: _courseText()),
                ]),
        ),
      ),
    );
  }

  Widget _courseText() => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(course.title,
            maxLines: horizontal ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: ink, fontSize: 15)),
        if (course.subtitle.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(course.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: blueGrey, fontSize: 11)),
        ],
        const SizedBox(height: 7),
        if (course.completedLessons != null && course.lessons > 0) ...[
          ProgressLine(done: course.completedLessons!, total: course.lessons, compact: true),
        ] else
        Row(children: [
          Icon(Icons.play_circle_outline, size: 14, color: blue),
          const SizedBox(width: 4),
          Text('${course.lessons} lesson${course.lessons == 1 ? '' : 's'}', style: TextStyle(fontSize: 11, color: blueGrey)),
          const Spacer(),
          Flexible(child: Text(course.duration, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: blueGrey))),
        ]),
      ]);
}

class ProfileScreen extends StatelessWidget {
  final bool isAdmin;
  final VoidCallback onLibrary;

  const ProfileScreen({super.key, required this.isAdmin, required this.onLibrary});

  Future<void> _signOut(BuildContext context) async {
    Navigator.of(context).popUntil((route) => route.isFirst);
    await Api.instance.logout();
  }

  Future<void> _changePassword(BuildContext context) async {
    final hasPassword = Api.instance.session.value?.hasPassword ?? true;
    final current = TextEditingController(), next = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(hasPassword ? 'Change password' : 'Set a password'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (hasPassword) ...[
            TextField(controller: current, obscureText: true, decoration: const InputDecoration(labelText: 'Current password')),
            const SizedBox(height: 10),
          ] else
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text('You sign in with Google. A password lets you also sign in with your email.'),
            ),
          TextField(
              controller: next,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'New password', helperText: 'At least 8 characters')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Change')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await Api.instance.changePassword(current.text, next.text);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed. Other devices were signed out.')));
      }
    } catch (error) {
      if (context.mounted) showAcademyError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Api.instance.session.value;
    final email = user?.email ?? 'No email available';
    final name = (user?.name.isNotEmpty ?? false) ? user!.name : (isAdmin ? 'Academy Administrator' : 'Academy Student');
    Widget tile(IconData icon, String title, VoidCallback onTap, {Widget? subtitle}) =>
        ListTile(leading: Icon(icon, color: blue), title: Text(title), subtitle: subtitle, onTap: onTap);

    return ListView(padding: const EdgeInsets.all(20), children: [
      readable(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => changeAvatar(context),
            child: Stack(children: [
              const UserAvatar(radius: 46),
              Positioned(
                right: 0,
                bottom: 0,
                child: CircleAvatar(radius: 15, backgroundColor: blue, child: const Icon(Icons.photo_camera, size: 16, color: Colors.white)),
              ),
            ]),
          ),
        ),
        Center(child: TextButton(onPressed: () => changeAvatar(context), child: const Text('Change photo'))),
        Center(child: Text(name, style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: ink))),
        Center(child: Text(email, style: TextStyle(color: blueGrey))),
        const SizedBox(height: 6),
        Center(
          child: Text(isAdmin ? 'Account role: ADMIN' : 'Account role: STUDENT',
              style: TextStyle(color: isAdmin ? blue : blueGrey, fontWeight: FontWeight.w700, fontSize: 12)),
        ),
        const SizedBox(height: 22),
        tile(Icons.menu_book_outlined, 'My learning', onLibrary),
        if (!isAdmin) ...[
          tile(Icons.edit_outlined, 'Edit profile',
              () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProfileForm())),
              subtitle: Text([user?.phone.isNotEmpty == true ? '+${user!.phone}' : '', user?.city ?? '']
                  .where((e) => e.isNotEmpty)
                  .join(' · '))),
          tile(Icons.receipt_long_outlined, 'My payments',
              () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyPaymentsScreen()))),
        ],
        ValueListenableBuilder<String>(
          valueListenable: ThemeController.mode,
          builder: (context, m, _) =>
              tile(ThemeController.icon(m), 'Appearance', () => pickTheme(context), subtitle: Text(ThemeController.label(m))),
        ),
        tile(Icons.system_update_outlined, 'Check for updates', () => checkForUpdate(context),
            subtitle: FutureBuilder<int>(
              future: installedVersionCode(),
              builder: (_, v) => Text(v.hasData ? 'Installed build ${v.data}' : ''),
            )),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: ComingSoonTile(
            icon: Icons.shop_outlined,
            title: 'Google Play Store',
            text: 'The app is coming to the Play Store. Until then, updates arrive inside the app.',
          ),
        ),
        tile(Icons.password_outlined, (user?.hasPassword ?? true) ? 'Change password' : 'Set a password', () => _changePassword(context)),
        tile(Icons.support_agent_outlined, isAdmin ? 'Support inbox' : 'Help & support',
            () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SupportScreen(admin: isAdmin)))),
        tile(Icons.privacy_tip_outlined, 'Privacy policy', () => openLegal('privacy')),
        tile(Icons.description_outlined, 'Terms of use', () => openLegal('terms')),
        tile(Icons.currency_rupee, 'Refund & cancellation policy', () => openLegal('refund-policy')),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: () => _signOut(context), icon: const Icon(Icons.logout), label: const Text('Sign out')),
        if (!isAdmin) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => deleteMyAccount(context),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFD93025)),
            icon: const Icon(Icons.delete_forever_outlined),
            label: const Text('Delete my account'),
          ),
        ],
        const SizedBox(height: 16),
        const Center(child: AgencyCredit(detailed: true)),
      ])),
    ]);
  }
}

/// Forgot password: email → 6-digit code → new password (then signed in).
class ForgotPasswordScreen extends StatefulWidget {
  final String email;
  const ForgotPasswordScreen({super.key, this.email = ''});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController(), _password = TextEditingController(), _confirm = TextEditingController();
  bool _sent = false, _busy = false, _hide = true;
  String? _error;

  @override
  void dispose() {
    for (final c in [_email, _code, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await job();
    } on AcademyException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Something went wrong. Check your internet and try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() => _run(() async {
        final email = _email.text.trim();
        if (!email.contains('@')) throw const AcademyException('Enter the email you signed up with.');
        await Api.instance.forgotPassword(email);
        _sent = true;
      });

  Future<void> _reset() => _run(() async {
        final code = _code.text.replaceAll(RegExp(r'\D'), '');
        if (code.length != 6) throw const AcademyException('Enter the 6-digit code from the email.');
        if (_password.text.length < 8) throw const AcademyException('The new password needs at least 8 characters.');
        if (_password.text != _confirm.text) throw const AcademyException('The two passwords do not match.');
        await Api.instance.resetPassword(_email.text.trim(), code, _password.text);
        if (mounted) Navigator.of(context).pop(true);
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Forgot password')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Icon(_sent ? Icons.mark_email_read_outlined : Icons.lock_reset, size: 56, color: blue),
                  const SizedBox(height: 14),
                  Text(
                    _sent
                        ? 'If an account exists for ${_email.text.trim()}, we emailed it a 6-digit code. It works for 30 minutes. Check the Spam folder too.'
                        : 'Enter your email. We will send you a code to set a new password.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: blueGrey, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _email,
                    enabled: !_sent,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email_outlined), border: OutlineInputBorder()),
                  ),
                  if (_sent) ...[
                    const SizedBox(height: 14),
                    TextField(
                      controller: _code,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.w700),
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(labelText: '6-digit code', counterText: '', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _password,
                      obscureText: _hide,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: 'New password (min 8 characters)',
                        prefixIcon: const Icon(Icons.lock_outline),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => _hide = !_hide),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _confirm,
                      obscureText: _hide,
                      decoration: const InputDecoration(
                          labelText: 'Repeat new password', prefixIcon: Icon(Icons.lock_outline), border: OutlineInputBorder()),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFD93025))),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : (_sent ? _reset : _sendCode),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    child: _busy
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_sent ? 'Set new password' : 'Email me a code'),
                  ),
                  if (_sent)
                    TextButton(
                      onPressed: _busy ? null : _sendCode,
                      child: const Text('Send a new code'),
                    ),
                ]),
              ),
            ),
          ),
        ),
      );
}
