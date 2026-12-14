import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/core/models.dart';
import 'package:michi/core/study_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ControlledStatsRepository extends Fake implements StudyRepository {
  final requests = <Completer<StudyStats>>[];

  @override
  Future<StudyStats> stats() {
    final request = Completer<StudyStats>();
    requests.add(request);
    return request.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'an older refresh cannot overwrite newer progress or notify again',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _ControlledStatsRepository();
      final app = AppController(repo, FirebaseGateway(repo), prefs);
      addTearDown(app.dispose);
      var notifications = 0;
      app.addListener(() => notifications++);

      final older = app.refresh();
      final newer = app.refresh();
      expect(repo.requests, hasLength(2));
      const current = StudyStats(total: 20, correct: 18, xp: 180);
      repo.requests[1].complete(current);
      await newer;
      expect(app.stats, same(current));
      expect(notifications, 1);

      repo.requests[0].complete(const StudyStats(total: 5, correct: 3, xp: 30));
      await older;
      expect(app.stats, same(current));
      expect(notifications, 1);
    },
  );

  test('a pending refresh cannot update or notify after disposal', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = _ControlledStatsRepository();
    final app = AppController(repo, FirebaseGateway(repo), prefs);
    var notifications = 0;
    app.addListener(() => notifications++);
    final refreshing = app.refresh();
    app.dispose();
    repo.requests.single.complete(const StudyStats(total: 20));
    await refreshing;
    expect(app.stats, isNull);
    expect(notifications, 0);
  });
}
