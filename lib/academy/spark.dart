part of '../main.dart';

const sampleVideo = 'assets/videos/ac_filter_demo.mp4';
const samplePdf = 'assets/notes/ac_filter_sample.pdf';
const _noAssignedCourses =
    'No courses are assigned to you yet. Contact the academy if you expected access.';

bool validLessonSource(String value, {required bool pdf}) =>
    value == (pdf ? samplePdf : sampleVideo) || validMediaUrl(value);

bool validMediaUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      !value.contains(RegExp(r'\s'));
}

bool currentEnrollment(AcademyData? data, DateTime now) {
  if (data == null || (data.containsKey('active') && data['active'] != true)) {
    return false;
  }
  final expiry = data['expiresAt'];
  return expiry == null ||
      (expiry is Timestamp && expiry.toDate().isAfter(now));
}

// Firestore rules enforce permissions independently of the UI filters below.
class _SparkAcademy {
  _SparkAcademy(this.uid);
  final String uid;
  final db = FirebaseFirestore.instance;
  static const server = GetOptions(source: Source.server);
  CollectionReference<AcademyData> get users => db.collection('users');
  CollectionReference<AcademyData> get courses => db.collection('courses');
  CollectionReference<AcademyData> get enrollments =>
      users.doc(uid).collection('enrollments');

  Query<AcademyData> _catalogue(bool admin) => admin
      ? courses
      : courses
          .where('active', isEqualTo: true)
          .where('published', isEqualTo: true);

  Future<List<AcademyData>> _courseRecords(
      bool admin,
      List<QueryDocumentSnapshot<AcademyData>> catalogue,
      List<QueryDocumentSnapshot<AcademyData>> assignments) async {
    final now = DateTime.now();
    final assigned = assignments
        .where((doc) => currentEnrollment(doc.data(), now))
        .map((doc) => doc.id)
        .toSet();
    return Future.wait(catalogue
        .where((doc) =>
            doc.data()['deleted'] != true &&
            (admin || assigned.contains(doc.id)))
        .map((doc) async {
      final lessons = doc.reference.collection('lessons');
      final query =
          admin ? lessons : lessons.where('published', isEqualTo: true);
      return {
        ..._record(doc),
        'lessons': (await query.count().get()).count ?? 0
      };
    }));
  }

  Stream<List<Course>> watchCatalogue({required bool admin}) =>
      Stream<List<Course>>.multi((listener) {
        List<QueryDocumentSnapshot<AcademyData>>? catalogue;
        List<QueryDocumentSnapshot<AcademyData>>? assignments =
            admin ? [] : null;
        Timer? expiryTimer;
        var revision = 0;

        void refresh() {
          final current = ++revision;
          final documents = catalogue;
          final access = assignments;
          if (documents == null || access == null) return;
          expiryTimer?.cancel();
          final now = DateTime.now();
          final upcoming = access
              .where((doc) => currentEnrollment(doc.data(), now))
              .map((doc) => doc.data()['expiresAt'])
              .whereType<Timestamp>()
              .map((value) => value.toDate())
              .toList()
            ..sort();
          if (upcoming.isNotEmpty) {
            expiryTimer = Timer(upcoming.first.difference(now), refresh);
          }
          unawaited(_courseRecords(admin, documents, access).then((records) {
            if (current != revision || listener.isClosed) return;
            final sorted = records
                .map((data) => Course.fromData(label(data, 'id'), data))
                .toList()
              ..sort((a, b) => a.order != b.order
                  ? a.order.compareTo(b.order)
                  : a.title.compareTo(b.title));
            listener.add(sorted);
          }, onError: (Object error, StackTrace trace) {
            if (current == revision && !listener.isClosed) {
              listener.addError(error, trace);
            }
          }));
        }

        final courseUpdates = _catalogue(admin).snapshots().listen((snapshot) {
          catalogue = snapshot.docs;
          refresh();
        }, onError: listener.addError);
        final assignmentUpdates = admin
            ? null
            : enrollments.snapshots().listen((snapshot) {
                assignments = snapshot.docs;
                refresh();
              }, onError: listener.addError);
        listener.onCancel = () async {
          revision++;
          expiryTimer?.cancel();
          await courseUpdates.cancel();
          await assignmentUpdates?.cancel();
        };
      }).asBroadcastStream(onCancel: (subscription) => subscription.cancel());

  AcademyData _student(DocumentSnapshot<AcademyData> doc) {
    final data = doc.data() ?? {};
    return {
      'uid': doc.id,
      'active': _activeProfile(data),
      'name': label(data, 'name', 'Student'),
      'email': label(data, 'email', 'Email unavailable'),
    };
  }

