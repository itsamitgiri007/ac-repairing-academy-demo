import 'package:ac_repairing_academy/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('API defaults to HTTPS', () {
    expect(apiBaseUrl, startsWith('https://'));
  });

  test('pinned root bundle holds the Let\'s Encrypt roots', () async {
    final pem = await rootBundle.loadString('assets/certs/api_roots.pem');
    expect('BEGIN CERTIFICATE'.allMatches(pem).length, 4);
    for (final root in ['ISRG Root X1', 'ISRG Root X2', 'ISRG Root YR', 'ISRG Root YE']) {
      expect(pem, contains(root));
    }
  });

  test('only direct HTTPS media links are accepted', () {
    expect(validMediaUrl('https://acct.r2.cloudflarestorage.com/b/videos/x.mp4?X-Amz-Signature=1'), isTrue);
    for (final url in [
      '',
      'videos/private.mp4',
      'http://example.org',
      'https:///x',
      'https://user:secret@example.org/file',
      'https://a b'
    ]) {
      expect(validMediaUrl(url), isFalse, reason: url);
    }
  });

  test('administrator role only accepts the established string role', () {
    expect(isAdministratorRole(' ADMIN '), isTrue);
    expect(isAdministratorRole('student'), isFalse);
    expect(isAdministratorRole(true), isFalse);
    expect(isAdministratorRole(null), isFalse);
  });

  test('session user exposes role', () {
    final user = SessionUser.fromJson({'id': '1', 'email': 'a@b.c', 'name': 'A', 'role': 'admin'});
    expect(user.isAdmin, isTrue);
    expect(SessionUser.fromJson({'id': '2', 'email': 'x', 'role': 'student'}).isAdmin, isFalse);
  });

  test('Course parses the API shape and tolerates odd values', () {
    final course = Course.fromData('6b20', {
      'title': 'AC Fundamentals',
      'subtitle': 'An introduction to servicing',
      'duration': '2h 30m',
      'lessons': 8,
      'order': 4,
      'thumbnailUrl': 'https://example.com/course.jpg',
    });
    expect(course.id, '6b20');
    expect(course.title, 'AC Fundamentals');
    expect(course.lessons, 8);
    expect(course.order, 4);
    expect(course.thumbnailUrl, 'https://example.com/course.jpg');

    final odd = Course.fromData('x', {'lessons': '8', 'order': 'bad'});
    expect(odd.lessons, 8);
    expect(odd.order, 0);
    expect(odd.title, 'Untitled course');
    expect(odd.thumbnailUrl, isNull);
  });

  testWidgets('login screen shows sign-in and switches to registration', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Your name'), findsNothing);
    await tester.ensureVisible(find.text('New student? Create an account'));
    await tester.tap(find.text('New student? Create an account'));
    await tester.pump();
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Your name'), findsOneWidget);
  });
}
