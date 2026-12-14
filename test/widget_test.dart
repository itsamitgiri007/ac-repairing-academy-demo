import 'package:ac_repairing_academy/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only approved samples are accepted for each media type', () {
    expect(validLessonSource(sampleVideo, pdf: false), isTrue);
    expect(validLessonSource(samplePdf, pdf: true), isTrue);
    expect(validLessonSource(samplePdf, pdf: false), isFalse);
    expect(validLessonSource(sampleVideo, pdf: true), isFalse);
    expect(validLessonSource('assets/notes/other.pdf', pdf: true), isFalse);
    expect(validLessonSource('file:///data/private.pdf', pdf: true), isFalse);
    expect(
        validLessonSource('https://example.org/video.mp4', pdf: false), isTrue);
  });

  test('bundled PDF and MP4 have the expected headers', () async {
    final pdf = await rootBundle.load(samplePdf);
    final video = await rootBundle.load(sampleVideo);
    expect(String.fromCharCodes(pdf.buffer.asUint8List(pdf.offsetInBytes, 5)),
        '%PDF-');
    expect(
        String.fromCharCodes(
            video.buffer.asUint8List(video.offsetInBytes + 4, 4)),
        'ftyp');
  });
  test('Spark is the default and no endpoint is needed', () {
    expect(AcademyService.legacy, isFalse);
  });

  test('only direct HTTPS media links are accepted', () {
    expect(validMediaUrl('https://example.org/files/intro.pdf'), isTrue);
    for (final url in [
      '',
      'videos/private.mp4',
      'http://example.org',
      'https:///x',
      'https://user:secret@example.org/file',
      'https://a b'
    ]) {
      expect(validMediaUrl(url), isFalse);
    }
  });

  test('assignment must exist and expired or invalid access fails closed', () {
    final now = DateTime.utc(2026);
    expect(currentEnrollment(null, now), isFalse);
    expect(currentEnrollment({}, now), isTrue);
    expect(currentEnrollment({'active': false}, now), isFalse);
    expect(currentEnrollment({'active': 'true'}, now), isFalse);
    expect(currentEnrollment({'active': true}, now), isTrue);
    expect(currentEnrollment({'expiresAt': null}, now), isTrue);
    expect(currentEnrollment({'expiresAt': 'bad'}, now), isFalse);
    expect(currentEnrollment({'expiresAt': Timestamp.fromDate(now)}, now),
        isFalse);
    expect(
        currentEnrollment({
          'expiresAt': Timestamp.fromDate(now.add(const Duration(minutes: 1)))
        }, now),
        isTrue);
  });

  test('administrator role only accepts the established string role', () {
    expect(isAdministratorRole(' ADMIN '), isTrue);
    expect(isAdministratorRole('student'), isFalse);
    expect(isAdministratorRole(true), isFalse);
    expect(isAdministratorRole(null), isFalse);
  });
  test('gateway failure gives admins a hint and hides response data', () {
    for (final body in ['<html>private</html>', '{"error":"private"}']) {
      expect(
          () => decodeAcademyResponse(404, body),
          throwsA(isA<AcademyException>()
              .having(
                  (e) => e.toString(), 'student', isNot(contains('private')))
              .having(adminDiagnostic, 'admin', contains('404'))));
    }
  });
  test('empty library succeeds and malformed success fails', () {
    expect(decodeAcademyResponse(200, '{"courses":[]}')['courses'], isEmpty);
    expect(() => decodeAcademyResponse(200, 'bad'),
        throwsA(isA<AcademyException>()));
  });
  test('legacy string numbers and missing metadata', () {
    final course = Course.fromData('legacy', {'lessons': '8', 'order': 'bad'});
    expect(course.lessons, 8);
    expect(course.order, 0);
    expect(course.title, 'Untitled course');
  });
  test('Course keeps its existing Firestore ID and legacy catalogue metadata',
      () {
    final course = Course.fromData('existing-course', {
      'title': 'AC Fundamentals',
      'subtitle': 'An introduction to servicing',
      'duration': '2h 30m',
      'lessons': 8,
    });

    expect(course.firestoreId, 'existing-course');
    expect(course.title, 'AC Fundamentals');
    expect(course.subtitle, 'An introduction to servicing');
    expect(course.duration, '2h 30m');
    expect(course.lessons, 8);
    expect(course.order, 0);
    expect(course.thumbnailUrl, isNull);
  });

  test('Course reads thumbnail and display order', () {
    final course = Course.fromData('course', {
      'thumbnailUrl': 'https://example.com/course.jpg',
      'order': 4,
    });
    expect(course.thumbnailUrl, 'https://example.com/course.jpg');
    expect(course.order, 4);
  });
}