  Future<AcademyData> request(String action, AcademyData data) async {
    if (action == 'students') {
      final profiles = await users.get(server);
      return {
        'students': profiles.docs
            .where((d) => !isAdministratorRole(d.data()['role']))
            .map(_student)
            .toList()
      };
    }
    final courseId = data['courseId'] as String?;
    if (data['uid'] is String) {
      final target = users.doc(data['uid'] as String);
      final assignments = target.collection('enrollments');
      if (action == 'setStudentActive') {
        await target.update({'active': data['active']});
        return {};
      }
      if (action == 'setEnrollment' && courseId != null) {
        final ref = assignments.doc(courseId);
        if (data['remove'] == true) {
          await ref.delete();
        } else {
          final expiry = data['expiresAt'];
          if (expiry != null &&
              (expiry is! int ||
                  expiry <= DateTime.now().millisecondsSinceEpoch)) {
            throw const AcademyException('Choose a future expiry date.');
          }
          await db.runTransaction((transaction) async {
            final existing = await transaction.get(ref);
            transaction.set(
                ref,
                {
                  'expiresAt': expiry == null
                      ? null
                      : Timestamp.fromMillisecondsSinceEpoch(expiry as int),
                  'updatedAt': FieldValue.serverTimestamp(),
                  if (existing.data()?.containsKey('active') == true)
                    'active': true,
                },
                SetOptions(merge: true));
          });
        }
        return {};
      }
      if (action == 'studentDetails') {
        final profile = await target.get(server);
        if (!profile.exists || isAdministratorRole(profile.data()?['role'])) {
          throw const AcademyException('Student profile unavailable.');
        }
        final assigned = await assignments.get(server);
        final items = await Future.wait(assigned.docs.map((doc) async {
          final course = await courses.doc(doc.id).get(server);
          final expires = doc.data()['expiresAt'];
          return <String, dynamic>{
            'courseId': doc.id,
            'title': course.data()?['title'] ?? 'Unavailable course',
            'inactive': doc.data().containsKey('active') &&
                doc.data()['active'] != true,
            'expiresAt':
                expires is Timestamp ? expires.millisecondsSinceEpoch : null,
            'invalidExpiry': expires != null && expires is! Timestamp,
          };
        }));
        return {'student': _student(profile), 'enrollments': items};
      }
    }

    final assignments = users.doc(uid).collection('enrollments');
    final admin = await _hasAdminRole(options: server);
    if (action == 'library') {
      final access = admin
          ? <QueryDocumentSnapshot<AcademyData>>[]
          : (await assignments.get(server)).docs;
      if (!admin &&
          !access.any((doc) => currentEnrollment(doc.data(), DateTime.now()))) {
        return {'courses': <AcademyData>[]};
      }
      return {
        'courses': await _courseRecords(
            admin, (await _catalogue(admin).get(server)).docs, access)
      };
    }
    if (courseId == null) throw const AcademyException('Course unavailable.');
    final course = courses.doc(courseId);
    final assignment =
        admin ? null : (await assignments.doc(courseId).get(server)).data();
    if (!admin && !currentEnrollment(assignment, DateTime.now())) {
      if (action == 'courseContent') return {'enrolled': false};
      throw const AcademyException('Course access required.');
    }
    if (action == 'courseContent') {
      final lessons = course.collection('lessons');
      final notes = course.collection('notes');
      final visible =
          await (admin ? lessons : lessons.where('published', isEqualTo: true))
              .get(server);
      final files = <AcademyData>[];
      if (admin) {
        files.addAll((await notes.get(server)).docs.map(_record));
      } else {
        // Keep linked lesson checks below the Firestore rule lookup limit.
        final ids = ['', ...visible.docs.map((doc) => doc.id)];
        for (var index = 0; index < ids.length; index += 5) {
          final batch = await notes
              .where('lessonId', whereIn: ids.skip(index).take(5).toList())
              .get(server);
          files.addAll(batch.docs.map(_record));
        }
      }
      return {
        'enrolled': true,
        'lessons': visible.docs.map(_record).toList(),
        'notes': files
      };
    }
    if (action == 'video' || action == 'pdf') {
      final item = await course
          .collection(action == 'video' ? 'lessons' : 'notes')
          .doc(data['itemId'] as String)
          .get(server);
      final url = label(item.data() ?? {}, 'mediaUrl');
      if (!validLessonSource(url, pdf: action == 'pdf')) {
        throw const AcademyException(
            'File link unavailable. Contact the academy.');
      }
      final expiry = assignment?['expiresAt'];
      return {
        'url': url,
        if (expiry is Timestamp) 'expiresAt': expiry.millisecondsSinceEpoch
      };
    }
    throw const AcademyException('Unsupported operation.');
  }

  AcademyData _record(QueryDocumentSnapshot<AcademyData> doc) =>
      {...doc.data(), 'id': doc.id};
}
