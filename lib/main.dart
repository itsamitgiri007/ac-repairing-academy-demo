import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';

part 'academy/admin.dart';
part 'academy/service.dart';
part 'academy/spark.dart';
part 'academy/student.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  FirebaseFirestore.instance.settings =
      const Settings(persistenceEnabled: false);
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
  final String? firestoreId;
  final String? thumbnailUrl;
  final int order;

  const Course(
    this.title,
    this.subtitle,
    this.duration,
    this.icon,
    this.lessons, {
    this.firestoreId,
    this.thumbnailUrl,
    this.order = 0,
  });

  factory Course.fromFirestore(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    return Course.fromData(document.id, document.data());
  }

  factory Course.fromData(String id, Map<String, dynamic> data) {
    return Course(
      (data['title'] ?? 'Untitled course').toString(),
      (data['subtitle'] ?? '').toString(),
      (data['duration'] ?? '').toString(),
      Icons.ac_unit,
      _catalogueNumber(data['lessons']),
      firestoreId: id,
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
  final _auth = FirebaseAuth.instance;

  bool _obscurePassword = true;
  bool _isRegistering = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _authErrorMessage(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email or password is incorrect.';
      case 'email-already-in-use':
        return 'An account already exists with this email.';
      case 'weak-password':
        return 'Please choose a stronger password (at least 6 characters).';
      case 'network-request-failed':
        return 'Network error. Check your internet connection and try again.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'operation-not-allowed':
        return 'Email/Password sign-in is not enabled in Firebase Authentication.';
      default:
        return error.message ?? 'Authentication failed. Please try again.';
    }
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      _showMessage('Enter your email address and password.');
      return;
    }
    if (_isRegistering && password.length < 6) {
      _showMessage('Password must be at least 6 characters.');
      return;
    }
    if (_isRegistering && password != _confirmPasswordController.text) {
      _showMessage('The passwords do not match.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      if (_isRegistering) {
        await _auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      } else {
        await _auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      }
    } on FirebaseAuthException catch (error) {
      _showMessage(_authErrorMessage(error));
    } catch (error) {
      _showMessage('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendPasswordReset() async {
    final email = _emailController.text.trim().toLowerCase();
    if (email.isEmpty) {
      _showMessage('Enter your email address first.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      await _auth.sendPasswordResetEmail(email: email);
      _showMessage('Password reset email sent. Check your inbox.');
    } on FirebaseAuthException catch (error) {
      _showMessage(_authErrorMessage(error));
    } catch (_) {
      _showMessage('Could not send the reset email. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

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
                      'Your account is securely managed by Firebase.',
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

Future<bool> _hasAdminRole({GetOptions? options}) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return false;

  final doc = await FirebaseFirestore.instance
      .collection('users')
      .doc(user.uid)
      .get(options);
  final role = doc.data()?['role'];
  return FirebaseAuth.instance.currentUser?.uid == user.uid &&
      _activeProfile(doc.data()) &&
      isAdministratorRole(role);
}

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
        _coursesStream = _SparkAcademy(FirebaseAuth.instance.currentUser!.uid)
            .watchCatalogue(admin: widget.isAdmin);
      });

  int get _notesIndex => widget.isAdmin ? 3 : 2;

  void _select(int tab) => setState(() {
        selected = tab;
      });

  void _openLibrary() => _select(1);

  @override
  void initState() {
    super.initState();
    _coursesStream = _SparkAcademy(FirebaseAuth.instance.currentUser!.uid)
        .watchCatalogue(admin: widget.isAdmin);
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
      ),
      CoursesScreen(
        coursesStream: _coursesStream,
        isAdmin: isAdmin,
        onRetry: _retryCourses,
        onCourse: openCourse,
      ),
      if (isAdmin) const AdminDashboardScreen(),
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
            label: 'Admin'),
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

  const HomeScreen({
    super.key,
    required this.coursesStream,
    required this.isAdmin,
    required this.onRetry,
    required this.onCourse,
    required this.onNotes,
    required this.onLibrary,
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
                                ? null
                                : () => onCourse(firstCourse),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: navy,
                              visualDensity: VisualDensity.compact,
                            ),
                            icon:
                                const Icon(Icons.play_arrow_rounded, size: 19),
                            label: const Text('Start learning'),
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
                  child: Text(isAdmin ? 'No courses yet.' : _noAssignedCourses),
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

class VideoPlayerScreen extends StatefulWidget {
  final String title;
  final String assetPath;

  const VideoPlayerScreen({
    super.key,
    required this.title,
    required this.assetPath,
  });

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  late final VideoPlayerController _controller;
  late final Future<void> _initializeVideo;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.asset(widget.assetPath);
    _initializeVideo = _controller.initialize().then((_) {
      _controller.setLooping(false);
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatDuration(Duration duration) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(duration.inMinutes)}:${two(duration.inSeconds.remainder(60))}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(16),
            ),
            clipBehavior: Clip.antiAlias,
            child: FutureBuilder<void>(
              future: _initializeVideo,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Could not load the demo video. Check that the MP4 exists in assets/videos and is listed in pubspec.yaml.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  );
                }
                if (snapshot.connectionState != ConnectionState.done ||
                    !_controller.value.isInitialized) {
                  return const AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                  );
                }
                return AspectRatio(
                  aspectRatio: _controller.value.aspectRatio,
                  child: VideoPlayer(_controller),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          FutureBuilder<void>(
            future: _initializeVideo,
            builder: (context, snapshot) {
              if (snapshot.hasError || !_controller.value.isInitialized) {
                return const SizedBox.shrink();
              }
              return Column(
                children: [
                  VideoProgressIndicator(
                    _controller,
                    allowScrubbing: true,
                    colors: const VideoProgressColors(
                      playedColor: blue,
                      bufferedColor: Colors.blueGrey,
                      backgroundColor: Color(0xFFDCE7F2),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ValueListenableBuilder<VideoPlayerValue>(
                        valueListenable: _controller,
                        builder: (context, value, child) => Text(
                          '${_formatDuration(value.position)} / ${_formatDuration(value.duration)}',
                          style: const TextStyle(color: blueGrey, fontSize: 12),
                        ),
                      ),
                      const Spacer(),
                      ValueListenableBuilder<VideoPlayerValue>(
                        valueListenable: _controller,
                        builder: (context, value, child) => IconButton.filled(
                          onPressed: () {
                            if (value.isPlaying) {
                              _controller.pause();
                            } else {
                              _controller.play();
                            }
                          },
                          icon: Icon(
                            value.isPlaying ? Icons.pause : Icons.play_arrow,
                          ),
                          style: IconButton.styleFrom(
                            backgroundColor: blue,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          Text(
            widget.title,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: navy,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'AC filter cleaning sample lesson. This demo is stored in the app and can play without an internet connection. Full course videos can be added later when video hosting is ready.',
            style: TextStyle(color: blueGrey, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class ProfileScreen extends StatelessWidget {
  final bool isAdmin;
  final VoidCallback onLibrary;

  const ProfileScreen(
      {super.key, required this.isAdmin, required this.onLibrary});

  Future<void> _signOut(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    if (!context.mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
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
              isAdmin ? 'Academy Administrator' : 'Academy Student',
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
          ListTile(
            leading: const Icon(Icons.support_agent_outlined, color: blue),
            title: const Text('Help & support'),
            onTap: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Help & support'),
                content: SelectableText(_supportEmail.isEmpty
                    ? 'Contact the academy staff through your enrolment contact for account or course assistance.'
                    : 'For course or account assistance, email $_supportEmail.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'))
                ],
              ),
            ),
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
