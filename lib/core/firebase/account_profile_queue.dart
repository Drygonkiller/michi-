import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'account_operation_queue.dart';
import 'account_preferences.dart';

/// Durable preference staging never waits for a cloud transaction. Local
/// merges are serialized so a later setting retains other pending values.
class AccountProfileQueue {
  final _writes = AccountOperationQueue();

  Future<void> stage(
    String uid,
    Map<String, dynamic> settings, {
    required bool Function() isCurrentAccount,
  }) {
    final safe = AccountPreferences.sanitize(settings, strict: true);
    return _writes.run(() async {
      void ensureAccount(SharedPreferences prefs) {
        if (!isCurrentAccount() ||
            prefs.getString('local_account_uid') != uid) {
          throw StateError('Account changed during preference sync.');
        }
      }

      final prefs = await SharedPreferences.getInstance();
      ensureAccount(prefs);
      if (safe.isEmpty) return;
      final key = 'pending_profile_$uid';
      final previous = AccountPreferences.sanitize(
        jsonDecode(prefs.getString(key) ?? '{}') as Map,
      );
      final stored = await prefs.setString(
        key,
        jsonEncode({...previous, ...safe}),
      );
      ensureAccount(prefs);
      if (!stored) throw StateError('Could not save account preferences.');
    });
  }
}
