part of '../main.dart';

typedef AcademyData = Map<String, dynamic>;

List<AcademyData> records(AcademyData data, String key) =>
    (data[key] as List? ?? const []).cast<AcademyData>();

String label(AcademyData data, String field, [String fallback = '']) =>
    data[field]?.toString() ?? fallback;

AcademyData decodeAcademyResponse(int status, String body) {
  Object? value;
  try {
    value = jsonDecode(body);
  } on FormatException {
    // Gateways can return HTML, even for authenticated JSON requests.
  }
  if (status == 200 && value is AcademyData && !value.containsKey('error')) {
    return value;
  }
  final hint = switch (status) {
    404 when value is AcademyData =>
      'Check the selected account, course or media key.',
    404 => 'Check academy deployment, region and ACADEMY_API_URL.',
    401 => 'Check sign-in and App Check configuration.',
    403 => 'Check account access and function invocation permissions.',
    503 => 'Check service availability and media configuration.',
    >= 500 => 'Check academy function logs and runtime permissions.',
    _ => 'Check the API address and response format.',
  };
  throw AcademyException(
      switch (status) {
        401 => 'Your session could not be verified. Sign in again.',
        403 => 'Access denied. Contact the academy.',
        404 when value is AcademyData => 'This item is unavailable.',
        _ => 'The academy service is unavailable. Try again shortly.',
      },
      'HTTP $status. $hint');
}

String adminDiagnostic(Object? error) {
  if (error is AcademyException) return error.diagnostic ?? error.message;
  if (error is FirebaseException) {
    return '${error.plugin} (${error.code}). Check permissions, deployed rules and connectivity.';
  }
  return 'The operation could not be completed. Retry, then check the selected account and course.';
}

class AcademyService {
  // The Spark app always uses Firestore. Server code is archived in functions/.
  static const legacy = false;

  static Future<AcademyData> request(String action,
      [AcademyData data = const {}]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw const AcademyException('Sign in to continue.');
    final result = await _SparkAcademy(user.uid).request(action, data);
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw const AcademyException('Your session changed. Sign in again.');
    }
    return result;
  }
}

class AcademyException implements Exception {
  final String message;
  final String? diagnostic;
  const AcademyException(this.message, [this.diagnostic]);
  @override
  String toString() => message;
}

bool _activeProfile(AcademyData? profile) =>
    profile == null ||
    !profile.containsKey('active') ||
    profile['active'] == true;

class AcademySession extends StatelessWidget {
  const AcademySession({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, session) {
          if (session.connectionState == ConnectionState.waiting) {
            return const Scaffold(
                body: Center(child: CircularProgressIndicator()));
          }
          final user = session.data;
          if (user == null) return const LoginScreen();
          return _AccountSession(key: ValueKey(user.uid), uid: user.uid);
        },
      );
}

class _AccountSession extends StatefulWidget {
  final String uid;
  const _AccountSession({super.key, required this.uid});
  @override
  State<_AccountSession> createState() => _AccountSessionState();
}

class _AccountSessionState extends State<_AccountSession> {
  late final Stream<DocumentSnapshot<AcademyData>> _profile = FirebaseFirestore
      .instance
      .collection('users')
      .doc(widget.uid)
      .snapshots(includeMetadataChanges: true);
  bool? _previousAccess;
  bool _registering = false;

  Future<void> _registerStudent() async {
    final user = FirebaseAuth.instance.currentUser;
    if (_registering || user?.uid != widget.uid || user?.email == null) return;
    _registering = true;
    try {
      final db = FirebaseFirestore.instance;
      final ref = db.collection('users').doc(widget.uid);
      await db.runTransaction((transaction) async {
        if (!(await transaction.get(ref)).exists) {
          transaction.set(ref, {'email': user!.email, 'role': 'student'});
        }
      });
    } on FirebaseException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Could not register your student profile. Contact the academy.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<DocumentSnapshot<AcademyData>>(
        stream: _profile,
        builder: (context, snapshot) {
          final doc = snapshot.data;
          final verified = doc != null &&
              !doc.metadata.isFromCache &&
              !doc.metadata.hasPendingWrites;
          if (verified && !doc.exists && !_registering) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) unawaited(_registerStudent());
            });
          }
          final active = verified && _activeProfile(doc.data());
          final admin = active && isAdministratorRole(doc.data()?['role']);
          final access = active ? admin : null;
          if (_previousAccess != null && _previousAccess != access) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            });
          }
          _previousAccess = access;
          if (active) return MainShell(key: ValueKey(admin), isAdmin: admin);
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!verified && !snapshot.hasError)
                      const CircularProgressIndicator(),
                    const SizedBox(height: 14),
                    Text(verified
                        ? 'Your account is inactive. Contact the academy for help.'
                        : 'An internet connection is required to verify your access.'),
                    TextButton(
                      onPressed: () => FirebaseAuth.instance.signOut(),
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
}

void showAcademyError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
        content: Text(error is AcademyException
            ? error.message
            : 'The operation could not be completed. Try again.')),
  );
}

Future<bool> confirmAcademyAction(
        BuildContext context, String title, String description) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(description),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm')),
        ],
      ),
    ) ??
    false;
