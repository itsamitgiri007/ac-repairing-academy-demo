import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

part 'academy/admin.dart';
part 'academy/api.dart';
part 'academy/catalogue.dart';
part 'academy/profile.dart';
part 'academy/service.dart';
part 'academy/shop.dart';
part 'academy/student.dart';
part 'academy/support.dart';
part 'academy/update.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(Analytics.init());
  runApp(const AcademyApp());
}

const navy = Color(0xFF123B67);
const blue = Color(0xFF1976D2);
const paleBlue = Color(0xFFEAF4FF);
const ink = Color(0xFF182B3D);
const blueGrey = Color(0xFF66788A);

class AcademyApp extends StatelessWidget {
  const AcademyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AC Repairing Academy',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF7FAFE),
        colorScheme: ColorScheme.fromSeed(seedColor: blue, primary: blue),
        appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFF7FAFE), foregroundColor: ink),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFFDCE7F2))),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFFDCE7F2))),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: blue, width: 1.5)),
        ),
      ),
      home: const AcademySession(),
    );
  }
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

  const Course(
    this.title,
    this.subtitle,
    this.duration,
    this.icon,
    this.lessons, {
    this.id,
    this.thumbnailUrl,
    this.order = 0,
  });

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

  bool _obscurePassword = true;
  bool _isRegistering = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _nameController.dispose();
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

    if (email.isEmpty || password.isEmpty) {
      _showMessage('Enter your email address and password.');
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
            .register(email, password, _nameController.text.trim());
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

  // TODO(email): self-service reset needs an email provider (see CLAUDE.md).
  void _sendPasswordReset() => showDialog<void>(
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
                    Container(
                      height: 88,
                      width: 88,
                      decoration: BoxDecoration(
                        color: navy,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: const Icon(Icons.ac_unit,
                          color: Colors.white, size: 52),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'AC Repairing\nAcademy',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 30,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                        color: navy,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Learn practical AC repair skills, one lesson at a time.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: blueGrey, fontSize: 15),
                    ),
                    const SizedBox(height: 36),
                    Text(
                      _isRegistering ? 'Create your account' : 'Welcome back',
                      style: const TextStyle(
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
                      style: const TextStyle(color: Colors.blueGrey),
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
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email address',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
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
                        backgroundColor: blue,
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
                    const Text(
                      'Your sign-in is encrypted end to end.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.blueGrey,
                        fontSize: 11,
                        letterSpacing: .2,
                      ),
                    ),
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

class MainShell extends StatefulWidget {
  final bool isAdmin;
  const MainShell({super.key, required this.isAdmin});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int selected = 0;
  late Stream<List<Course>> _coursesStream;

  void _retryCourses() => setState(() {
        _coursesStream = watchCatalogue();
      });

  int get _notesIndex => 3;

  void _select(int tab) => setState(() {
        selected = tab;
      });

  void _openLibrary() => _select(1);

  @override
  void initState() {
    super.initState();
    _coursesStream = watchCatalogue();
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
        onNotes: () => _select(_notesIndex),
        onLibrary: _openLibrary,
        onExplore: () => _select(2),
      ),
      CoursesScreen(
        coursesStream: _coursesStream,
        isAdmin: isAdmin,
        onRetry: _retryCourses,
        onCourse: openCourse,
      ),
      if (isAdmin) const AdminDashboardScreen() else const ExploreScreen(),
      StudentLibraryScreen(
          isAdmin: isAdmin,
          notesOnly: true,
          coursesStream: _coursesStream,
          onRetry: _retryCourses),
      ProfileScreen(
        isAdmin: isAdmin,
        onLibrary: _openLibrary,
      ),
    ];

    final destinations = <NavigationDestination>[
      const NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: 'Home'),
      NavigationDestination(
          icon: const Icon(Icons.menu_book_outlined),
          selectedIcon: const Icon(Icons.menu_book),
          label: isAdmin ? 'Courses' : 'My Courses'),
      if (isAdmin)
        const NavigationDestination(
            icon: Icon(Icons.admin_panel_settings_outlined),
            selectedIcon: Icon(Icons.admin_panel_settings),
            label: 'Admin')
      else
        const NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront),
            label: 'Explore'),
      const NavigationDestination(
          icon: Icon(Icons.description_outlined),
          selectedIcon: Icon(Icons.description),
          label: 'Notes'),
      const NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Profile'),
    ];

    // Clamp the selected tab if the role changes or the tab list differs.
    final safeSelected = selected < 0
        ? 0
        : (selected >= pages.length ? pages.length - 1 : selected);
    return Scaffold(
      body: IndexedStack(index: safeSelected, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeSelected,
        onDestinationSelected: _select,
        backgroundColor: Colors.white,
        indicatorColor: paleBlue,
        destinations: destinations,
      ),
    );
  }

  void openCourse(Course course) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => StudentCourseScreen(course: course)),
      );
}

class HomeScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return StreamBuilder<List<Course>>(
      stream: coursesStream,
      builder: (context, snapshot) {
        final studentCourses = snapshot.data ?? const <Course>[];
        final firstCourse =
            studentCourses.isNotEmpty ? studentCourses.first : null;

        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: [
              const Row(
                children: [
                  CircleAvatar(
                    backgroundColor: paleBlue,
                    child: Icon(Icons.ac_unit, color: blue),
                  ),
                  SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AC REPAIRING ACADEMY',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: navy,
                            letterSpacing: .5,
                          ),
                        ),
                        Text(
                          'Practical skills for your future',
                          style: TextStyle(color: blueGrey, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                height: 238,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: navy,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/images/ac_technician_demo.jpg',
                      fit: BoxFit.cover,
                      alignment: Alignment.center,
                      errorBuilder: (_, __, ___) => Container(
                        color: navy,
                        child: const Icon(Icons.ac_unit,
                            color: Colors.white24, size: 120),
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Color(0xE6123B67),
                            Color(0xB3123B67),
                            Color(0x10123B67)
                          ],
                          stops: [0, .58, 1],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 22, 18, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .18),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Text(
                              isAdmin ? 'WELCOME, ADMIN' : 'WELCOME, STUDENT',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: .8,
                              ),
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'Build your AC repairing skills.',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 25,
                              height: 1.12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Learn through practical lessons.',
                            style:
                                TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: firstCourse == null
                                ? (isAdmin ? null : onExplore)
                                : () => onCourse(firstCourse),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: navy,
                              visualDensity: VisualDensity.compact,
                            ),
                            icon:
                                const Icon(Icons.play_arrow_rounded, size: 19),
                            label: Text(firstCourse == null && !isAdmin
                                ? 'Explore courses'
                                : 'Start learning'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isAdmin ? 'Explore courses' : 'My Courses',
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w800, color: ink),
                  ),
                  Text(
                    snapshot.hasData
                        ? '${studentCourses.length} courses'
                        : 'Loading…',
                    style: const TextStyle(
                        color: blue, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (snapshot.hasError)
                _RetryNotice(error: snapshot.error, onRetry: onRetry)
              else if (!snapshot.hasData)
                const SizedBox(
                    height: 100,
                    child: Center(child: CircularProgressIndicator()))
              else if (studentCourses.isEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16)),
                  child: isAdmin
                      ? const Text('No courses yet.')
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('You have not joined a course yet.'),
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              onPressed: onExplore,
                              icon: const Icon(Icons.storefront_outlined),
                              label: const Text('Explore courses'),
                            ),
                          ],
                        ),
                )
              else
                SizedBox(
                  height: 174,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: studentCourses.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, i) => SizedBox(
                      width: 230,
                      child: CourseCard(
                        course: studentCourses[i],
                        onTap: () => onCourse(studentCourses[i]),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              const Text(
                'Learn with practical visuals',
                style: TextStyle(
                    fontSize: 19, fontWeight: FontWeight.w800, color: ink),
              ),
              const SizedBox(height: 5),
              const Text(
                'See the equipment and repair work covered in training.',
                style: TextStyle(color: blueGrey, fontSize: 12),
              ),
              const SizedBox(height: 12),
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
              const SizedBox(height: 22),
              if (!isAdmin) ...[
                OutlinedButton.icon(
                  onPressed: onExplore,
                  icon: const Icon(Icons.storefront_outlined),
                  label: const Text('Explore all courses'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const SupportScreen())),
                  icon: const Icon(Icons.support_agent_outlined),
                  label: const Text('Help & support'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                onPressed: onLibrary,
                icon: const Icon(Icons.school_outlined),
                label: const Text('My learning'),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: onNotes,
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: paleBlue,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFDCEBFA)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14)),
                        child: const Icon(Icons.menu_book_rounded,
                            color: blue, size: 27),
                      ),
                      const SizedBox(width: 13),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Study notes',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: navy)),
                            SizedBox(height: 3),
                            Text('View PDF notes for your enrolled courses',
                                style:
                                    TextStyle(color: blueGrey, fontSize: 11)),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios,
                          size: 15, color: blue),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HomePhotoCard extends StatelessWidget {
  final String image;
  final String title;
  final String subtitle;

  const _HomePhotoCard({
    required this.image,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 250,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              image,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                color: paleBlue,
                child: const Icon(Icons.ac_unit, color: blue, size: 48),
              ),
            ),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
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
  Widget build(BuildContext context) {
    return SafeArea(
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

          final studentCourses = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                isAdmin ? 'All courses' : 'My Courses',
                style: const TextStyle(
                    fontSize: 26, fontWeight: FontWeight.w800, color: navy),
              ),
              const SizedBox(height: 6),
              const Text(
                'Choose a course and learn at your own pace.',
                style: TextStyle(color: Colors.blueGrey),
              ),
              const SizedBox(height: 18),
              if (studentCourses.isEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16)),
                  child: Text(isAdmin ? 'No courses yet.' : _noAssignedCourses),
                )
              else
                ...studentCourses.map(
                  (course) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: CourseCard(
                      course: course,
                      onTap: () => onCourse(course),
                      horizontal: true,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class CourseCard extends StatelessWidget {
  final Course course;
  final VoidCallback onTap;
  final bool horizontal;
  const CourseCard(
      {super.key,
      required this.course,
      required this.onTap,
      this.horizontal = false});
  @override
  Widget build(BuildContext context) {
    final fallback = Icon(course.icon, color: blue, size: 27);
    final url = Uri.tryParse(course.thumbnailUrl ?? '');
    final iconBox = Container(
      height: 52,
      width: 52,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
          color: paleBlue, borderRadius: BorderRadius.circular(15)),
      child: url != null && url.scheme == 'https' && url.host.isNotEmpty
          ? Image.network(url.toString(),
              fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback)
          : fallback,
    );
    return Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE3ECF5))),
                child: horizontal
                    ? Row(children: [
                        iconBox,
                        const SizedBox(width: 14),
                        Expanded(child: _courseText()),
                        const Icon(Icons.chevron_right, color: blue)
                      ])
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Row(children: [
                              iconBox,
                              const Spacer(),
                              const Icon(Icons.arrow_outward,
                                  color: blue, size: 18)
                            ]),
                            const Spacer(),
                            _courseText()
                          ]))));
  }

  Widget _courseText() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(course.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontWeight: FontWeight.w800, color: ink, fontSize: 15)),
        const SizedBox(height: 4),
        Text(course.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.blueGrey, fontSize: 11)),
        const SizedBox(height: 9),
        Row(children: [
          const Icon(Icons.play_circle_outline, size: 14, color: blue),
          const SizedBox(width: 4),
          Text('${course.lessons} lessons',
              style: const TextStyle(fontSize: 11, color: blueGrey)),
          const Spacer(),
          Text(course.duration,
              style: const TextStyle(fontSize: 11, color: blueGrey))
        ])
      ]);
}

