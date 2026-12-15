part of '../main.dart';

typedef AcademyData = Map<String, dynamic>;

List<AcademyData> records(AcademyData data, String key) =>
    (data[key] as List? ?? const []).cast<AcademyData>();

String label(AcademyData data, String field, [String fallback = '']) =>
    data[field]?.toString() ?? fallback;

String adminDiagnostic(Object? error) {
  if (error is AcademyException) return error.message;
  return 'The operation could not be completed. Retry, then check the selected account and course.';
}

/// Maps the app's original action names onto the REST API, so the screens
/// written for Firebase keep working. New code can call [Api.call] directly.
class AcademyService {
  static Future<AcademyData> request(String action,
      [AcademyData data = const {}]) async {
    final api = Api.instance;
    final uid = data['uid'] as String?;
    final courseId = data['courseId'] as String?;
    switch (action) {
      case 'library':
        return api.call('GET', '/api/v1/courses');
      case 'courseContent':
        return api.call('GET', '/api/v1/courses/$courseId');
      case 'video':
        return api.call('GET', '/api/v1/lessons/${data['itemId']}/video');
      case 'pdf':
        return api.call('GET', '/api/v1/notes/${data['itemId']}/file');
      case 'students':
        final out = await api.call('GET', '/api/v1/admin/students');
        return {
          'students': [
            for (final s in records(out, 'students')) {...s, 'uid': s['id']}
          ]
        };
      case 'studentDetails':
        final out = await api.call('GET', '/api/v1/admin/students/$uid');
        return {
          ...out,
          'student': {...(out['student'] as AcademyData), 'uid': uid},
        };
      case 'setStudentActive':
        return api.call('PATCH', '/api/v1/admin/students/$uid',
            body: {'active': data['active']});
      case 'setEnrollment':
        if (data['remove'] == true) {
          return api.call(
              'DELETE', '/api/v1/admin/students/$uid/enrollments/$courseId');
        }
        return api.call('PUT', '/api/v1/admin/students/$uid/enrollments/$courseId',
            body: {'expiresAt': data['expiresAt']});
    }
    throw const AcademyException('Unsupported operation.');
  }
}

class AcademyException implements Exception {
  final String message;
  final String? diagnostic;
  const AcademyException(this.message, [this.diagnostic]);
  @override
  String toString() => message;
}

/// Shows login, the inactive-account notice or the app, from the API session.
class AcademySession extends StatefulWidget {
  const AcademySession({super.key});
  @override
  State<AcademySession> createState() => _AcademySessionState();
}

class _AcademySessionState extends State<AcademySession> {
  late Future<void> _restoring = Api.instance.restore();

  @override
  void initState() {
    super.initState();
    // Offer an update as soon as the app opens (mandatory ones block).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(checkForUpdate(context, silent: true));
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: _restoring,
        builder: (context, restore) {
          if (restore.connectionState != ConnectionState.done) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return AnimatedBuilder(
            animation: Listenable.merge([Api.instance.session, Api.instance.inactive]),
            builder: (context, _) {
              final user = Api.instance.session.value;
              if (Api.instance.inactive.value) {
                return _Gate(
                  message: 'Your account is inactive. Contact the academy for help.',
                  onRetry: () => setState(() {
                    Api.instance.inactive.value = false;
                    _restoring = Api.instance.restore();
                  }),
                );
              }
              if (user == null) return const LoginScreen();
              if (!user.isAdmin && !user.onboarded) {
                return const ProfileForm(key: ValueKey('onboarding'), onboarding: true);
              }
              return MainShell(key: ValueKey('${user.id}-${user.role}'), isAdmin: user.isAdmin);
            },
          );
        },
      );
}

class _Gate extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _Gate({required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.lock_outline, size: 48, color: blueGrey),
              const SizedBox(height: 14),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
              TextButton(
                  onPressed: () {
                    Api.instance.inactive.value = false;
                    unawaited(Api.instance.logout());
                  },
                  child: const Text('Sign out')),
            ]),
          ),
        ),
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
