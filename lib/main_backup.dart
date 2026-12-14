```
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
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
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFFF7FAFE), foregroundColor: ink),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFDCE7F2))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFDCE7F2))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: blue, width: 1.5)),
        ),
      ),
      home: const LoginScreen(),
    );
  }
}

class Course {
  final String title, subtitle, duration;
  final IconData icon;
  final int lessons;
  final String? firestoreId;

  const Course(
    this.title,
    this.subtitle,
    this.duration,
    this.icon,
    this.lessons, {
    this.firestoreId,
  });

  factory Course.fromFirestore(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    return Course(
      (data['title'] ?? 'Untitled course').toString(),
      (data['subtitle'] ?? '').toString(),
      (data['duration'] ?? '').toString(),
      Icons.ac_unit,
      (data['lessons'] as num?)?.toInt() ?? 0,
      firestoreId: document.id,
    );
  }
}

// Retained for the Notes screen's existing sample placeholders only.
// The Home and Courses screens now read live courses from Firestore.
const courses = <Course>[
  Course('AC Fundamentals', 'Understand how air conditioners work', '2h 30m', Icons.ac_unit, 8),
  Course('Window AC Repairing', 'Parts, servicing and common faults', '3h 15m', Icons.window, 10),
  Course('Split AC Repairing', 'Indoor and outdoor unit practicals', '4h 20m', Icons.home_work_outlined, 12),
  Course('AC Installation', 'Tools, fitting and installation process', '2h 45m', Icons.handyman_outlined, 7),
  Course('Gas Charging', 'Vacuuming, pressure and gas charging', '2h 10m', Icons.propane_tank_outlined, 6),
  Course('Electrical & PCB', 'Wiring, components and troubleshooting', '3h 40m', Icons.electrical_services, 9),
  Course('Advanced Troubleshooting', 'Diagnose difficult AC problems', '3h 50m', Icons.build_circle_outlined, 11),
];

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

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const MainShell()),
      );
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
                      child: const Icon(Icons.ac_unit, color: Colors.white, size: 52),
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


class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int selected = 0;
  late final Future<bool> _isAdminFuture;
  late final Stream<List<Course>> _coursesStream;

  @override
  void initState() {
    super.initState();
    _isAdminFuture = _loadAdminRole();
    _coursesStream = FirebaseFirestore.instance
        .collection('courses')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((document) => Course.fromFirestore(document))
            .toList());
  }

  Future<bool> _loadAdminRole() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      final role = doc.data()?['role']?.toString().trim().toLowerCase();
      debugPrint('ROLE CHECK email=${user.email} uid=${user.uid} '
          'documentExists=${doc.exists} role=$role');

      return role == 'admin';
    } catch (_) {
      // If the role cannot be verified, do not grant admin access.
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _isAdminFuture,
      builder: (context, snapshot) {
        final isAdmin = snapshot.data == true;
        final pages = [
          HomeScreen(
            coursesStream: _coursesStream,
            onCourse: openCourse,
            onNotes: () => setState(() => selected = isAdmin ? 3 : 2),
          ),
          CoursesScreen(
            coursesStream: _coursesStream,
            onCourse: openCourse,
          ),
          if (isAdmin) const AdminDashboardScreen(),
          const NotesScreen(),
          ProfileScreen(isAdmin: isAdmin),
        ];

        final destinations = <NavigationDestination>[
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          const NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Courses'),
          if (isAdmin)
            const NavigationDestination(icon: Icon(Icons.admin_panel_settings_outlined), selectedIcon: Icon(Icons.admin_panel_settings), label: 'Admin'),
          const NavigationDestination(icon: Icon(Icons.description_outlined), selectedIcon: Icon(Icons.description), label: 'Notes'),
          const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
        ];

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }

        // Clamp the selected tab if the role changes or the tab list differs.
        final safeSelected = selected < 0 ? 0 : (selected >= pages.length ? pages.length - 1 : selected);
        return Scaffold(
          body: IndexedStack(index: safeSelected, children: pages),
          bottomNavigationBar: NavigationBar(
            selectedIndex: safeSelected,
            onDestinationSelected: (i) => setState(() => selected = i),
            backgroundColor: Colors.white,
            indicatorColor: paleBlue,
            destinations: destinations,
          ),
        );
      },
    );
  }

  void openCourse(Course course) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => CourseDetailScreen(course: course)),
      );
}

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _firestore = FirebaseFirestore.instance;

  Future<void> _showAddCourseDialog() async {
    final titleController = TextEditingController();
    final subtitleController = TextEditingController();
    final durationController = TextEditingController();
    final lessonsController = TextEditingController(text: '8');
    final formKey = GlobalKey<FormState>();

    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add a course'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: titleController,
                  decoration: const InputDecoration(labelText: 'Course title'),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter a title' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: subtitleController,
                  decoration: const InputDecoration(labelText: 'Description'),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter a description' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: durationController,
                  decoration: const InputDecoration(labelText: 'Duration (e.g. 2h 30m)'),
                  validator: (v) => v == null || v.trim().isEmpty ? 'Enter duration' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: lessonsController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Number of lessons'),
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    return n == null || n < 1 ? 'Enter a valid lesson count' : null;
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Save course'),
          ),
        ],
      ),
    );

    if (shouldSave == true) {
      try {
        await _firestore.collection('courses').add({
          'title': titleController.text.trim(),
          'subtitle': subtitleController.text.trim(),
          'duration': durationController.text.trim(),
          'lessons': int.parse(lessonsController.text.trim()),
          'createdAt': FieldValue.serverTimestamp(),
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Course saved to Firebase.')),
          );
        }
      } on FirebaseException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not save course: ${e.message ?? e.code}')),
          );
        }
      }
    }

    titleController.dispose();
    subtitleController.dispose();
    durationController.dispose();
    lessonsController.dispose();
  }

  Future<void> _deleteCourse(String id) async {
    try {
      await _firestore.collection('courses').doc(id).delete();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Course deleted.')),
        );
      }
    } on FirebaseException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete course: ${e.message ?? e.code}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final courseStream = _firestore.collection('courses').orderBy('createdAt', descending: true).snapshots();
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Admin dashboard', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: navy)),
          const SizedBox(height: 6),
          const Text('Manage the academy course catalogue.', style: TextStyle(color: blueGrey)),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: paleBlue,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFDCEBFA)),
            ),
            child: Row(
              children: [
                const Icon(Icons.admin_panel_settings, color: blue, size: 32),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Administrator access', style: TextStyle(fontWeight: FontWeight.bold, color: navy)),
                      SizedBox(height: 3),
                      Text('You can add and remove courses stored in Firestore.', style: TextStyle(color: blueGrey, fontSize: 12)),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: _showAddCourseDialog,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text('Firebase courses', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 10),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: courseStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Could not load courses: ${snapshot.error}', style: const TextStyle(color: Colors.red));
              }
              if (!snapshot.hasData) {
                return const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()));
              }
              final docs = snapshot.data!.docs;
              if (docs.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: const Text('No Firebase courses yet. Tap Add to create your first course.'),
                );
              }
              return Column(
                children: docs.map((doc) {
                  final data = doc.data();
                  return Card(
                    color: Colors.white,
                    child: ListTile(
                      leading: const CircleAvatar(backgroundColor: paleBlue, child: Icon(Icons.menu_book, color: blue)),
                      title: Text(data['title']?.toString() ?? 'Untitled course'),
                      subtitle: Text('${data['duration'] ?? ''} • ${data['lessons'] ?? 0} lessons'),
                      trailing: IconButton(
                        tooltip: 'Delete course',
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () => _deleteCourse(doc.id),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 14),
          const Text(
            'Courses added here are stored in Firestore and appear automatically in the student Home and Courses screens.',
            style: TextStyle(color: blueGrey, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  final Stream<List<Course>> coursesStream;
  final ValueChanged<Course> onCourse;
  final VoidCallback onNotes;

  const HomeScreen({
    super.key,
    required this.coursesStream,
    required this.onCourse,
    required this.onNotes,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Course>>(
      stream: coursesStream,
      builder: (context, snapshot) {
        final studentCourses = snapshot.data ?? const <Course>[];
        final firstCourse = studentCourses.isNotEmpty ? studentCourses.first : null;

        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: paleBlue,
                    child: Icon(Icons.ac_unit, color: blue),
                  ),
                  const SizedBox(width: 11),
                  const Expanded(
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
                  IconButton(
                    onPressed: () {},
                    icon: const Icon(Icons.notifications_none),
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
                        child: const Icon(Icons.ac_unit, color: Colors.white24, size: 120),
                      ),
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
                      padding: const EdgeInsets.fromLTRB(20, 22, 18, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .18),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: const Text(
                              'WELCOME, STUDENT 👋',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: .8,
                              ),
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'Build your AC\\nrepairing skills.',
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
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: firstCourse == null ? null : () => onCourse(firstCourse),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: navy,
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.play_arrow_rounded, size: 19),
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
                  const Text(
                    'Explore courses',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: ink),
                  ),
                  Text(
                    snapshot.hasData ? '${studentCourses.length} courses' : 'Loading…',
                    style: const TextStyle(color: blue, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (snapshot.hasError)
                Text('Could not load courses: ${snapshot.error}', style: const TextStyle(color: Colors.red))
              else if (!snapshot.hasData)
                const SizedBox(height: 100, child: Center(child: CircularProgressIndicator()))
              else if (studentCourses.isEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: const Text('New courses will appear here when the academy adds them.'),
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
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: ink),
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
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                        child: const Icon(Icons.menu_book_rounded, color: blue, size: 27),
                      ),
                      const SizedBox(width: 13),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Study notes', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: navy)),
                            SizedBox(height: 3),
                            Text('Open course PDFs and revision material', style: TextStyle(color: blueGrey, fontSize: 11)),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios, size: 15, color: blue),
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
  final ValueChanged<Course> onCourse;

  const CoursesScreen({
    super.key,
    required this.coursesStream,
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
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load courses: ${snapshot.error}'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final studentCourses = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'All courses',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: navy),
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
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: const Text('No courses are available yet. Please check again soon.'),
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
  const CourseCard({super.key, required this.course, required this.onTap, this.horizontal = false});
  @override
  Widget build(BuildContext context) {
    final iconBox = Container(height: 52, width: 52, decoration: BoxDecoration(color: paleBlue, borderRadius: BorderRadius.circular(15)), child: Icon(course.icon, color: blue, size: 27));
    return Material(color: Colors.white, borderRadius: BorderRadius.circular(18), child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(18), child: Container(padding: const EdgeInsets.all(15), decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE3ECF5))), child: horizontal ? Row(children: [iconBox, const SizedBox(width: 14), Expanded(child: _courseText()), const Icon(Icons.chevron_right, color: blue)]) : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [iconBox, const Spacer(), const Icon(Icons.arrow_outward, color: blue, size: 18)]), const Spacer(), _courseText()]))));
  }
  Widget _courseText() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(course.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, color: ink, fontSize: 15)), const SizedBox(height: 4), Text(course.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.blueGrey, fontSize: 11)), const SizedBox(height: 9), Row(children: [const Icon(Icons.play_circle_outline, size: 14, color: blue), const SizedBox(width: 4), Text('${course.lessons} lessons', style: const TextStyle(fontSize: 11, color: blueGrey)), const Spacer(), Text(course.duration, style: const TextStyle(fontSize: 11, color: blueGrey))])]);
}

class CourseDetailScreen extends StatelessWidget {
  final Course course;

  const CourseDetailScreen({super.key, required this.course});

  void _openDemo(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const VideoPlayerScreen(
          title: 'AC Filter Cleaning - Demo Lesson',
          assetPath: 'assets/videos/ac_filter_demo.mp4',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasDemoVideo = course.title == courses.first.title;
    return Scaffold(
      appBar: AppBar(
        title: Text(course.title, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          InkWell(
            onTap: hasDemoVideo ? () => _openDemo(context) : null,
            borderRadius: BorderRadius.circular(22),
            child: Container(
              height: 205,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [navy, blue]),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Opacity(
                    opacity: 0.28,
                    child: Image.asset(
                      'assets/images/ac_technician_demo.jpg',
                      width: 190,
                      height: 170,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.ac_unit,
                        color: Colors.white24,
                        size: 120,
                      ),
                    ),
                  ),
                  Container(
                    height: 64,
                    width: 64,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(32),
                    ),
                    child: Icon(
                      hasDemoVideo ? Icons.play_arrow_rounded : Icons.lock_outline,
                      color: blue,
                      size: 42,
                    ),
                  ),
                  Positioned(
                    left: 17,
                    bottom: 16,
                    child: Text(
                      hasDemoVideo ? 'PLAY DEMO VIDEO' : 'COURSE PREVIEW',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            course.title,
            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: navy),
          ),
          const SizedBox(height: 6),
          Text(course.subtitle, style: const TextStyle(color: Colors.blueGrey)),
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(Icons.video_library_outlined, color: blue, size: 18),
              const SizedBox(width: 6),
              Text('${course.lessons} lessons'),
              const SizedBox(width: 18),
              const Icon(Icons.schedule, color: blue, size: 18),
              const SizedBox(width: 6),
              Text(course.duration),
            ],
          ),
          const SizedBox(height: 24),
          const Text(
            'Course lessons',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink),
          ),
          const SizedBox(height: 10),
          ...List.generate(course.lessons, (index) {
            final isDemo = hasDemoVideo && index == 0;
            return Container(
              margin: const EdgeInsets.only(bottom: 9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE3ECF5)),
              ),
              child: ListTile(
                onTap: isDemo
                    ? () => _openDemo(context)
                    : () => ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('This lesson will be available when its video is uploaded.'),
                          ),
                        ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 3),
                leading: Container(
                  height: 38,
                  width: 38,
                  decoration: BoxDecoration(
                    color: paleBlue,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    isDemo ? Icons.play_arrow : Icons.lock_outline,
                    color: blue,
                  ),
                ),
                title: Text(
                  isDemo
                      ? 'Introduction – ${course.title}'
                      : 'Lesson ${index + 1}: Practical training',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                subtitle: Text(
                  isDemo ? 'Demo lesson • Tap to play' : 'Video lesson • Coming soon',
                  style: const TextStyle(color: Colors.blueGrey, fontSize: 11),
                ),
                trailing: Icon(
                  isDemo ? Icons.chevron_right : Icons.lock_outline,
                  color: blue,
                ),
              ),
            );
          }),
          if (hasDemoVideo) ...[
          const SizedBox(height: 12),
          const Text(
            'Demo video',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink),
          ),
          const SizedBox(height: 9),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF102A43),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const Icon(Icons.ondemand_video_outlined, color: Colors.white, size: 38),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AC filter cleaning',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Sample training video',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _openDemo(context),
                  icon: const Icon(Icons.play_circle_fill, color: Colors.white, size: 34),
                ),
              ],
            ),
          ),
          ],
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: paleBlue,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Row(
              children: [
                Icon(Icons.picture_as_pdf_outlined, color: blue, size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Course notes', style: TextStyle(fontWeight: FontWeight.bold)),
                      SizedBox(height: 3),
                      Text(
                        'PDF notes for this course will appear here when added.',
                        style: TextStyle(color: Colors.blueGrey, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.download_outlined, color: blue),
              ],
            ),
          ),
        ],
      ),
    );
  }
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

class NotesScreen extends StatelessWidget {
  const NotesScreen({super.key});
  @override
  Widget build(BuildContext context) => SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [const Text('Study notes', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: navy)), const SizedBox(height: 6), const Text('Keep your learning material close at hand.', style: TextStyle(color: Colors.blueGrey)), const SizedBox(height: 18), ...courses.map((c) => Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(15), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE3ECF5))), child: Row(children: [Container(padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: paleBlue, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.picture_as_pdf_outlined, color: blue)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(c.title, style: const TextStyle(fontWeight: FontWeight.bold)), const Text('PDF notes • Coming soon', style: TextStyle(color: Colors.blueGrey, fontSize: 11))])), const Icon(Icons.download_outlined, color: blue)])))]));
}

class ProfileScreen extends StatelessWidget {
  final bool isAdmin;

  const ProfileScreen({super.key, required this.isAdmin});

  Future<void> _signOut(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email ?? 'No email available';
    final uid = user?.uid ?? 'No signed-in user';

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'My profile',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: navy),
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
          const Center(
            child: Text(
              'Academy Student',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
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
          Center(
            child: SelectableText(
              'UID: $uid',
              textAlign: TextAlign.center,
              style: const TextStyle(color: blueGrey, fontSize: 9),
            ),
          ),
          const SizedBox(height: 22),
          _profileTile(Icons.menu_book_outlined, 'My courses'),
          _profileTile(Icons.download_outlined, 'Downloaded notes'),
          _profileTile(Icons.support_agent_outlined, 'Help & support'),
          _profileTile(Icons.info_outline, 'About the academy'),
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

  Widget _profileTile(IconData icon, String title) => Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE3ECF5)),
        ),
        child: Row(
          children: [
            Icon(icon, color: blue),
            const SizedBox(width: 13),
            Expanded(
              child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            const Icon(Icons.chevron_right, color: Colors.blueGrey),
          ],
        ),
      );
}