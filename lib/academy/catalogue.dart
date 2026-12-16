part of '../main.dart';

const _noAssignedCourses =
    'You have not joined a course yet. Open Explore to see all courses and buy one.';

bool validMediaUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      !value.contains(RegExp(r'\s'));
}

/// Course list for the signed-in user: admins get every course, students
/// only their current enrolments (the server decides). The stream reloads
/// when [Api.contentVersion] changes and when a student's access expires.
Stream<List<Course>> watchCatalogue() {
  late StreamController<List<Course>> controller;
  Timer? expiry;
  var revision = 0;
  List<Course>? last; // replayed to screens that subscribe later

  Future<void> load() async {
    final current = ++revision;
    expiry?.cancel();
    try {
      final data = await AcademyService.request('library');
      if (current != revision || controller.isClosed) return;
      final courses = records(data, 'courses')
          .map((c) => Course.fromData(label(c, 'id'), c))
          .toList();
      last = courses;
      controller.add(courses);
      // Reload when the soonest enrolment expires so the course disappears.
      final soonest = records(data, 'courses')
          .map((c) => c['accessExpiresAt'])
          .whereType<int>()
          .map(DateTime.fromMillisecondsSinceEpoch)
          .where((t) => t.isAfter(DateTime.now()))
          .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
      if (soonest != null) {
        expiry = Timer(soonest.difference(DateTime.now()) + const Duration(seconds: 2), load);
      }
    } catch (error, trace) {
      if (current == revision && !controller.isClosed) controller.addError(error, trace);
    }
  }

  void onContent() => unawaited(load());

  controller = StreamController<List<Course>>.broadcast(
    onListen: () {
      Api.instance.contentVersion.addListener(onContent);
      unawaited(load());
    },
    onCancel: () {
      revision++;
      expiry?.cancel();
      Api.instance.contentVersion.removeListener(onContent);
    },
  );
  // Each listener first gets the latest list (if any), then live updates.
  return Stream<List<Course>>.multi((listener) {
    final cached = last;
    if (cached != null) listener.add(cached);
    final sub = controller.stream.listen(listener.add, onError: listener.addError, onDone: listener.close);
    listener.onCancel = sub.cancel;
  }, isBroadcast: true);
}