class ProfileScreen extends StatelessWidget {
  final bool isAdmin;
  final VoidCallback onLibrary;

  const ProfileScreen(
      {super.key, required this.isAdmin, required this.onLibrary});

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
            TextField(
                controller: current,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Current password')),
            const SizedBox(height: 10),
          ] else
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text('You sign in with Google. A password lets you also sign in with your email.'),
            ),
          TextField(
              controller: next,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'New password', helperText: 'At least 8 characters')),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Change')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await Api.instance.changePassword(current.text, next.text);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Password changed. Other devices were signed out.')));
      }
    } catch (error) {
      if (context.mounted) showAcademyError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Api.instance.session.value;
    final email = user?.email ?? 'No email available';

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'My profile',
            style: TextStyle(
                fontSize: 26, fontWeight: FontWeight.w800, color: navy),
          ),
          const SizedBox(height: 22),
          const Center(
            child: CircleAvatar(
              radius: 42,
              backgroundColor: paleBlue,
              child: Icon(Icons.person, color: blue, size: 44),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              (user?.name.isNotEmpty ?? false)
                  ? user!.name
                  : (isAdmin ? 'Academy Administrator' : 'Academy Student'),
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
          ),
          Center(
            child: Text(email, style: const TextStyle(color: Colors.blueGrey)),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              isAdmin ? 'Account role: ADMIN' : 'Account role: STUDENT',
              style: TextStyle(
                color: isAdmin ? blue : blueGrey,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(height: 4),
          const SizedBox(height: 22),
          ListTile(
            leading: const Icon(Icons.menu_book_outlined, color: blue),
            title: const Text('My learning'),
            onTap: onLibrary,
          ),
          if (!isAdmin) ...[
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: blue),
              title: const Text('Edit profile'),
              subtitle: Text([user?.phone.isNotEmpty == true ? '+${user!.phone}' : '', user?.city ?? '']
                  .where((e) => e.isNotEmpty)
                  .join(' · ')),
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ProfileForm())),
            ),
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined, color: blue),
              title: const Text('My payments'),
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const MyPaymentsScreen())),
            ),
          ],
          ListTile(
            leading: const Icon(Icons.system_update_outlined, color: blue),
            title: const Text('Check for updates'),
            subtitle: FutureBuilder<int>(
              future: installedVersionCode(),
              builder: (_, v) => Text(v.hasData ? 'Installed build ${v.data}' : ''),
            ),
            onTap: () => checkForUpdate(context),
          ),
          ListTile(
            leading: const Icon(Icons.password_outlined, color: blue),
            title: Text((user?.hasPassword ?? true) ? 'Change password' : 'Set a password'),
            onTap: () => _changePassword(context),
          ),
          ListTile(
            leading: const Icon(Icons.support_agent_outlined, color: blue),
            title: Text(isAdmin ? 'Support inbox' : 'Help & support'),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => SupportScreen(admin: isAdmin))),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _signOut(context),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}
