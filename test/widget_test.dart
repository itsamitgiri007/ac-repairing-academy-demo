import 'package:ac_repairing_academy/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('API defaults to HTTPS', () {
    expect(apiBaseUrl, startsWith('https://'));
  });

  test('pinned root bundle holds the Let\'s Encrypt roots', () async {
    final pem = await rootBundle.loadString('assets/certs/api_roots.pem');
    expect('BEGIN CERTIFICATE'.allMatches(pem).length, 12);
    for (final root in ['ISRG Root X1', 'ISRG Root X2', 'ISRG Root YR', 'ISRG Root YE', 'GTS Root R1', 'GTS Root R4', 'SSL.com TLS RSA Root CA 2022']) {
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

  test('rupee amounts use Indian digit grouping', () {
    expect(rupees(0), '₹0');
    expect(rupees(999), '₹999');
    expect(rupees(2999), '₹2,999');
    expect(rupees(125000), '₹1,25,000');
    expect(rupees(10000000), '₹1,00,00,000');
  });

  test('plan length labels', () {
    expect(planLength(0), 'Lifetime access');
    expect(planLength(180), '6 months');
    expect(planLength(365), '1 year');
    expect(planLength(730), '2 years');
    expect(planLength(45), '45 days');
  });

  test('session user carries onboarding and sign-in fields', () {
    final fresh = SessionUser.fromJson({
      'id': '3', 'email': 'g@x.y', 'role': 'student', 'onboarded': false, 'hasPassword': false, 'google': true,
    });
    expect(fresh.onboarded, isFalse);
    expect(fresh.hasPassword, isFalse);
    expect(fresh.google, isTrue);
    // Older servers do not send the fields: treat as onboarded with a password.
    final old = SessionUser.fromJson({'id': '4', 'email': 'o@x.y', 'role': 'student'});
    expect(old.onboarded, isTrue);
    expect(old.hasPassword, isTrue);
  });

  test('upload content types', () {
    expect(contentTypeFor('/x/Proof.JPG'), 'image/jpeg');
    expect(contentTypeFor('a.pdf'), 'application/pdf');
    expect(contentTypeFor('v.mp4'), 'video/mp4');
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

  test('profile photos are shrunk to a small square JPEG', () async {
    final photo = img.Image(width: 1600, height: 900);
    for (var y = 0; y < 900; y++) {
      for (var x = 0; x < 1600; x++) {
        photo.setPixelRgb(x, y, x % 256, y % 256, (x * y) % 256);
      }
    }
    final big = img.encodePng(photo);
    final small = await compressAvatar(big);
    final out = img.decodeJpg(small)!;
    expect(out.width, 256);
    expect(out.height, 256);
    expect(small.length, lessThan(80 * 1024));
  });

  test('course progress comes from completedLessons', () {
    final c = Course.fromData('x', {'title': 'T', 'lessons': 4, 'completedLessons': 1});
    expect(c.completedLessons, 1);
    expect(c.progress, .25);
    expect(Course.fromData('y', {'title': 'T', 'lessons': 4}).progress, isNull);
  });
}
