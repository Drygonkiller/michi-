import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/firebase/account_operation_queue.dart';
import 'package:michi/core/firebase/account_profile_queue.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'profile settings are durable while the cloud queue is blocked',
    () async {
      SharedPreferences.setMockInitialValues({'local_account_uid': 'learner'});
      final prefs = await SharedPreferences.getInstance();
      final staging = AccountProfileQueue();
      final cloud = AccountOperationQueue();
      final blocked = Completer<void>();
      final olderNetworkOperation = cloud.run(() => blocked.future);

      await staging.stage('learner', {
        'language': 'ne',
      }, isCurrentAccount: () => true);
      expect(jsonDecode(prefs.getString('pending_profile_learner')!), {
        'language': 'ne',
      });
      expect(blocked.isCompleted, false);

      Map<String, dynamic>? flushed;
      final flushing = cloud.run(() async {
        flushed = Map<String, dynamic>.from(
          jsonDecode(prefs.getString('pending_profile_learner')!) as Map,
        );
      });
      // Rapid changes merge locally without waiting for the older cloud work.
      await Future.wait([
        staging.stage('learner', {'goal': 20}, isCurrentAccount: () => true),
        staging.stage('learner', {
          'language': 'hi',
        }, isCurrentAccount: () => true),
        staging.stage('learner', {'goal': 45}, isCurrentAccount: () => true),
      ]);
      expect(jsonDecode(prefs.getString('pending_profile_learner')!), {
        'language': 'hi',
        'goal': 45,
      });
      expect(flushed, isNull);
      blocked.complete();
      await olderNetworkOperation;
      await flushing;
      expect(flushed, {'language': 'hi', 'goal': 45});
    },
  );

  test('a queued stage cannot cross an account change or unbound account', () async {
    SharedPreferences.setMockInitialValues({'local_account_uid': 'first'});
    final prefs = await SharedPreferences.getInstance();
    final staging = AccountProfileQueue();
    var uid = 'first';
    final pending = staging.stage('first', {
      'language': 'ne',
    }, isCurrentAccount: () => uid == 'first');
    final rejected = expectLater(pending, throwsStateError);
    uid = 'second';
    await prefs.setString('local_account_uid', 'second');
    await rejected;
    expect(prefs.getString('pending_profile_first'), isNull);
    expect(prefs.getString('pending_profile_second'), isNull);

    await expectLater(
      staging.stage('first', {'language': 'ne'}, isCurrentAccount: () => true),
      throwsStateError,
    );
    expect(prefs.getString('pending_profile_first'), isNull);
    // Failure leaves the local staging queue usable for the bound new account.
    await staging.stage('second', {
      'language': 'ja',
    }, isCurrentAccount: () => uid == 'second');
    expect(jsonDecode(prefs.getString('pending_profile_second')!), {
      'language': 'ja',
    });
  });

  test(
    'staging rejects invalid values and never persists device-only fields',
    () async {
      SharedPreferences.setMockInitialValues({'local_account_uid': 'learner'});
      final prefs = await SharedPreferences.getInstance();
      final staging = AccountProfileQueue();
      await expectLater(
        Future.sync(
          () => staging.stage('learner', {
            'goal': -1,
          }, isCurrentAccount: () => true),
        ),
        throwsStateError,
      );
      expect(prefs.getString('pending_profile_learner'), isNull);
      await staging.stage('learner', {
        'language': 'ne',
        'onboarded': true,
        'local_account_uid': 'other',
      }, isCurrentAccount: () => true);
      expect(jsonDecode(prefs.getString('pending_profile_learner')!), {
        'language': 'ne',
      });
      expect(prefs.getString('local_account_uid'), 'learner');
    },
  );
}
